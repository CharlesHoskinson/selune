///|
/// Canonical WebAssembly 1.0 binary encoder & module builder for Selune v0.3.0.
/// Produces standards-compliant minimal-LEB128 Wasm binaries for consensus contracts,
/// differential tests, and adversarial verification fixtures.

///|
pub fn encode_u32_leb(v : UInt, out : Array[Byte]) -> Unit {
  let mut x = v
  while true {
    let mut b = (x & 0x7FU).to_byte()
    x = x >> 7
    if x != 0U {
      b = (b.to_int() | 0x80).to_byte()
    }
    out.push(b)
    if x == 0U {
      break
    }
  }
}

///|
pub fn encode_i32_leb(v : Int, out : Array[Byte]) -> Unit {
  let mut x = v
  while true {
    let byte = x & 0x7F
    x = x >> 7
    let sign_bit = (byte & 0x40) != 0
    if (x == 0 && !sign_bit) || (x == -1 && sign_bit) {
      out.push(byte.to_byte())
      break
    } else {
      out.push((byte | 0x80).to_byte())
    }
  }
}

///|
pub fn encode_i64_leb(v : Int64, out : Array[Byte]) -> Unit {
  let mut x = v
  while true {
    let byte = (x & 0x7FL).to_int()
    x = x >> 7
    let sign_bit = (byte & 0x40) != 0
    if (x == 0L && !sign_bit) || (x == -1L && sign_bit) {
      out.push(byte.to_byte())
      break
    } else {
      out.push((byte | 0x80).to_byte())
    }
  }
}

///|
fn encode_name(s : String, out : Array[Byte]) -> Unit {
  let bs = string_to_utf8_bytes(s)
  encode_u32_leb(bs.length().reinterpret_as_uint(), out)
  for i = 0; i < bs.length(); i = i + 1 {
    out.push(bs[i])
  }
}

///|
fn encode_valtype(vt : ValType, out : Array[Byte]) -> Unit {
  match vt {
    I32 => out.push(b'\x7F')
    I64 => out.push(b'\x7E')
  }
}

///|
fn encode_blocktype(bt : BlockType, out : Array[Byte]) -> Unit {
  match bt {
    Empty => out.push(b'\x40')
    Val(vt) => encode_valtype(vt, out)
  }
}

///|
fn encode_memarg(ma : MemArg, out : Array[Byte]) -> Unit {
  encode_u32_leb(ma.align.reinterpret_as_uint(), out)
  encode_u32_leb(ma.offset.reinterpret_as_uint(), out)
}

///|
pub fn encode_instr(instr : Instr, out : Array[Byte]) -> Unit {
  match instr {
    Unreachable => out.push(b'\x00')
    Nop => out.push(b'\x01')
    Block(bt) => {
      out.push(b'\x02')
      encode_blocktype(bt, out)
    }
    Loop(bt) => {
      out.push(b'\x03')
      encode_blocktype(bt, out)
    }
    If(bt) => {
      out.push(b'\x04')
      encode_blocktype(bt, out)
    }
    Else => out.push(b'\x05')
    End => out.push(b'\x0B')
    Br(l) => {
      out.push(b'\x0C')
      encode_u32_leb(l.reinterpret_as_uint(), out)
    }
    BrIf(l) => {
      out.push(b'\x0D')
      encode_u32_leb(l.reinterpret_as_uint(), out)
    }
    BrTable(ls, def_l) => {
      out.push(b'\x0E')
      encode_u32_leb(ls.length().reinterpret_as_uint(), out)
      for l in ls {
        encode_u32_leb(l.reinterpret_as_uint(), out)
      }
      encode_u32_leb(def_l.reinterpret_as_uint(), out)
    }
    Return => out.push(b'\x0F')
    Call(f) => {
      out.push(b'\x10')
      encode_u32_leb(f.reinterpret_as_uint(), out)
    }
    Drop => out.push(b'\x1A')
    Select => out.push(b'\x1B')
    LocalGet(i) => {
      out.push(b'\x20')
      encode_u32_leb(i.reinterpret_as_uint(), out)
    }
    LocalSet(i) => {
      out.push(b'\x21')
      encode_u32_leb(i.reinterpret_as_uint(), out)
    }
    LocalTee(i) => {
      out.push(b'\x22')
      encode_u32_leb(i.reinterpret_as_uint(), out)
    }
    GlobalGet(i) => {
      out.push(b'\x23')
      encode_u32_leb(i.reinterpret_as_uint(), out)
    }
    GlobalSet(i) => {
      out.push(b'\x24')
      encode_u32_leb(i.reinterpret_as_uint(), out)
    }
    I32Load(ma) => {
      out.push(b'\x28')
      encode_memarg(ma, out)
    }
    I64Load(ma) => {
      out.push(b'\x29')
      encode_memarg(ma, out)
    }
    I32Load8S(ma) => {
      out.push(b'\x2C')
      encode_memarg(ma, out)
    }
    I32Load8U(ma) => {
      out.push(b'\x2D')
      encode_memarg(ma, out)
    }
    I32Load16S(ma) => {
      out.push(b'\x2E')
      encode_memarg(ma, out)
    }
    I32Load16U(ma) => {
      out.push(b'\x2F')
      encode_memarg(ma, out)
    }
    I64Load8S(ma) => {
      out.push(b'\x30')
      encode_memarg(ma, out)
    }
    I64Load8U(ma) => {
      out.push(b'\x31')
      encode_memarg(ma, out)
    }
    I64Load16S(ma) => {
      out.push(b'\x32')
      encode_memarg(ma, out)
    }
    I64Load16U(ma) => {
      out.push(b'\x33')
      encode_memarg(ma, out)
    }
    I64Load32S(ma) => {
      out.push(b'\x34')
      encode_memarg(ma, out)
    }
    I64Load32U(ma) => {
      out.push(b'\x35')
      encode_memarg(ma, out)
    }
    I32Store(ma) => {
      out.push(b'\x36')
      encode_memarg(ma, out)
    }
    I64Store(ma) => {
      out.push(b'\x37')
      encode_memarg(ma, out)
    }
    I32Store8(ma) => {
      out.push(b'\x3A')
      encode_memarg(ma, out)
    }
    I32Store16(ma) => {
      out.push(b'\x3B')
      encode_memarg(ma, out)
    }
    I64Store8(ma) => {
      out.push(b'\x3C')
      encode_memarg(ma, out)
    }
    I64Store16(ma) => {
      out.push(b'\x3D')
      encode_memarg(ma, out)
    }
    I64Store32(ma) => {
      out.push(b'\x3E')
      encode_memarg(ma, out)
    }
    MemorySize => {
      out.push(b'\x3F')
      out.push(b'\x00')
    }
    MemoryGrow => {
      out.push(b'\x40')
      out.push(b'\x00')
    }
    I32Const(v) => {
      out.push(b'\x41')
      encode_i32_leb(v, out)
    }
    I64Const(v) => {
      out.push(b'\x42')
      encode_i64_leb(v, out)
    }
    I32Eqz => out.push(b'\x45')
    I32Eq => out.push(b'\x46')
    I32Ne => out.push(b'\x47')
    I32LtS => out.push(b'\x48')
    I32LtU => out.push(b'\x49')
    I32GtS => out.push(b'\x4A')
    I32GtU => out.push(b'\x4B')
    I32LeS => out.push(b'\x4C')
    I32LeU => out.push(b'\x4D')
    I32GeS => out.push(b'\x4E')
    I32GeU => out.push(b'\x4F')
    I64Eqz => out.push(b'\x50')
    I64Eq => out.push(b'\x51')
    I64Ne => out.push(b'\x52')
    I64LtS => out.push(b'\x53')
    I64LtU => out.push(b'\x54')
    I64GtS => out.push(b'\x55')
    I64GtU => out.push(b'\x56')
    I64LeS => out.push(b'\x57')
    I64LeU => out.push(b'\x58')
    I64GeS => out.push(b'\x59')
    I64GeU => out.push(b'\x5A')
    I32Clz => out.push(b'\x67')
    I32Ctz => out.push(b'\x68')
    I32Popcnt => out.push(b'\x69')
    I32Add => out.push(b'\x6A')
    I32Sub => out.push(b'\x6B')
    I32Mul => out.push(b'\x6C')
    I32DivS => out.push(b'\x6D')
    I32DivU => out.push(b'\x6E')
    I32RemS => out.push(b'\x6F')
    I32RemU => out.push(b'\x70')
    I32And => out.push(b'\x71')
    I32Or => out.push(b'\x72')
    I32Xor => out.push(b'\x73')
    I32Shl => out.push(b'\x74')
    I32ShrS => out.push(b'\x75')
    I32ShrU => out.push(b'\x76')
    I32Rotl => out.push(b'\x77')
    I32Rotr => out.push(b'\x78')
    I64Clz => out.push(b'\x79')
    I64Ctz => out.push(b'\x7A')
    I64Popcnt => out.push(b'\x7B')
    I64Add => out.push(b'\x7C')
    I64Sub => out.push(b'\x7D')
    I64Mul => out.push(b'\x7E')
    I64DivS => out.push(b'\x7F')
    I64DivU => out.push(b'\x80')
    I64RemS => out.push(b'\x81')
    I64RemU => out.push(b'\x82')
    I64And => out.push(b'\x83')
    I64Or => out.push(b'\x84')
    I64Xor => out.push(b'\x85')
    I64Shl => out.push(b'\x86')
    I64ShrS => out.push(b'\x87')
    I64ShrU => out.push(b'\x88')
    I64Rotl => out.push(b'\x89')
    I64Rotr => out.push(b'\x8A')
    I32WrapI64 => out.push(b'\xA7')
    I64ExtendI32S => out.push(b'\xAC')
    I64ExtendI32U => out.push(b'\xAD')
  }
}

///|
fn write_section(sec_id : Byte, payload : Array[Byte], out : Array[Byte]) -> Unit {
  out.push(sec_id)
  encode_u32_leb(payload.length().reinterpret_as_uint(), out)
  for b in payload {
    out.push(b)
  }
}

///|
pub struct RawImportSpec {
  module_name : String
  field_name : String
  type_idx : Int
}

///|
pub struct RawFuncSpec {
  type_idx : Int
  locals : Array[ValType]
  body : Array[Instr]
  raw_body_override : Bytes?
}

///|
/// Ergonomic builder for standards-compliant Wasm 1.0 binaries.
pub struct WasmModuleBuilder {
  types : Array[FuncType]
  imports : Array[RawImportSpec]
  funcs : Array[RawFuncSpec]
  mut memory : (Int, Int?)?
  globals : Array[GlobalDef]
  exports : Array[WasmExport]
  data_segments : Array[DataSegment]
}

///|
pub fn WasmModuleBuilder::new() -> WasmModuleBuilder {
  {
    types: [],
    imports: [],
    funcs: [],
    memory: None,
    globals: [],
    exports: [],
    data_segments: [],
  }
}

///|
pub fn WasmModuleBuilder::add_type(
  self : WasmModuleBuilder,
  params : Array[ValType],
  results : Array[ValType],
) -> Int {
  let idx = self.types.length()
  self.types.push({ params, results })
  idx
}

///|
pub fn WasmModuleBuilder::add_host_import(
  self : WasmModuleBuilder,
  host_fn : HostAbiFn,
) -> Int {
  let sig = host_fn.signature()
  let tidx = self.add_type(sig.params, sig.results)
  let fidx = self.imports.length()
  self.imports.push({
    module_name: HOST_ABI_MODULE_V1,
    field_name: host_fn.name(),
    type_idx: tidx,
  })
  fidx
}

///|
pub fn WasmModuleBuilder::add_raw_import(
  self : WasmModuleBuilder,
  module_name : String,
  field_name : String,
  type_idx : Int,
) -> Int {
  let fidx = self.imports.length()
  self.imports.push({ module_name, field_name, type_idx })
  fidx
}

///|
pub fn WasmModuleBuilder::set_memory(
  self : WasmModuleBuilder,
  initial_pages : Int,
  max_pages : Int?,
) -> Unit {
  self.memory = Some((initial_pages, max_pages))
}

///|
pub fn WasmModuleBuilder::add_global(
  self : WasmModuleBuilder,
  val_type : ValType,
  mutable : Bool,
  init : Val,
) -> Int {
  let idx = self.globals.length()
  self.globals.push({ val_type, mutable, init })
  idx
}

///|
pub fn WasmModuleBuilder::add_func(
  self : WasmModuleBuilder,
  type_idx : Int,
  locals : Array[ValType],
  body : Array[Instr],
) -> Int {
  let fidx = self.imports.length() + self.funcs.length()
  self.funcs.push({ type_idx, locals, body, raw_body_override: None })
  fidx
}

///|
pub fn WasmModuleBuilder::add_raw_func(
  self : WasmModuleBuilder,
  type_idx : Int,
  raw_body : Bytes,
) -> Int {
  let fidx = self.imports.length() + self.funcs.length()
  self.funcs.push({
    type_idx,
    locals: [],
    body: [],
    raw_body_override: Some(raw_body),
  })
  fidx
}

///|
pub fn WasmModuleBuilder::add_export_func(
  self : WasmModuleBuilder,
  name : String,
  func_idx : Int,
) -> Unit {
  self.exports.push({ name, kind: ExportKind::Func, index: func_idx })
}

///|
pub fn WasmModuleBuilder::add_data(
  self : WasmModuleBuilder,
  offset : Int,
  bytes : Bytes,
) -> Unit {
  self.data_segments.push({ offset, bytes })
}

///|
pub fn WasmModuleBuilder::build(self : WasmModuleBuilder) -> Bytes {
  let out : Array[Byte] = [
    b'\x00', b'\x61', b'\x73', b'\x6D', b'\x01', b'\x00', b'\x00', b'\x00',
  ]

  // Section 1: Type
  if !self.types.is_empty() {
    let sec : Array[Byte] = []
    encode_u32_leb(self.types.length().reinterpret_as_uint(), sec)
    for t in self.types {
      sec.push(b'\x60')
      encode_u32_leb(t.params.length().reinterpret_as_uint(), sec)
      for p in t.params {
        encode_valtype(p, sec)
      }
      encode_u32_leb(t.results.length().reinterpret_as_uint(), sec)
      for r in t.results {
        encode_valtype(r, sec)
      }
    }
    write_section(b'\x01', sec, out)
  }

  // Section 2: Import
  if !self.imports.is_empty() {
    let sec : Array[Byte] = []
    encode_u32_leb(self.imports.length().reinterpret_as_uint(), sec)
    for imp in self.imports {
      encode_name(imp.module_name, sec)
      encode_name(imp.field_name, sec)
      sec.push(b'\x00')
      encode_u32_leb(imp.type_idx.reinterpret_as_uint(), sec)
    }
    write_section(b'\x02', sec, out)
  }

  // Section 3: Function
  if !self.funcs.is_empty() {
    let sec : Array[Byte] = []
    encode_u32_leb(self.funcs.length().reinterpret_as_uint(), sec)
    for f in self.funcs {
      encode_u32_leb(f.type_idx.reinterpret_as_uint(), sec)
    }
    write_section(b'\x03', sec, out)
  }

  // Section 5: Memory
  match self.memory {
    None => ()
    Some((init_p, max_opt)) => {
      let sec : Array[Byte] = []
      encode_u32_leb(1U, sec)
      match max_opt {
        None => {
          sec.push(b'\x00')
          encode_u32_leb(init_p.reinterpret_as_uint(), sec)
        }
        Some(max_p) => {
          sec.push(b'\x01')
          encode_u32_leb(init_p.reinterpret_as_uint(), sec)
          encode_u32_leb(max_p.reinterpret_as_uint(), sec)
        }
      }
      write_section(b'\x05', sec, out)
    }
  }

  // Section 6: Global
  if !self.globals.is_empty() {
    let sec : Array[Byte] = []
    encode_u32_leb(self.globals.length().reinterpret_as_uint(), sec)
    for g in self.globals {
      encode_valtype(g.val_type, sec)
      sec.push(if g.mutable { b'\x01' } else { b'\x00' })
      match g.init {
        I32(n) => {
          sec.push(b'\x41')
          encode_i32_leb(n, sec)
        }
        I64(n) => {
          sec.push(b'\x42')
          encode_i64_leb(n, sec)
        }
      }
      sec.push(b'\x0B')
    }
    write_section(b'\x06', sec, out)
  }

  // Section 7: Export
  if !self.exports.is_empty() {
    let sec : Array[Byte] = []
    encode_u32_leb(self.exports.length().reinterpret_as_uint(), sec)
    for e in self.exports {
      encode_name(e.name, sec)
      match e.kind {
        Func => sec.push(b'\x00')
        Memory => sec.push(b'\x02')
        Global => sec.push(b'\x03')
      }
      encode_u32_leb(e.index.reinterpret_as_uint(), sec)
    }
    write_section(b'\x07', sec, out)
  }

  // Section 10: Code
  if !self.funcs.is_empty() {
    let sec : Array[Byte] = []
    encode_u32_leb(self.funcs.length().reinterpret_as_uint(), sec)
    for f in self.funcs {
      let body_buf : Array[Byte] = []
      match f.raw_body_override {
        Some(raw) =>
          for i = 0; i < raw.length(); i = i + 1 {
            body_buf.push(raw[i])
          }
        None => {
          encode_u32_leb(f.locals.length().reinterpret_as_uint(), body_buf)
          for lv in f.locals {
            encode_u32_leb(1U, body_buf)
            encode_valtype(lv, body_buf)
          }
          for ins in f.body {
            encode_instr(ins, body_buf)
          }
          body_buf.push(b'\x0B')
        }
      }
      encode_u32_leb(body_buf.length().reinterpret_as_uint(), sec)
      for b in body_buf {
        sec.push(b)
      }
    }
    write_section(b'\x0A', sec, out)
  }

  // Section 11: Data
  if !self.data_segments.is_empty() {
    let sec : Array[Byte] = []
    encode_u32_leb(self.data_segments.length().reinterpret_as_uint(), sec)
    for d in self.data_segments {
      encode_u32_leb(0U, sec)
      sec.push(b'\x41')
      encode_i32_leb(d.offset, sec)
      sec.push(b'\x0B')
      encode_u32_leb(d.bytes.length().reinterpret_as_uint(), sec)
      for i = 0; i < d.bytes.length(); i = i + 1 {
        sec.push(d.bytes[i])
      }
    }
    write_section(b'\x0B', sec, out)
  }

  Bytes::from_array(out)
}
