///|
/// Zero-copy staging arena for Jenevelle ABI v3 (`SWB3-018`, `SWB3-070`, Wave-0 OD-2).
/// Provides identical public `.mbti` across `native`, `js`, and `wasm-gc` targets:
///   - `wasm-gc`: linear staging slab reserved strictly above MoonBit static data
///     via inline WAT `(memory.size)` / `(memory.grow)` + `f32.store` / `i32.store` / `i32.store8`
///   - `js`: preallocated single `ArrayBuffer` with cached `{ u8, f32, u32 }` views
///   - `native`: fixed-capacity `FixedArray[Byte]` for deterministic mock transcripts.

///|
pub const ARENA_MAX_BYTES : Int = 16777216

///|
pub const ARENA_DEFAULT_BYTES : Int = 4194304

///|
pub const ARENA_UNIFORM_OFFSET : Int = 0

///|
pub const ARENA_UNIFORM_BYTES : Int = 4096

///|
pub const ARENA_INSTANCE_OFFSET : Int = 4096

///|
pub const ARENA_INSTANCE_BYTES : Int = 520192

///|
pub const ARENA_BULK_OFFSET : Int = 524288

///|
#derive(Eq, Debug)
pub(all) enum ArenaError {
  InvalidCapacity(Int)
  OutOfBounds(offset~ : Int, len~ : Int, capacity~ : Int)
  UnalignedAccess(offset~ : Int, align~ : Int)
  GrowthForbiddenDuringFrame
  Disposed
  AllocationFailed(Int)
}

///|
pub struct StagingArena {
  priv base_off : Int
  priv cap : Int
  priv gen : Int
  priv mut in_frame : Bool
  priv mut frame_allocs : Int
  priv mut disposed : Bool
}

///|
let arena_gen_counter : Ref[Int] = { val: 0 }

///|
pub fn StagingArena::init(
  capacity_bytes? : Int = ARENA_DEFAULT_BYTES,
) -> Result[StagingArena, ArenaError] {
  if capacity_bytes <= 0 || capacity_bytes > ARENA_MAX_BYTES {
    return Err(InvalidCapacity(capacity_bytes))
  }
  let base = raw_arena_reserve(capacity_bytes)
  if base < 0 {
    return Err(AllocationFailed(capacity_bytes))
  }
  arena_gen_counter.val = arena_gen_counter.val + 1
  Ok({
    base_off: base,
    cap: capacity_bytes,
    gen: arena_gen_counter.val,
    in_frame: false,
    frame_allocs: 0,
    disposed: false,
  })
}

///|
pub fn StagingArena::base_offset(self : StagingArena) -> Int {
  self.base_off
}

///|
pub fn StagingArena::capacity(self : StagingArena) -> Int {
  self.cap
}

///|
pub fn StagingArena::generation(self : StagingArena) -> Int {
  self.gen
}

///|
pub fn StagingArena::is_disposed(self : StagingArena) -> Bool {
  self.disposed
}

///|
pub fn StagingArena::in_frame(self : StagingArena) -> Bool {
  self.in_frame
}

///|
pub fn StagingArena::frame_allocs(self : StagingArena) -> Int {
  self.frame_allocs
}

///|
pub fn StagingArena::begin_frame(
  self : StagingArena,
) -> Result[Unit, ArenaError] {
  if self.disposed {
    return Err(Disposed)
  }
  self.in_frame = true
  self.frame_allocs = 0
  Ok(())
}

///|
pub fn StagingArena::end_frame(self : StagingArena) -> Int {
  self.in_frame = false
  self.frame_allocs
}

///|
pub fn StagingArena::validate_slice(
  self : StagingArena,
  rel_off : Int,
  byte_len : Int,
  align? : Int = 1,
) -> Result[Int, ArenaError] {
  if self.disposed {
    return Err(Disposed)
  }
  if align > 1 && (rel_off % align != 0 || byte_len % align != 0) {
    return Err(UnalignedAccess(offset=rel_off, align~))
  }
  if rel_off < 0 || byte_len < 0 || rel_off > self.cap || byte_len > self.cap - rel_off {
    return Err(OutOfBounds(offset=rel_off, len=byte_len, capacity=self.cap))
  }
  Ok(self.base_off + rel_off)
}

///|
pub fn StagingArena::write_u8(
  self : StagingArena,
  rel_off : Int,
  val : Byte,
) -> Result[Unit, ArenaError] {
  match self.validate_slice(rel_off, 1) {
    Err(e) => Err(e)
    Ok(abs_off) => {
      raw_arena_write_u8(abs_off, val.to_int() & 0xFF)
      Ok(())
    }
  }
}

///|
pub fn StagingArena::read_u8(
  self : StagingArena,
  rel_off : Int,
) -> Result[Byte, ArenaError] {
  match self.validate_slice(rel_off, 1) {
    Err(e) => Err(e)
    Ok(abs_off) => Ok((raw_arena_read_u8(abs_off) & 0xFF).to_byte())
  }
}

///|
pub fn StagingArena::write_u32(
  self : StagingArena,
  rel_off : Int,
  val : UInt,
) -> Result[Unit, ArenaError] {
  match self.validate_slice(rel_off, 4, align=4) {
    Err(e) => Err(e)
    Ok(abs_off) => {
      raw_arena_write_u32(abs_off, val.reinterpret_as_int())
      Ok(())
    }
  }
}

///|
pub fn StagingArena::read_u32(
  self : StagingArena,
  rel_off : Int,
) -> Result[UInt, ArenaError] {
  match self.validate_slice(rel_off, 4, align=4) {
    Err(e) => Err(e)
    Ok(abs_off) => Ok(raw_arena_read_u32(abs_off).reinterpret_as_uint())
  }
}

///|
pub fn StagingArena::write_f32(
  self : StagingArena,
  rel_off : Int,
  val : Float,
) -> Result[Unit, ArenaError] {
  match self.validate_slice(rel_off, 4, align=4) {
    Err(e) => Err(e)
    Ok(abs_off) => {
      raw_arena_write_f32(abs_off, val)
      Ok(())
    }
  }
}

///|
pub fn StagingArena::read_f32(
  self : StagingArena,
  rel_off : Int,
) -> Result[Float, ArenaError] {
  match self.validate_slice(rel_off, 4, align=4) {
    Err(e) => Err(e)
    Ok(abs_off) => Ok(raw_arena_read_f32(abs_off))
  }
}

///|
pub fn StagingArena::write_bytes(
  self : StagingArena,
  rel_off : Int,
  src : Bytes,
) -> Result[Int, ArenaError] {
  let n = src.length()
  match self.validate_slice(rel_off, n) {
    Err(e) => Err(e)
    Ok(abs_off) => {
      for i = 0; i < n; i = i + 1 {
        raw_arena_write_u8(abs_off + i, src[i].to_int() & 0xFF)
      }
      Ok(n)
    }
  }
}

///|
pub fn StagingArena::read_bytes(
  self : StagingArena,
  rel_off : Int,
  len : Int,
) -> Result[Bytes, ArenaError] {
  match self.validate_slice(rel_off, len) {
    Err(e) => Err(e)
    Ok(abs_off) => {
      let out = FixedArray::make(len, b'\x00')
      for i = 0; i < len; i = i + 1 {
        out[i] = (raw_arena_read_u8(abs_off + i) & 0xFF).to_byte()
      }
      Ok(Bytes::from_array(out))
    }
  }
}

///|
pub fn StagingArena::dispose(self : StagingArena) -> Unit {
  if !self.disposed {
    self.disposed = true
    self.in_frame = false
    raw_arena_dispose()
  }
}
