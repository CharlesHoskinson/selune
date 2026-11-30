///|
/// Strict canonical WebAssembly 1.0 binary decoder & consensus admission validator
/// (`SCR-007`, `SCR-008`, `SCR-009`).
/// Rejects malformed/non-minimal encodings, unknown Wasm sections/features/opcodes
/// (including in unreachable code and uncalled functions), non-allowlisted imports,
/// floating-point types/instructions, threads/SIMD/GC/bulk-memory, and memory over-allocation.

///|
priv struct ByteReader {
  bytes : Bytes
  mut pos : Int
}

///|
fn ByteReader::new(bytes : Bytes) -> ByteReader {
  { bytes, pos: 0 }
}

///|
fn reject(
  code : @ct.ProtocolErrorCode,
  cap : CapabilityKind?,
  offset : Int,
  detail : String,
) -> VmRejection {
  { error_code: code, capability: cap, offset, detail }
}

///|
fn ByteReader::read_byte(
  self : ByteReader,
  limit : Int,
) -> Result[Byte, VmRejection] {
  if self.pos >= limit || self.pos >= self.bytes.length() {
    return Err(
      reject(
        @ct.ProtocolErrorCode::InvalidEncoding,
        None,
        self.pos,
        "unexpected end of Wasm binary",
      ),
    )
  }
  let b = self.bytes[self.pos]
  self.pos = self.pos + 1
  Ok(b)
}

///|
fn ByteReader::read_u32_leb(
  self : ByteReader,
  limit : Int,
) -> Result[UInt, VmRejection] {
  let start = self.pos
  let mut result : UInt = 0U
  let mut shift = 0
  let mut count = 0
  while true {
    let b = match self.read_byte(limit) {
      Ok(v) => v.to_int()
      Err(e) => return Err(e)
    }
    count = count + 1
    if count > 5 {
      return Err(
        reject(
          @ct.ProtocolErrorCode::InvalidEncoding,
          None,
          start,
          "u32 LEB128 exceeds 5 bytes",
        ),
      )
    }
    let low = (b & 0x7F).reinterpret_as_uint()
    if count == 5 && (b & 0xF0) != 0 {
      return Err(
        reject(
          @ct.ProtocolErrorCode::InvalidEncoding,
          None,
          start,
          "u32 LEB128 overflow in 5th byte",
        ),
      )
    }
    result = result | (low << shift)
    if (b & 0x80) == 0 {
      if count > 1 && b == 0 {
        return Err(
          reject(
            @ct.ProtocolErrorCode::NonMinimalLength,
            None,
            start,
            "non-minimal u32 LEB128 encoding",
          ),
        )
      }
      return Ok(result)
    }
    shift = shift + 7
  }
  Err(
    reject(
      @ct.ProtocolErrorCode::InvalidEncoding,
      None,
      start,
      "unterminated u32 LEB128",
    ),
  )
}

///|
fn ByteReader::read_u32_int(
  self : ByteReader,
  limit : Int,
) -> Result[Int, VmRejection] {
  let start = self.pos
  match self.read_u32_leb(limit) {
    Err(e) => Err(e)
    Ok(v) =>
      if v > 0x7FFFFFFFU {
        Err(
          reject(
            @ct.ProtocolErrorCode::SizeLimitExceeded,
            None,
            start,
            "u32 count/index exceeds 31-bit limit",
          ),
        )
      } else {
        Ok(v.reinterpret_as_int())
      }
  }
}

///|
fn ByteReader::read_i32_leb(
  self : ByteReader,
  limit : Int,
) -> Result[Int, VmRejection] {
  let start = self.pos
  let mut result : UInt = 0U
  let mut shift = 0
  let mut count = 0
  let mut prev = 0
  while true {
    let b = match self.read_byte(limit) {
      Ok(v) => v.to_int()
      Err(e) => return Err(e)
    }
    count = count + 1
    if count > 5 {
      return Err(
        reject(
          @ct.ProtocolErrorCode::InvalidEncoding,
          None,
          start,
          "i32 LEB128 exceeds 5 bytes",
        ),
      )
    }
    let low = (b & 0x7F).reinterpret_as_uint()
    if count == 5 {
      if (b & 0x80) != 0 {
        return Err(
          reject(
            @ct.ProtocolErrorCode::InvalidEncoding,
            None,
            start,
            "i32 LEB128 exceeds 5 bytes",
          ),
        )
      }
      let sign_bit = b & 0x08
      let high_bits = b & 0x70
      if (sign_bit == 0 && high_bits != 0) ||
        (sign_bit != 0 && high_bits != 0x70) {
        return Err(
          reject(
            @ct.ProtocolErrorCode::InvalidEncoding,
            None,
            start,
            "invalid i32 LEB128 sign extension",
          ),
        )
      }
    }
    result = result | (low << shift)
    shift = shift + 7
    if (b & 0x80) == 0 {
      if count > 1 {
        if (b == 0x00 && (prev & 0x40) == 0) ||
          (b == 0x7F && (prev & 0x40) != 0) {
          return Err(
            reject(
              @ct.ProtocolErrorCode::NonMinimalLength,
              None,
              start,
              "non-minimal i32 LEB128 encoding",
            ),
          )
        }
      }
      if shift < 32 && (b & 0x40) != 0 {
        result = result | (0xFFFFFFFFU << shift)
      }
      return Ok(result.reinterpret_as_int())
    }
    prev = b
  }
  Err(
    reject(
      @ct.ProtocolErrorCode::InvalidEncoding,
      None,
      start,
      "unterminated i32 LEB128",
    ),
  )
}

///|
fn ByteReader::read_i64_leb(
  self : ByteReader,
  limit : Int,
) -> Result[Int64, VmRejection] {
  let start = self.pos
  let mut result : UInt64 = 0UL
  let mut shift = 0
  let mut count = 0
  let mut prev = 0
  while true {
    let b = match self.read_byte(limit) {
      Ok(v) => v.to_int()
      Err(e) => return Err(e)
    }
    count = count + 1
    if count > 10 {
      return Err(
        reject(
          @ct.ProtocolErrorCode::InvalidEncoding,
          None,
          start,
          "i64 LEB128 exceeds 10 bytes",
        ),
      )
    }
    let low = (b & 0x7F).to_uint64()
    if count == 10 {
      if b != 0x00 && b != 0x7F {
        return Err(
          reject(
            @ct.ProtocolErrorCode::InvalidEncoding,
            None,
            start,
            "invalid i64 LEB128 sign extension",
          ),
        )
      }
    }
    result = result | (low << shift)
    shift = shift + 7
    if (b & 0x80) == 0 {
      if count > 1 {
        if (b == 0x00 && (prev & 0x40) == 0) ||
          (b == 0x7F && (prev & 0x40) != 0) {
          return Err(
            reject(
              @ct.ProtocolErrorCode::NonMinimalLength,
              None,
              start,
              "non-minimal i64 LEB128 encoding",
            ),
          )
        }
      }
      if shift < 64 && (b & 0x40) != 0 {
        result = result | (0xFFFFFFFFFFFFFFFFUL << shift)
      }
      return Ok(result.reinterpret_as_int64())
    }
    prev = b
  }
  Err(
    reject(
      @ct.ProtocolErrorCode::InvalidEncoding,
      None,
      start,
      "unterminated i64 LEB128",
    ),
  )
}

///|
fn ByteReader::read_bytes_slice(
  self : ByteReader,
  n : Int,
  limit : Int,
) -> Result[Bytes, VmRejection] {
  let start = self.pos
  if n < 0 ||
    self.pos > limit ||
    n > limit - self.pos ||
    self.pos > self.bytes.length() ||
    n > self.bytes.length() - self.pos {
    return Err(
      reject(
        @ct.ProtocolErrorCode::InvalidEncoding,
        None,
        start,
        "truncated byte slice in Wasm binary",
      ),
    )
  }
  let out = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    out[i] = self.bytes[self.pos + i]
  }
  self.pos = self.pos + n
  Ok(Bytes::from_array(out))
}

///|
fn ByteReader::read_name(
  self : ByteReader,
  limit : Int,
) -> Result[String, VmRejection] {
  let start = self.pos
  let len = match self.read_u32_int(limit) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let raw = match self.read_bytes_slice(len, limit) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  match utf8_bytes_to_string(raw) {
    Some(s) => Ok(s)
    None =>
      Err(
        reject(
          @ct.ProtocolErrorCode::InvalidEncoding,
          None,
          start,
          "invalid UTF-8 name in Wasm binary",
        ),
      )
  }
}

///|
fn decode_valtype(b : Byte, offset : Int) -> Result[ValType, VmRejection] {
  match b {
    b'\x7F' => Ok(ValType::I32)
    b'\x7E' => Ok(ValType::I64)
    b'\x7D' | b'\x7C' =>
      Err(
        reject(
          @ct.ProtocolErrorCode::ForbiddenCapability,
          Some(CapabilityKind::FloatingPoint),
          offset,
          "floating-point value types (f32/f64) are forbidden in consensus Wasm",
        ),
      )
    b'\x7B' | b'\x70' | b'\x6F' | b'\x63' | b'\x64' =>
      Err(
        reject(
          @ct.ProtocolErrorCode::ForbiddenCapability,
          Some(CapabilityKind::UnknownFeature),
          offset,
          "SIMD/reference/GC value types are forbidden in consensus Wasm",
        ),
      )
    _ =>
      Err(
        reject(
          @ct.ProtocolErrorCode::InvalidEncoding,
          None,
          offset,
          "unknown Wasm value type",
        ),
      )
  }
}

///|
fn decode_blocktype(b : Byte, offset : Int) -> Result[BlockType, VmRejection] {
  if b == b'\x40' {
    Ok(BlockType::Empty)
  } else {
    match decode_valtype(b, offset) {
      Ok(vt) => Ok(BlockType::Val(vt))
      Err(e) => Err(e)
    }
  }
}

///|
fn read_memarg(
  r : ByteReader,
  limit : Int,
  max_align_log2 : Int,
  has_memory : Bool,
) -> Result[MemArg, VmRejection] {
  let start = r.pos
  if !has_memory {
    return Err(
      reject(
        @ct.ProtocolErrorCode::InvalidEncoding,
        None,
        start,
        "memory instruction in module without linear memory",
      ),
    )
  }
  let align = match r.read_u32_int(limit) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if align >= 64 {
    return Err(
      reject(
        @ct.ProtocolErrorCode::ForbiddenCapability,
        Some(CapabilityKind::UnknownFeature),
        start,
        "multi-memory memarg flag is forbidden in consensus Wasm",
      ),
    )
  }
  if align > max_align_log2 {
    return Err(
      reject(
        @ct.ProtocolErrorCode::InvalidEncoding,
        None,
        start,
        "memory instruction alignment exceeds natural width",
      ),
    )
  }
  let offset_u32 = match r.read_u32_leb(limit) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok({ align, offset: offset_u32.reinterpret_as_int() })
}

///|
priv enum StackVal {
  Known(ValType)
  Unknown
}

///|
priv enum CtrlKind {
  Func
  Block
  Loop
  If
  Else
}

///|
priv struct CtrlFrame {
  mut kind : CtrlKind
  start_pc : Int
  mut else_pc : Int
  result_types : Array[ValType]
  height : Int
  mut is_unreachable : Bool
}

///|
fn pop_any(
  val_stack : Array[StackVal],
  frame : CtrlFrame,
  offset : Int,
) -> Result[StackVal, VmRejection] {
  if val_stack.length() == frame.height {
    if frame.is_unreachable {
      return Ok(StackVal::Unknown)
    }
    return Err(
      reject(
        @ct.ProtocolErrorCode::InvalidEncoding,
        None,
        offset,
        "Wasm operand stack underflow",
      ),
    )
  }
  Ok(val_stack.pop().unwrap())
}

///|
fn pop_expected(
  val_stack : Array[StackVal],
  frame : CtrlFrame,
  expected : ValType,
  offset : Int,
) -> Result[Unit, VmRejection] {
  match pop_any(val_stack, frame, offset) {
    Err(e) => Err(e)
    Ok(StackVal::Unknown) => Ok(())
    Ok(StackVal::Known(actual)) =>
      if actual == expected {
        Ok(())
      } else {
        Err(
          reject(
            @ct.ProtocolErrorCode::InvalidEncoding,
            None,
            offset,
            "Wasm operand type mismatch",
          ),
        )
      }
  }
}

///|
fn pop_types_rev(
  val_stack : Array[StackVal],
  frame : CtrlFrame,
  expected : Array[ValType],
  offset : Int,
) -> Result[Unit, VmRejection] {
  let mut i = expected.length() - 1
  while i >= 0 {
    match pop_expected(val_stack, frame, expected[i], offset) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    i = i - 1
  }
  Ok(())
}

///|
fn push_types(val_stack : Array[StackVal], ts : Array[ValType]) -> Unit {
  for t in ts {
    val_stack.push(StackVal::Known(t))
  }
}

///|
fn set_unreachable(val_stack : Array[StackVal], frame : CtrlFrame) -> Unit {
  while val_stack.length() > frame.height {
    let _ = val_stack.pop()
  }
  frame.is_unreachable = true
}

///|
fn label_types_of(frame : CtrlFrame) -> Array[ValType] {
  match frame.kind {
    Loop => []
    Func | Block | If | Else => frame.result_types
  }
}

///|
fn block_result_types(bt : BlockType) -> Array[ValType] {
  match bt {
    Empty => []
    Val(t) => [t]
  }
}

///|
fn decode_and_validate_func_body(
  r : ByteReader,
  body_end : Int,
  func_type_idx : Int,
  types : Array[FuncType],
  all_func_type_idxs : Array[Int],
  globals : Array[GlobalDef],
  has_memory : Bool,
  limits : VmLimits,
) -> Result[FuncBody, VmRejection] {
  let ftype = types[func_type_idx]
  if ftype.params.length() > limits.max_locals_per_func {
    return Err(
      reject(
        @ct.ProtocolErrorCode::SizeLimitExceeded,
        None,
        r.pos,
        "function parameter count exceeds admission ceiling",
      ),
    )
  }
  let local_types : Array[ValType] = []
  for p in ftype.params {
    local_types.push(p)
  }
  let extra_locals : Array[ValType] = []
  let decl_off = r.pos
  let local_decl_groups = match r.read_u32_int(body_end) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if local_decl_groups < 0 || local_decl_groups > body_end - r.pos {
    return Err(
      reject(
        @ct.ProtocolErrorCode::InvalidEncoding,
        None,
        decl_off,
        "local declaration group count exceeds remaining function body bytes",
      ),
    )
  }
  for _g = 0; _g < local_decl_groups; _g = _g + 1 {
    let count_off = r.pos
    let count = match r.read_u32_int(body_end) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let vt_off = r.pos
    let vt_byte = match r.read_byte(body_end) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let vt = match decode_valtype(vt_byte, vt_off) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if count < 0 || count > limits.max_locals_per_func - local_types.length() {
      return Err(
        reject(
          @ct.ProtocolErrorCode::SizeLimitExceeded,
          None,
          count_off,
          "function local count exceeds admission ceiling",
        ),
      )
    }
    for _k = 0; _k < count; _k = _k + 1 {
      local_types.push(vt)
      extra_locals.push(vt)
    }
  }

  let code : Array[Instr] = []
  let end_pc : Array[Int] = []
  let else_pc : Array[Int] = []
  let val_stack : Array[StackVal] = []
  let ctrl_stack : Array[CtrlFrame] = [
    {
      kind: CtrlKind::Func,
      start_pc: -1,
      else_pc: -1,
      result_types: ftype.results,
      height: 0,
      is_unreachable: false,
    },
  ]

  while ctrl_stack.length() > 0 {
    let op_off = r.pos
    let op_byte = match r.read_byte(body_end) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let cur = ctrl_stack[ctrl_stack.length() - 1]
    let pc = code.length()
    match op_byte {
      b'\x00' => {
        // unreachable
        set_unreachable(val_stack, cur)
        code.push(Instr::Unreachable)
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x01' => {
        // nop
        code.push(Instr::Nop)
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x02' => {
        // block
        let bt_off = r.pos
        let bt_b = match r.read_byte(body_end) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let bt = match decode_blocktype(bt_b, bt_off) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if ctrl_stack.length() >= limits.max_control_depth {
          return Err(
            reject(
              @ct.ProtocolErrorCode::DepthLimitExceeded,
              None,
              op_off,
              "control-flow nesting depth exceeds admission limit",
            ),
          )
        }
        code.push(Instr::Block(bt))
        end_pc.push(-1)
        else_pc.push(-1)
        ctrl_stack.push({
          kind: CtrlKind::Block,
          start_pc: pc,
          else_pc: -1,
          result_types: block_result_types(bt),
          height: val_stack.length(),
          is_unreachable: false,
        })
      }
      b'\x03' => {
        // loop
        let bt_off = r.pos
        let bt_b = match r.read_byte(body_end) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let bt = match decode_blocktype(bt_b, bt_off) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if ctrl_stack.length() >= limits.max_control_depth {
          return Err(
            reject(
              @ct.ProtocolErrorCode::DepthLimitExceeded,
              None,
              op_off,
              "control-flow nesting depth exceeds admission limit",
            ),
          )
        }
        code.push(Instr::Loop(bt))
        end_pc.push(-1)
        else_pc.push(-1)
        ctrl_stack.push({
          kind: CtrlKind::Loop,
          start_pc: pc,
          else_pc: -1,
          result_types: block_result_types(bt),
          height: val_stack.length(),
          is_unreachable: false,
        })
      }
      b'\x04' => {
        // if
        let bt_off = r.pos
        let bt_b = match r.read_byte(body_end) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let bt = match decode_blocktype(bt_b, bt_off) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        match pop_expected(val_stack, cur, ValType::I32, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        if ctrl_stack.length() >= limits.max_control_depth {
          return Err(
            reject(
              @ct.ProtocolErrorCode::DepthLimitExceeded,
              None,
              op_off,
              "control-flow nesting depth exceeds admission limit",
            ),
          )
        }
        code.push(Instr::If(bt))
        end_pc.push(-1)
        else_pc.push(-1)
        ctrl_stack.push({
          kind: CtrlKind::If,
          start_pc: pc,
          else_pc: -1,
          result_types: block_result_types(bt),
          height: val_stack.length(),
          is_unreachable: false,
        })
      }
      b'\x05' => {
        // else
        match cur.kind {
          CtrlKind::If => ()
          _ =>
            return Err(
              reject(
                @ct.ProtocolErrorCode::InvalidEncoding,
                None,
                op_off,
                "else without matching if",
              ),
            )
        }
        match pop_types_rev(val_stack, cur, cur.result_types, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        if val_stack.length() != cur.height && !cur.is_unreachable {
          return Err(
            reject(
              @ct.ProtocolErrorCode::InvalidEncoding,
              None,
              op_off,
              "leftover stack values before else",
            ),
          )
        }
        while val_stack.length() > cur.height {
          let _ = val_stack.pop()
        }
        else_pc[cur.start_pc] = pc
        cur.kind = CtrlKind::Else
        cur.else_pc = pc
        cur.is_unreachable = false
        code.push(Instr::Else)
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x0B' => {
        // end
        match cur.kind {
          CtrlKind::If =>
            if cur.result_types.length() > 0 {
              return Err(
                reject(
                  @ct.ProtocolErrorCode::InvalidEncoding,
                  None,
                  op_off,
                  "value-producing if block missing else branch",
                ),
              )
            }
          _ => ()
        }
        match pop_types_rev(val_stack, cur, cur.result_types, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        if val_stack.length() != cur.height && !cur.is_unreachable {
          return Err(
            reject(
              @ct.ProtocolErrorCode::InvalidEncoding,
              None,
              op_off,
              "leftover stack values at end of block/function",
            ),
          )
        }
        while val_stack.length() > cur.height {
          let _ = val_stack.pop()
        }
        let popped = ctrl_stack.pop().unwrap()
        if popped.start_pc >= 0 {
          end_pc[popped.start_pc] = pc
        }
        if popped.else_pc >= 0 {
          end_pc[popped.else_pc] = pc
        }
        if ctrl_stack.length() > 0 {
          push_types(val_stack, popped.result_types)
        }
        code.push(Instr::End)
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x0C' => {
        // br
        let label = match r.read_u32_int(body_end) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if label < 0 || label >= ctrl_stack.length() {
          return Err(
            reject(
              @ct.ProtocolErrorCode::InvalidEncoding,
              None,
              op_off,
              "br label index out of bounds",
            ),
          )
        }
        let target = ctrl_stack[ctrl_stack.length() - 1 - label]
        match pop_types_rev(val_stack, cur, label_types_of(target), op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        set_unreachable(val_stack, cur)
        code.push(Instr::Br(label))
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x0D' => {
        // br_if
        let label = match r.read_u32_int(body_end) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if label < 0 || label >= ctrl_stack.length() {
          return Err(
            reject(
              @ct.ProtocolErrorCode::InvalidEncoding,
              None,
              op_off,
              "br_if label index out of bounds",
            ),
          )
        }
        match pop_expected(val_stack, cur, ValType::I32, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        let target = ctrl_stack[ctrl_stack.length() - 1 - label]
        let lts = label_types_of(target)
        match pop_types_rev(val_stack, cur, lts, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        push_types(val_stack, lts)
        code.push(Instr::BrIf(label))
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x0E' => {
        // br_table
        let n = match r.read_u32_int(body_end) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if n < 0 || n > 1024 {
          return Err(
            reject(
              @ct.ProtocolErrorCode::SizeLimitExceeded,
              None,
              op_off,
              "br_table exceeds admission limit",
            ),
          )
        }
        if n > body_end - r.pos {
          return Err(
            reject(
              @ct.ProtocolErrorCode::InvalidEncoding,
              None,
              op_off,
              "br_table count exceeds remaining function body bytes",
            ),
          )
        }
        let labels : Array[Int] = []
        for _i = 0; _i < n; _i = _i + 1 {
          let l = match r.read_u32_int(body_end) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          if l < 0 || l >= ctrl_stack.length() {
            return Err(
              reject(
                @ct.ProtocolErrorCode::InvalidEncoding,
                None,
                op_off,
                "br_table label out of bounds",
              ),
            )
          }
          labels.push(l)
        }
        let def_label = match r.read_u32_int(body_end) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if def_label < 0 || def_label >= ctrl_stack.length() {
          return Err(
            reject(
              @ct.ProtocolErrorCode::InvalidEncoding,
              None,
              op_off,
              "br_table default label out of bounds",
            ),
          )
        }
        match pop_expected(val_stack, cur, ValType::I32, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        let def_target = ctrl_stack[ctrl_stack.length() - 1 - def_label]
        let def_types = label_types_of(def_target)
        for l in labels {
          let t = ctrl_stack[ctrl_stack.length() - 1 - l]
          if label_types_of(t) != def_types {
            return Err(
              reject(
                @ct.ProtocolErrorCode::InvalidEncoding,
                None,
                op_off,
                "br_table target label type mismatch",
              ),
            )
          }
        }
        match pop_types_rev(val_stack, cur, def_types, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        set_unreachable(val_stack, cur)
        code.push(Instr::BrTable(labels, def_label))
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x0F' => {
        // return
        match pop_types_rev(val_stack, cur, ctrl_stack[0].result_types, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        set_unreachable(val_stack, cur)
        code.push(Instr::Return)
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x10' => {
        // call
        let fidx = match r.read_u32_int(body_end) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if fidx < 0 || fidx >= all_func_type_idxs.length() {
          return Err(
            reject(
              @ct.ProtocolErrorCode::InvalidEncoding,
              None,
              op_off,
              "call function index out of bounds",
            ),
          )
        }
        let callee_ty = types[all_func_type_idxs[fidx]]
        match pop_types_rev(val_stack, cur, callee_ty.params, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        push_types(val_stack, callee_ty.results)
        code.push(Instr::Call(fidx))
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x11' =>
        return Err(
          reject(
            @ct.ProtocolErrorCode::ForbiddenCapability,
            Some(CapabilityKind::DynamicLoad),
            op_off,
            "call_indirect instruction is forbidden in consensus Wasm",
          ),
        )
      b'\x12' | b'\x13' =>
        return Err(
          reject(
            @ct.ProtocolErrorCode::ForbiddenCapability,
            Some(CapabilityKind::UnknownFeature),
            op_off,
            "tail-call instructions are forbidden in consensus Wasm",
          ),
        )
      b'\x06' | b'\x07' | b'\x08' | b'\x09' | b'\x0A' =>
        return Err(
          reject(
            @ct.ProtocolErrorCode::ForbiddenCapability,
            Some(CapabilityKind::UnknownFeature),
            op_off,
            "exception-handling instructions are forbidden in consensus Wasm",
          ),
        )
      b'\x1A' => {
        // drop
        match pop_any(val_stack, cur, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        code.push(Instr::Drop)
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x1B' => {
        // select
        match pop_expected(val_stack, cur, ValType::I32, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        let t2 = match pop_any(val_stack, cur, op_off) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let t1 = match pop_any(val_stack, cur, op_off) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let res = match (t1, t2) {
          (Known(a), Known(b)) =>
            if a == b {
              StackVal::Known(a)
            } else {
              return Err(
                reject(
                  @ct.ProtocolErrorCode::InvalidEncoding,
                  None,
                  op_off,
                  "select operand type mismatch",
                ),
              )
            }
          (Known(a), Unknown) => StackVal::Known(a)
          (Unknown, Known(b)) => StackVal::Known(b)
          (Unknown, Unknown) => StackVal::Unknown
        }
        val_stack.push(res)
        code.push(Instr::Select)
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x20' => {
        // local.get
        let idx = match r.read_u32_int(body_end) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if idx < 0 || idx >= local_types.length() {
          return Err(
            reject(
              @ct.ProtocolErrorCode::InvalidEncoding,
              None,
              op_off,
              "local.get index out of bounds",
            ),
          )
        }
        val_stack.push(StackVal::Known(local_types[idx]))
        code.push(Instr::LocalGet(idx))
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x21' => {
        // local.set
        let idx = match r.read_u32_int(body_end) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if idx < 0 || idx >= local_types.length() {
          return Err(
            reject(
              @ct.ProtocolErrorCode::InvalidEncoding,
              None,
              op_off,
              "local.set index out of bounds",
            ),
          )
        }
        match pop_expected(val_stack, cur, local_types[idx], op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        code.push(Instr::LocalSet(idx))
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x22' => {
        // local.tee
        let idx = match r.read_u32_int(body_end) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if idx < 0 || idx >= local_types.length() {
          return Err(
            reject(
              @ct.ProtocolErrorCode::InvalidEncoding,
              None,
              op_off,
              "local.tee index out of bounds",
            ),
          )
        }
        match pop_expected(val_stack, cur, local_types[idx], op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        val_stack.push(StackVal::Known(local_types[idx]))
        code.push(Instr::LocalTee(idx))
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x23' => {
        // global.get
        let idx = match r.read_u32_int(body_end) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if idx < 0 || idx >= globals.length() {
          return Err(
            reject(
              @ct.ProtocolErrorCode::InvalidEncoding,
              None,
              op_off,
              "global.get index out of bounds",
            ),
          )
        }
        val_stack.push(StackVal::Known(globals[idx].val_type))
        code.push(Instr::GlobalGet(idx))
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x24' => {
        // global.set
        let idx = match r.read_u32_int(body_end) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if idx < 0 || idx >= globals.length() {
          return Err(
            reject(
              @ct.ProtocolErrorCode::InvalidEncoding,
              None,
              op_off,
              "global.set index out of bounds",
            ),
          )
        }
        if !globals[idx].mutable {
          return Err(
            reject(
              @ct.ProtocolErrorCode::InvalidEncoding,
              None,
              op_off,
              "global.set on immutable global",
            ),
          )
        }
        match pop_expected(val_stack, cur, globals[idx].val_type, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        code.push(Instr::GlobalSet(idx))
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x28' => {
        let ma = match read_memarg(r, body_end, 2, has_memory) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        match pop_expected(val_stack, cur, ValType::I32, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        val_stack.push(StackVal::Known(ValType::I32))
        code.push(Instr::I32Load(ma))
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x29' => {
        let ma = match read_memarg(r, body_end, 3, has_memory) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        match pop_expected(val_stack, cur, ValType::I32, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        val_stack.push(StackVal::Known(ValType::I64))
        code.push(Instr::I64Load(ma))
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x2C' | b'\x2D' | b'\x2E' | b'\x2F' => {
        let max_al = if op_byte == b'\x2C' || op_byte == b'\x2D' { 0 } else { 1 }
        let ma = match read_memarg(r, body_end, max_al, has_memory) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        match pop_expected(val_stack, cur, ValType::I32, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        val_stack.push(StackVal::Known(ValType::I32))
        let ins = match op_byte {
          b'\x2C' => Instr::I32Load8S(ma)
          b'\x2D' => Instr::I32Load8U(ma)
          b'\x2E' => Instr::I32Load16S(ma)
          _ => Instr::I32Load16U(ma)
        }
        code.push(ins)
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x30' | b'\x31' | b'\x32' | b'\x33' | b'\x34' | b'\x35' => {
        let max_al = match op_byte {
          b'\x30' | b'\x31' => 0
          b'\x32' | b'\x33' => 1
          _ => 2
        }
        let ma = match read_memarg(r, body_end, max_al, has_memory) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        match pop_expected(val_stack, cur, ValType::I32, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        val_stack.push(StackVal::Known(ValType::I64))
        let ins = match op_byte {
          b'\x30' => Instr::I64Load8S(ma)
          b'\x31' => Instr::I64Load8U(ma)
          b'\x32' => Instr::I64Load16S(ma)
          b'\x33' => Instr::I64Load16U(ma)
          b'\x34' => Instr::I64Load32S(ma)
          _ => Instr::I64Load32U(ma)
        }
        code.push(ins)
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x36' | b'\x3A' | b'\x3B' => {
        let max_al = match op_byte {
          b'\x3A' => 0
          b'\x3B' => 1
          _ => 2
        }
        let ma = match read_memarg(r, body_end, max_al, has_memory) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        match pop_expected(val_stack, cur, ValType::I32, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        match pop_expected(val_stack, cur, ValType::I32, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        let ins = match op_byte {
          b'\x36' => Instr::I32Store(ma)
          b'\x3A' => Instr::I32Store8(ma)
          _ => Instr::I32Store16(ma)
        }
        code.push(ins)
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x37' | b'\x3C' | b'\x3D' | b'\x3E' => {
        let max_al = match op_byte {
          b'\x3C' => 0
          b'\x3D' => 1
          b'\x3E' => 2
          _ => 3
        }
        let ma = match read_memarg(r, body_end, max_al, has_memory) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        match pop_expected(val_stack, cur, ValType::I64, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        match pop_expected(val_stack, cur, ValType::I32, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        let ins = match op_byte {
          b'\x37' => Instr::I64Store(ma)
          b'\x3C' => Instr::I64Store8(ma)
          b'\x3D' => Instr::I64Store16(ma)
          _ => Instr::I64Store32(ma)
        }
        code.push(ins)
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x3F' => {
        // memory.size
        if !has_memory {
          return Err(
            reject(
              @ct.ProtocolErrorCode::InvalidEncoding,
              None,
              op_off,
              "memory.size without declared memory",
            ),
          )
        }
        let mem_idx = match r.read_byte(body_end) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if mem_idx != b'\x00' {
          return Err(
            reject(
              @ct.ProtocolErrorCode::ForbiddenCapability,
              Some(CapabilityKind::UnknownFeature),
              op_off,
              "multi-memory memory.size forbidden",
            ),
          )
        }
        val_stack.push(StackVal::Known(ValType::I32))
        code.push(Instr::MemorySize)
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x40' => {
        // memory.grow
        if !has_memory {
          return Err(
            reject(
              @ct.ProtocolErrorCode::InvalidEncoding,
              None,
              op_off,
              "memory.grow without declared memory",
            ),
          )
        }
        let mem_idx = match r.read_byte(body_end) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if mem_idx != b'\x00' {
          return Err(
            reject(
              @ct.ProtocolErrorCode::ForbiddenCapability,
              Some(CapabilityKind::UnknownFeature),
              op_off,
              "multi-memory memory.grow forbidden",
            ),
          )
        }
        match pop_expected(val_stack, cur, ValType::I32, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        val_stack.push(StackVal::Known(ValType::I32))
        code.push(Instr::MemoryGrow)
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x41' => {
        let v = match r.read_i32_leb(body_end) {
          Ok(n) => n
          Err(e) => return Err(e)
        }
        val_stack.push(StackVal::Known(ValType::I32))
        code.push(Instr::I32Const(v))
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x42' => {
        let v = match r.read_i64_leb(body_end) {
          Ok(n) => n
          Err(e) => return Err(e)
        }
        val_stack.push(StackVal::Known(ValType::I64))
        code.push(Instr::I64Const(v))
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x45' => {
        match pop_expected(val_stack, cur, ValType::I32, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        val_stack.push(StackVal::Known(ValType::I32))
        code.push(Instr::I32Eqz)
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x46'
      | b'\x47'
      | b'\x48'
      | b'\x49'
      | b'\x4A'
      | b'\x4B'
      | b'\x4C'
      | b'\x4D'
      | b'\x4E'
      | b'\x4F' => {
        match pop_expected(val_stack, cur, ValType::I32, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        match pop_expected(val_stack, cur, ValType::I32, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        val_stack.push(StackVal::Known(ValType::I32))
        let ins = match op_byte {
          b'\x46' => Instr::I32Eq
          b'\x47' => Instr::I32Ne
          b'\x48' => Instr::I32LtS
          b'\x49' => Instr::I32LtU
          b'\x4A' => Instr::I32GtS
          b'\x4B' => Instr::I32GtU
          b'\x4C' => Instr::I32LeS
          b'\x4D' => Instr::I32LeU
          b'\x4E' => Instr::I32GeS
          _ => Instr::I32GeU
        }
        code.push(ins)
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x50' => {
        match pop_expected(val_stack, cur, ValType::I64, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        val_stack.push(StackVal::Known(ValType::I32))
        code.push(Instr::I64Eqz)
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x51'
      | b'\x52'
      | b'\x53'
      | b'\x54'
      | b'\x55'
      | b'\x56'
      | b'\x57'
      | b'\x58'
      | b'\x59'
      | b'\x5A' => {
        match pop_expected(val_stack, cur, ValType::I64, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        match pop_expected(val_stack, cur, ValType::I64, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        val_stack.push(StackVal::Known(ValType::I32))
        let ins = match op_byte {
          b'\x51' => Instr::I64Eq
          b'\x52' => Instr::I64Ne
          b'\x53' => Instr::I64LtS
          b'\x54' => Instr::I64LtU
          b'\x55' => Instr::I64GtS
          b'\x56' => Instr::I64GtU
          b'\x57' => Instr::I64LeS
          b'\x58' => Instr::I64LeU
          b'\x59' => Instr::I64GeS
          _ => Instr::I64GeU
        }
        code.push(ins)
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x67' | b'\x68' | b'\x69' => {
        match pop_expected(val_stack, cur, ValType::I32, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        val_stack.push(StackVal::Known(ValType::I32))
        let ins = match op_byte {
          b'\x67' => Instr::I32Clz
          b'\x68' => Instr::I32Ctz
          _ => Instr::I32Popcnt
        }
        code.push(ins)
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x6A'
      | b'\x6B'
      | b'\x6C'
      | b'\x6D'
      | b'\x6E'
      | b'\x6F'
      | b'\x70'
      | b'\x71'
      | b'\x72'
      | b'\x73'
      | b'\x74'
      | b'\x75'
      | b'\x76'
      | b'\x77'
      | b'\x78' => {
        match pop_expected(val_stack, cur, ValType::I32, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        match pop_expected(val_stack, cur, ValType::I32, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        val_stack.push(StackVal::Known(ValType::I32))
        let ins = match op_byte {
          b'\x6A' => Instr::I32Add
          b'\x6B' => Instr::I32Sub
          b'\x6C' => Instr::I32Mul
          b'\x6D' => Instr::I32DivS
          b'\x6E' => Instr::I32DivU
          b'\x6F' => Instr::I32RemS
          b'\x70' => Instr::I32RemU
          b'\x71' => Instr::I32And
          b'\x72' => Instr::I32Or
          b'\x73' => Instr::I32Xor
          b'\x74' => Instr::I32Shl
          b'\x75' => Instr::I32ShrS
          b'\x76' => Instr::I32ShrU
          b'\x77' => Instr::I32Rotl
          _ => Instr::I32Rotr
        }
        code.push(ins)
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x79' | b'\x7A' | b'\x7B' => {
        match pop_expected(val_stack, cur, ValType::I64, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        val_stack.push(StackVal::Known(ValType::I64))
        let ins = match op_byte {
          b'\x79' => Instr::I64Clz
          b'\x7A' => Instr::I64Ctz
          _ => Instr::I64Popcnt
        }
        code.push(ins)
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\x7C'
      | b'\x7D'
      | b'\x7E'
      | b'\x7F'
      | b'\x80'
      | b'\x81'
      | b'\x82'
      | b'\x83'
      | b'\x84'
      | b'\x85'
      | b'\x86'
      | b'\x87'
      | b'\x88'
      | b'\x89'
      | b'\x8A' => {
        match pop_expected(val_stack, cur, ValType::I64, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        match pop_expected(val_stack, cur, ValType::I64, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        val_stack.push(StackVal::Known(ValType::I64))
        let ins = match op_byte {
          b'\x7C' => Instr::I64Add
          b'\x7D' => Instr::I64Sub
          b'\x7E' => Instr::I64Mul
          b'\x7F' => Instr::I64DivS
          b'\x80' => Instr::I64DivU
          b'\x81' => Instr::I64RemS
          b'\x82' => Instr::I64RemU
          b'\x83' => Instr::I64And
          b'\x84' => Instr::I64Or
          b'\x85' => Instr::I64Xor
          b'\x86' => Instr::I64Shl
          b'\x87' => Instr::I64ShrS
          b'\x88' => Instr::I64ShrU
          b'\x89' => Instr::I64Rotl
          _ => Instr::I64Rotr
        }
        code.push(ins)
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\xA7' => {
        match pop_expected(val_stack, cur, ValType::I64, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        val_stack.push(StackVal::Known(ValType::I32))
        code.push(Instr::I32WrapI64)
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\xAC' => {
        match pop_expected(val_stack, cur, ValType::I32, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        val_stack.push(StackVal::Known(ValType::I64))
        code.push(Instr::I64ExtendI32S)
        end_pc.push(-1)
        else_pc.push(-1)
      }
      b'\xAD' => {
        match pop_expected(val_stack, cur, ValType::I32, op_off) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        val_stack.push(StackVal::Known(ValType::I64))
        code.push(Instr::I64ExtendI32U)
        end_pc.push(-1)
        else_pc.push(-1)
      }
      // Explicitly classify forbidden opcodes (even in unreachable code! SCR-007)
      b'\xFE' =>
        return Err(
          reject(
            @ct.ProtocolErrorCode::ForbiddenCapability,
            Some(CapabilityKind::Threading),
            op_off,
            "atomic/threading Wasm instruction (0xFE) forbidden even in unreachable code",
          ),
        )
      b'\xFD' =>
        return Err(
          reject(
            @ct.ProtocolErrorCode::ForbiddenCapability,
            Some(CapabilityKind::UnknownFeature),
            op_off,
            "SIMD Wasm instruction (0xFD) forbidden even in unreachable code",
          ),
        )
      b'\xFC' =>
        return Err(
          reject(
            @ct.ProtocolErrorCode::ForbiddenCapability,
            Some(CapabilityKind::UnknownFeature),
            op_off,
            "extended/bulk-memory/table Wasm instruction (0xFC) forbidden even in unreachable code",
          ),
        )
      b'\xFB' =>
        return Err(
          reject(
            @ct.ProtocolErrorCode::ForbiddenCapability,
            Some(CapabilityKind::UnknownFeature),
            op_off,
            "Wasm-GC instruction (0xFB) forbidden even in unreachable code",
          ),
        )
      b'\x2A'
      | b'\x2B'
      | b'\x38'
      | b'\x39'
      | b'\x43'
      | b'\x44'
      | b'\x5B'
      | b'\x5C'
      | b'\x5D'
      | b'\x5E'
      | b'\x5F'
      | b'\x60'
      | b'\x61'
      | b'\x62'
      | b'\x63'
      | b'\x64'
      | b'\x65'
      | b'\x66'
      | b'\x8B'
      | b'\x8C'
      | b'\x8D'
      | b'\x8E'
      | b'\x8F'
      | b'\x90'
      | b'\x91'
      | b'\x92'
      | b'\x93'
      | b'\x94'
      | b'\x95'
      | b'\x96'
      | b'\x97'
      | b'\x98'
      | b'\x99'
      | b'\x9A'
      | b'\x9B'
      | b'\x9C'
      | b'\x9D'
      | b'\x9E'
      | b'\x9F'
      | b'\xA0'
      | b'\xA1'
      | b'\xA2'
      | b'\xA3'
      | b'\xA4'
      | b'\xA5'
      | b'\xA6'
      | b'\xA8'
      | b'\xA9'
      | b'\xAA'
      | b'\xAB'
      | b'\xAE'
      | b'\xAF'
      | b'\xB0'
      | b'\xB1'
      | b'\xB2'
      | b'\xB3'
      | b'\xB4'
      | b'\xB5'
      | b'\xB6'
      | b'\xB7'
      | b'\xB8'
      | b'\xB9'
      | b'\xBA'
      | b'\xBB'
      | b'\xBC'
      | b'\xBD'
      | b'\xBE'
      | b'\xBF' =>
        return Err(
          reject(
            @ct.ProtocolErrorCode::ForbiddenCapability,
            Some(CapabilityKind::FloatingPoint),
            op_off,
            "floating-point Wasm instruction forbidden even in unreachable code",
          ),
        )
      b'\xD0' | b'\xD1' | b'\xD2' | b'\xD3' | b'\xD4' | b'\xD5' | b'\xD6' =>
        return Err(
          reject(
            @ct.ProtocolErrorCode::ForbiddenCapability,
            Some(CapabilityKind::UnknownFeature),
            op_off,
            "reference-type Wasm instruction forbidden even in unreachable code",
          ),
        )
      _ =>
        return Err(
          reject(
            @ct.ProtocolErrorCode::ForbiddenCapability,
            Some(CapabilityKind::UnknownFeature),
            op_off,
            "unknown/unsupported Wasm opcode forbidden in consensus profile",
          ),
        )
    }
  }

  if r.pos != body_end {
    return Err(
      reject(
        @ct.ProtocolErrorCode::TrailingBytes,
        None,
        r.pos,
        "trailing bytes after function body end",
      ),
    )
  }
  Ok({ type_idx: func_type_idx, locals: extra_locals, code, end_pc, else_pc })
}

///|
/// Validates and admits a compiled WebAssembly binary under the consensus policy (`SCR-007`, `SCR-009`).
/// Fixes memory pages, call depth, and output capacity at admission time.
pub fn validate_wasm_module(
  wasm_bytes : Bytes,
  policy : VmAdmissionPolicy,
) -> Result[ValidatedModule, VmRejection] {
  if !policy.gas_schedule.is_valid() {
    return Err(
      reject(
        @ct.ProtocolErrorCode::InvalidEncoding,
        None,
        0,
        "invalid gas schedule (all costs must be >= 1)",
      ),
    )
  }
  if policy.limits.max_memory_pages < 0 ||
    policy.limits.max_memory_pages > 32767 ||
    policy.limits.max_call_depth < 1 ||
    policy.limits.max_control_depth < 1 ||
    policy.limits.max_value_stack < 1 ||
    policy.limits.max_output_bytes < 0 ||
    policy.limits.max_host_calls < 0 ||
    policy.limits.max_module_bytes < 8 ||
    policy.limits.max_functions < 0 ||
    policy.limits.max_functions > 65536 ||
    policy.limits.max_locals_per_func < 0 ||
    policy.limits.max_locals_per_func > 65536 ||
    policy.limits.max_gas < 0L {
    return Err(
      reject(
        @ct.ProtocolErrorCode::InvalidEncoding,
        None,
        0,
        "invalid VM admission ceiling",
      ),
    )
  }
  let total_len = wasm_bytes.length()
  if total_len > policy.limits.max_module_bytes {
    return Err(
      reject(
        @ct.ProtocolErrorCode::SizeLimitExceeded,
        None,
        0,
        "Wasm module size exceeds admission ceiling",
      ),
    )
  }
  if total_len < 8 {
    return Err(
      reject(
        @ct.ProtocolErrorCode::InvalidEncoding,
        None,
        0,
        "Wasm module shorter than 8-byte header",
      ),
    )
  }
  if wasm_bytes[0] != b'\x00' ||
    wasm_bytes[1] != b'\x61' ||
    wasm_bytes[2] != b'\x73' ||
    wasm_bytes[3] != b'\x6D' {
    return Err(
      reject(
        @ct.ProtocolErrorCode::InvalidEncoding,
        None,
        0,
        "invalid Wasm magic header",
      ),
    )
  }
  if wasm_bytes[4] != b'\x01' ||
    wasm_bytes[5] != b'\x00' ||
    wasm_bytes[6] != b'\x00' ||
    wasm_bytes[7] != b'\x00' {
    return Err(
      reject(
        @ct.ProtocolErrorCode::InvalidEncoding,
        None,
        4,
        "unsupported Wasm binary version (only version 1 supported)",
      ),
    )
  }

  let r = ByteReader::new(wasm_bytes)
  r.pos = 8

  let types : Array[FuncType] = []
  let imports : Array[WasmImport] = []
  let defined_func_types : Array[Int] = []
  let all_func_types : Array[Int] = []
  let mut memory : MemoryLimits? = None
  let globals : Array[GlobalDef] = []
  let exports : Array[WasmExport] = []
  let functions : Array[FuncBody] = []
  let data_segments : Array[DataSegment] = []
  let mut last_sec_id = 0
  let mut saw_code_section = false

  while r.pos < total_len {
    let sec_off = r.pos
    let sec_id = match r.read_byte(total_len) {
      Ok(b) => b.to_int()
      Err(e) => return Err(e)
    }
    let sec_len = match r.read_u32_int(total_len) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if sec_len < 0 || sec_len > total_len - r.pos {
      return Err(
        reject(
          @ct.ProtocolErrorCode::InvalidEncoding,
          None,
          sec_off,
          "Wasm section length exceeds binary size",
        ),
      )
    }
    let sec_end = r.pos + sec_len

    if sec_id == 0 {
      if !policy.allow_custom_sections {
        return Err(
          reject(
            @ct.ProtocolErrorCode::ForbiddenCapability,
            Some(CapabilityKind::UnknownFeature),
            sec_off,
            "custom Wasm sections are forbidden by consensus policy",
          ),
        )
      }
      // Still verify valid custom section name
      match r.read_name(sec_end) {
        Err(e) => return Err(e)
        Ok(_) => r.pos = sec_end
      }
      continue
    }

    if sec_id > 11 {
      return Err(
        reject(
          @ct.ProtocolErrorCode::ForbiddenCapability,
          Some(CapabilityKind::UnknownFeature),
          sec_off,
          "unsupported Wasm section (bulk-memory DataCount or unknown extension)",
        ),
      )
    }

    if sec_id <= last_sec_id {
      return Err(
        reject(
          @ct.ProtocolErrorCode::InvalidFieldOrder,
          None,
          sec_off,
          "duplicate or out-of-order Wasm section",
        ),
      )
    }
    last_sec_id = sec_id

    match sec_id {
      1 => {
        // Type section
        let count = match r.read_u32_int(sec_end) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if count < 0 || count > policy.limits.max_functions * 2 {
          return Err(
            reject(
              @ct.ProtocolErrorCode::SizeLimitExceeded,
              None,
              sec_off,
              "type section count exceeds admission limit",
            ),
          )
        }
        if count > sec_end - r.pos {
          return Err(
            reject(
              @ct.ProtocolErrorCode::InvalidEncoding,
              None,
              sec_off,
              "type section count exceeds remaining section bytes",
            ),
          )
        }
        for _i = 0; _i < count; _i = _i + 1 {
          let tag_off = r.pos
          let tag = match r.read_byte(sec_end) {
            Ok(b) => b
            Err(e) => return Err(e)
          }
          if tag != b'\x60' {
            return Err(
              reject(
                @ct.ProtocolErrorCode::ForbiddenCapability,
                Some(CapabilityKind::UnknownFeature),
                tag_off,
                "non-function type tag (GC/struct/array) forbidden in consensus Wasm",
              ),
            )
          }
          let pcount_off = r.pos
          let pcount = match r.read_u32_int(sec_end) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          if pcount < 0 || pcount > policy.limits.max_locals_per_func {
            return Err(
              reject(
                @ct.ProtocolErrorCode::SizeLimitExceeded,
                None,
                pcount_off,
                "function type parameter count exceeds admission ceiling",
              ),
            )
          }
          if pcount > sec_end - r.pos {
            return Err(
              reject(
                @ct.ProtocolErrorCode::InvalidEncoding,
                None,
                pcount_off,
                "function type parameter count exceeds remaining section bytes",
              ),
            )
          }
          let params : Array[ValType] = []
          for _p = 0; _p < pcount; _p = _p + 1 {
            let vo = r.pos
            let vb = match r.read_byte(sec_end) {
              Ok(b) => b
              Err(e) => return Err(e)
            }
            match decode_valtype(vb, vo) {
              Ok(vt) => params.push(vt)
              Err(e) => return Err(e)
            }
          }
          let rcount = match r.read_u32_int(sec_end) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          if rcount > 1 {
            return Err(
              reject(
                @ct.ProtocolErrorCode::ForbiddenCapability,
                Some(CapabilityKind::UnknownFeature),
                r.pos,
                "multi-value returns are forbidden in consensus MVP profile",
              ),
            )
          }
          let results : Array[ValType] = []
          for _q = 0; _q < rcount; _q = _q + 1 {
            let vo = r.pos
            let vb = match r.read_byte(sec_end) {
              Ok(b) => b
              Err(e) => return Err(e)
            }
            match decode_valtype(vb, vo) {
              Ok(vt) => results.push(vt)
              Err(e) => return Err(e)
            }
          }
          types.push({ params, results })
        }
      }
      2 => {
        // Import section: strictly gate against deterministic Host ABI (`SCR-007`)
        let count = match r.read_u32_int(sec_end) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if count < 0 || count > policy.limits.max_functions {
          return Err(
            reject(
              @ct.ProtocolErrorCode::SizeLimitExceeded,
              None,
              sec_off,
              "import section count exceeds admission limit",
            ),
          )
        }
        if count > sec_end - r.pos {
          return Err(
            reject(
              @ct.ProtocolErrorCode::InvalidEncoding,
              None,
              sec_off,
              "import section count exceeds remaining section bytes",
            ),
          )
        }
        for _i = 0; _i < count; _i = _i + 1 {
          let imp_off = r.pos
          let mod_name = match r.read_name(sec_end) {
            Ok(s) => s
            Err(e) => return Err(e)
          }
          let fld_name = match r.read_name(sec_end) {
            Ok(s) => s
            Err(e) => return Err(e)
          }
          let kind = match r.read_byte(sec_end) {
            Ok(b) => b
            Err(e) => return Err(e)
          }
          match classify_ambient_capability(mod_name, fld_name) {
            Some(cap) =>
              return Err(
                reject(
                  @ct.ProtocolErrorCode::ForbiddenCapability,
                  Some(cap),
                  imp_off,
                  "forbidden ambient Wasm import: " + mod_name + "::" + fld_name,
                ),
              )
            None => ()
          }
          if kind != b'\x00' {
            return Err(
              reject(
                @ct.ProtocolErrorCode::ForbiddenCapability,
                Some(CapabilityKind::UnrestrictedFfi),
                imp_off,
                "only allowlisted deterministic host function imports are permitted",
              ),
            )
          }
          let tidx = match r.read_u32_int(sec_end) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          if tidx < 0 || tidx >= types.length() {
            return Err(
              reject(
                @ct.ProtocolErrorCode::InvalidEncoding,
                None,
                imp_off,
                "import type index out of bounds",
              ),
            )
          }
          match HostAbiFn::lookup(mod_name, fld_name) {
            None =>
              return Err(
                reject(
                  @ct.ProtocolErrorCode::ForbiddenCapability,
                  Some(CapabilityKind::UnknownImport),
                  imp_off,
                  "undeclared Wasm host import not in selune_v1 ABI: " +
                  mod_name +
                  "::" +
                  fld_name,
                ),
              )
            Some(hfn) => {
              if types[tidx] != hfn.signature() {
                return Err(
                  reject(
                    @ct.ProtocolErrorCode::ForbiddenCapability,
                    Some(CapabilityKind::UnknownImport),
                    imp_off,
                    "host ABI import signature mismatch for " +
                    mod_name +
                    "::" +
                    fld_name,
                  ),
                )
              }
              imports.push({
                module_name: mod_name,
                field_name: fld_name,
                type_idx: tidx,
                host_fn: hfn,
              })
              all_func_types.push(tidx)
            }
          }
        }
      }
      3 => {
        // Function section
        let count = match r.read_u32_int(sec_end) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if count < 0 || count > policy.limits.max_functions {
          return Err(
            reject(
              @ct.ProtocolErrorCode::SizeLimitExceeded,
              None,
              sec_off,
              "defined function count exceeds admission limit",
            ),
          )
        }
        if count > sec_end - r.pos {
          return Err(
            reject(
              @ct.ProtocolErrorCode::InvalidEncoding,
              None,
              sec_off,
              "function section count exceeds remaining section bytes",
            ),
          )
        }
        for _i = 0; _i < count; _i = _i + 1 {
          let fo = r.pos
          let tidx = match r.read_u32_int(sec_end) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          if tidx < 0 || tidx >= types.length() {
            return Err(
              reject(
                @ct.ProtocolErrorCode::InvalidEncoding,
                None,
                fo,
                "function type index out of bounds",
              ),
            )
          }
          defined_func_types.push(tidx)
          all_func_types.push(tidx)
        }
      }
      4 =>
        return Err(
          reject(
            @ct.ProtocolErrorCode::ForbiddenCapability,
            Some(CapabilityKind::DynamicLoad),
            sec_off,
            "Wasm table section is forbidden in consensus profile",
          ),
        )
      5 => {
        // Memory section
        let count = match r.read_u32_int(sec_end) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if count > 1 {
          return Err(
            reject(
              @ct.ProtocolErrorCode::ForbiddenCapability,
              Some(CapabilityKind::UnknownFeature),
              sec_off,
              "multi-memory is forbidden in consensus Wasm",
            ),
          )
        }
        if count == 1 {
          let flag_off = r.pos
          let flags = match r.read_byte(sec_end) {
            Ok(b) => b
            Err(e) => return Err(e)
          }
          match flags {
            b'\x00' => {
              let init_p = match r.read_u32_int(sec_end) {
                Ok(v) => v
                Err(e) => return Err(e)
              }
              if init_p > policy.limits.max_memory_pages {
                return Err(
                  reject(
                    @ct.ProtocolErrorCode::MemoryLimitExceeded,
                    None,
                    flag_off,
                    "initial memory pages exceed admission ceiling",
                  ),
                )
              }
              memory = Some({
                initial_pages: init_p,
                declared_max_pages: None,
                effective_max_pages: policy.limits.max_memory_pages,
              })
            }
            b'\x01' => {
              let init_p = match r.read_u32_int(sec_end) {
                Ok(v) => v
                Err(e) => return Err(e)
              }
              let max_p = match r.read_u32_int(sec_end) {
                Ok(v) => v
                Err(e) => return Err(e)
              }
              if max_p < init_p {
                return Err(
                  reject(
                    @ct.ProtocolErrorCode::InvalidEncoding,
                    None,
                    flag_off,
                    "memory maximum pages smaller than initial pages",
                  ),
                )
              }
              if init_p > policy.limits.max_memory_pages {
                return Err(
                  reject(
                    @ct.ProtocolErrorCode::MemoryLimitExceeded,
                    None,
                    flag_off,
                    "initial memory pages exceed admission ceiling",
                  ),
                )
              }
              let eff = if max_p < policy.limits.max_memory_pages {
                max_p
              } else {
                policy.limits.max_memory_pages
              }
              memory = Some({
                initial_pages: init_p,
                declared_max_pages: Some(max_p),
                effective_max_pages: eff,
              })
            }
            b'\x02' | b'\x03' =>
              return Err(
                reject(
                  @ct.ProtocolErrorCode::ForbiddenCapability,
                  Some(CapabilityKind::Threading),
                  flag_off,
                  "shared linear memory (threads proposal) is forbidden",
                ),
              )
            b'\x04' | b'\x05' | b'\x06' | b'\x07' =>
              return Err(
                reject(
                  @ct.ProtocolErrorCode::ForbiddenCapability,
                  Some(CapabilityKind::UnknownFeature),
                  flag_off,
                  "memory64 proposal is forbidden in consensus Wasm",
                ),
              )
            _ =>
              return Err(
                reject(
                  @ct.ProtocolErrorCode::InvalidEncoding,
                  None,
                  flag_off,
                  "invalid memory limits flags byte",
                ),
              )
          }
        }
      }
      6 => {
        // Global section
        let count = match r.read_u32_int(sec_end) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if count < 0 || count > 256 {
          return Err(
            reject(
              @ct.ProtocolErrorCode::SizeLimitExceeded,
              None,
              sec_off,
              "global count exceeds admission limit",
            ),
          )
        }
        if count > sec_end - r.pos {
          return Err(
            reject(
              @ct.ProtocolErrorCode::InvalidEncoding,
              None,
              sec_off,
              "global section count exceeds remaining section bytes",
            ),
          )
        }
        for _i = 0; _i < count; _i = _i + 1 {
          let vo = r.pos
          let vb = match r.read_byte(sec_end) {
            Ok(b) => b
            Err(e) => return Err(e)
          }
          let vt = match decode_valtype(vb, vo) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          let mf = match r.read_byte(sec_end) {
            Ok(b) => b
            Err(e) => return Err(e)
          }
          let is_mut = match mf {
            b'\x00' => false
            b'\x01' => true
            _ =>
              return Err(
                reject(
                  @ct.ProtocolErrorCode::InvalidEncoding,
                  None,
                  r.pos - 1,
                  "invalid global mutability byte",
                ),
              )
          }
          let init_op_off = r.pos
          let init_op = match r.read_byte(sec_end) {
            Ok(b) => b
            Err(e) => return Err(e)
          }
          let init_val = match (vt, init_op) {
            (ValType::I32, b'\x41') =>
              match r.read_i32_leb(sec_end) {
                Ok(n) => Val::I32(n)
                Err(e) => return Err(e)
              }
            (ValType::I64, b'\x42') =>
              match r.read_i64_leb(sec_end) {
                Ok(n) => Val::I64(n)
                Err(e) => return Err(e)
              }
            (_, b'\x43') | (_, b'\x44') =>
              return Err(
                reject(
                  @ct.ProtocolErrorCode::ForbiddenCapability,
                  Some(CapabilityKind::FloatingPoint),
                  init_op_off,
                  "floating-point global initializer forbidden",
                ),
              )
            _ =>
              return Err(
                reject(
                  @ct.ProtocolErrorCode::InvalidEncoding,
                  None,
                  init_op_off,
                  "unsupported or mismatched global constant initializer",
                ),
              )
          }
          let end_b = match r.read_byte(sec_end) {
            Ok(b) => b
            Err(e) => return Err(e)
          }
          if end_b != b'\x0B' {
            return Err(
              reject(
                @ct.ProtocolErrorCode::InvalidEncoding,
                None,
                r.pos - 1,
                "missing end opcode in global initializer",
              ),
            )
          }
          globals.push({ val_type: vt, mutable: is_mut, init: init_val })
        }
      }
      7 => {
        // Export section
        let count = match r.read_u32_int(sec_end) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if count < 0 || count > sec_end - r.pos {
          return Err(
            reject(
              @ct.ProtocolErrorCode::InvalidEncoding,
              None,
              sec_off,
              "export section count exceeds remaining section bytes",
            ),
          )
        }
        for _i = 0; _i < count; _i = _i + 1 {
          let eo = r.pos
          let name = match r.read_name(sec_end) {
            Ok(s) => s
            Err(e) => return Err(e)
          }
          for prev in exports {
            if prev.name == name {
              return Err(
                reject(
                  @ct.ProtocolErrorCode::InvalidEncoding,
                  None,
                  eo,
                  "duplicate Wasm export name: " + name,
                ),
              )
            }
          }
          let kind_b = match r.read_byte(sec_end) {
            Ok(b) => b
            Err(e) => return Err(e)
          }
          let idx = match r.read_u32_int(sec_end) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          let kind = match kind_b {
            b'\x00' => {
              if idx < 0 || idx >= all_func_types.length() {
                return Err(
                  reject(
                    @ct.ProtocolErrorCode::InvalidEncoding,
                    None,
                    eo,
                    "exported function index out of bounds",
                  ),
                )
              }
              ExportKind::Func
            }
            b'\x01' =>
              return Err(
                reject(
                  @ct.ProtocolErrorCode::ForbiddenCapability,
                  Some(CapabilityKind::DynamicLoad),
                  eo,
                  "exporting Wasm table is forbidden in consensus profile",
                ),
              )
            b'\x02' => {
              match memory {
                None =>
                  return Err(
                    reject(
                      @ct.ProtocolErrorCode::InvalidEncoding,
                      None,
                      eo,
                      "exported memory without memory section",
                    ),
                  )
                Some(_) =>
                  if idx != 0 {
                    return Err(
                      reject(
                        @ct.ProtocolErrorCode::InvalidEncoding,
                        None,
                        eo,
                        "exported memory index out of bounds",
                      ),
                    )
                  }
              }
              ExportKind::Memory
            }
            b'\x03' => {
              if idx < 0 || idx >= globals.length() {
                return Err(
                  reject(
                    @ct.ProtocolErrorCode::InvalidEncoding,
                    None,
                    eo,
                    "exported global index out of bounds",
                  ),
                )
              }
              ExportKind::Global
            }
            _ =>
              return Err(
                reject(
                  @ct.ProtocolErrorCode::InvalidEncoding,
                  None,
                  eo,
                  "invalid Wasm export kind",
                ),
              )
          }
          exports.push({ name, kind, index: idx })
        }
      }
      8 => {
        // Start section
        if !policy.allow_start_section {
          return Err(
            reject(
              @ct.ProtocolErrorCode::ForbiddenCapability,
              Some(CapabilityKind::UnknownFeature),
              sec_off,
              "Wasm start section is forbidden in consensus profile",
            ),
          )
        }
        let sidx = match r.read_u32_int(sec_end) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if sidx < 0 || sidx >= all_func_types.length() {
          return Err(
            reject(
              @ct.ProtocolErrorCode::InvalidEncoding,
              None,
              sec_off,
              "start function index out of bounds",
            ),
          )
        }
        let sty = types[all_func_types[sidx]]
        if !sty.params.is_empty() || !sty.results.is_empty() {
          return Err(
            reject(
              @ct.ProtocolErrorCode::InvalidEncoding,
              None,
              sec_off,
              "start function must have signature () -> ()",
            ),
          )
        }
      }
      9 =>
        return Err(
          reject(
            @ct.ProtocolErrorCode::ForbiddenCapability,
            Some(CapabilityKind::DynamicLoad),
            sec_off,
            "Wasm element section is forbidden in consensus profile",
          ),
        )
      10 => {
        // Code section
        saw_code_section = true
        let count = match r.read_u32_int(sec_end) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if count != defined_func_types.length() {
          return Err(
            reject(
              @ct.ProtocolErrorCode::InvalidEncoding,
              None,
              sec_off,
              "code section body count does not match function section",
            ),
          )
        }
        let has_mem = match memory {
          Some(_) => true
          None => false
        }
        for i = 0; i < count; i = i + 1 {
          let body_len = match r.read_u32_int(sec_end) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          if body_len < 0 || body_len > sec_end - r.pos {
            return Err(
              reject(
                @ct.ProtocolErrorCode::InvalidEncoding,
                None,
                r.pos,
                "function body length exceeds code section",
              ),
            )
          }
          let body_end = r.pos + body_len
          match
            decode_and_validate_func_body(
              r,
              body_end,
              defined_func_types[i],
              types,
              all_func_types,
              globals,
              has_mem,
              policy.limits,
            ) {
            Ok(fb) => functions.push(fb)
            Err(e) => return Err(e)
          }
        }
      }
      11 => {
        // Data section
        let count = match r.read_u32_int(sec_end) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if count < 0 || count > sec_end - r.pos {
          return Err(
            reject(
              @ct.ProtocolErrorCode::InvalidEncoding,
              None,
              sec_off,
              "data section count exceeds remaining section bytes",
            ),
          )
        }
        let mem_init_bytes : UInt64 = match memory {
          None => 0UL
          Some(m) => m.initial_pages.to_uint64() * WASM_PAGE_SIZE.to_uint64()
        }
        for _i = 0; _i < count; _i = _i + 1 {
          let seg_off = r.pos
          let flags = match r.read_u32_int(sec_end) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          if flags != 0 {
            return Err(
              reject(
                @ct.ProtocolErrorCode::ForbiddenCapability,
                Some(CapabilityKind::UnknownFeature),
                seg_off,
                "passive or multi-memory data segments are forbidden",
              ),
            )
          }
          match memory {
            None =>
              return Err(
                reject(
                  @ct.ProtocolErrorCode::InvalidEncoding,
                  None,
                  seg_off,
                  "active data segment without declared linear memory",
                ),
              )
            Some(_) => ()
          }
          let init_op = match r.read_byte(sec_end) {
            Ok(b) => b
            Err(e) => return Err(e)
          }
          if init_op != b'\x41' {
            return Err(
              reject(
                @ct.ProtocolErrorCode::InvalidEncoding,
                None,
                r.pos - 1,
                "data segment offset must be i32.const",
              ),
            )
          }
          let offset_val = match r.read_i32_leb(sec_end) {
            Ok(n) => n
            Err(e) => return Err(e)
          }
          let end_b = match r.read_byte(sec_end) {
            Ok(b) => b
            Err(e) => return Err(e)
          }
          if end_b != b'\x0B' {
            return Err(
              reject(
                @ct.ProtocolErrorCode::InvalidEncoding,
                None,
                r.pos - 1,
                "missing end opcode in data segment offset expression",
              ),
            )
          }
          let data_len = match r.read_u32_int(sec_end) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          let seg_bytes = match r.read_bytes_slice(data_len, sec_end) {
            Ok(bs) => bs
            Err(e) => return Err(e)
          }
          let off_u64 = offset_val.reinterpret_as_uint().to_uint64()
          let end_u64 = off_u64 + data_len.to_uint64()
          if end_u64 > mem_init_bytes {
            return Err(
              reject(
                @ct.ProtocolErrorCode::MemoryLimitExceeded,
                None,
                seg_off,
                "data segment exceeds initial linear memory bounds",
              ),
            )
          }
          data_segments.push({ offset: offset_val, bytes: seg_bytes })
        }
      }
      _ =>
        return Err(
          reject(
            @ct.ProtocolErrorCode::ForbiddenCapability,
            Some(CapabilityKind::UnknownFeature),
            sec_off,
            "unknown Wasm section ID",
          ),
        )
    }

    if r.pos != sec_end {
      return Err(
        reject(
          @ct.ProtocolErrorCode::TrailingBytes,
          None,
          r.pos,
          "trailing bytes inside Wasm section",
        ),
      )
    }
  }

  if !defined_func_types.is_empty() && !saw_code_section {
    return Err(
      reject(
        @ct.ProtocolErrorCode::InvalidEncoding,
        None,
        r.pos,
        "function section declared without matching code section",
      ),
    )
  }

  Ok({
    module_digest: sha256_digest(wasm_bytes),
    types,
    imports,
    functions,
    memory,
    globals,
    exports,
    data_segments,
    admitted_max_memory_pages: policy.limits.max_memory_pages,
    admitted_max_call_depth: policy.limits.max_call_depth,
    admitted_max_output_bytes: policy.limits.max_output_bytes,
  })
}
