///|
/// Packed 8-byte terrain vertex codec for SelûneCraft v3 (`SC3-B-004`).
///
/// Two little-endian `UInt32` words (8 bytes total) per vertex:
/// - Word 0:
///   - bits  0..4  : `x` in subchunk (`0..16`)
///   - bits  5..9  : `y` in subchunk (`0..16`)
///   - bits 10..14 : `z` in subchunk (`0..16`)
///   - bits 15..17 : `normal` index (`0..5`: +X, -X, +Y, -Y, +Z, -Z)
///   - bits 18..19 : corner ambient occlusion (`0..3`)
///   - bits 20..24 : `u` greedy quad repeat (`0..16`)
///   - bits 25..29 : `v` greedy quad repeat (`0..16`)
///   - bit  30     : `emissive` (`0..1`)
///   - bit  31     : reserved `0`
/// - Word 1:
///   - bits  0..11 : atlas `tile` (`0..4095`)
///   - bits 12..15 : `block_light` (`0..15`)
///   - bits 16..19 : `sky_light` (`0..15`)
///   - bits 20..21 : `pass` (`0` opaque, `1` cutout, `2` water)
///   - bits 22..31 : reserved `0`

///|
pub const PACKED_VERTEX_LAYOUT_VERSION : Int32 = 1

///|
pub const PACKED_VERTEX_BYTES : Int32 = 8

///|
pub const PACKED_NORMAL_POS_X : Int32 = 0

///|
pub const PACKED_NORMAL_NEG_X : Int32 = 1

///|
pub const PACKED_NORMAL_POS_Y : Int32 = 2

///|
pub const PACKED_NORMAL_NEG_Y : Int32 = 3

///|
pub const PACKED_NORMAL_POS_Z : Int32 = 4

///|
pub const PACKED_NORMAL_NEG_Z : Int32 = 5

///|
pub const PASS_OPAQUE : Int32 = 0

///|
pub const PASS_CUTOUT : Int32 = 1

///|
pub const PASS_WATER : Int32 = 2

///|
#derive(Eq, Debug)
pub(all) struct VertexAttrs {
  x : Int32
  y : Int32
  z : Int32
  normal : Int32
  ao : Int32
  u : Int32
  v : Int32
  emissive : Int32
  tile : Int32
  block_light : Int32
  sky_light : Int32
  pass : Int32
}

///|
/// Discrete 2-bit corner ambient occlusion level (`0` darkest .. `3` unoccluded).
pub fn vertex_ao_level(side1 : Bool, side2 : Bool, corner : Bool) -> Int32 {
  if side1 && side2 {
    0
  } else {
    let mut occ = 0
    if side1 {
      occ = occ + 1
    }
    if side2 {
      occ = occ + 1
    }
    if corner {
      occ = occ + 1
    }
    3 - occ
  }
}

///|
/// Maps discrete AO level (`0..3`) to the SelûneCraft lighting curve.
pub fn ao_level_to_factor(level : Int32) -> Double {
  match level {
    0 => 0.45
    1 => 0.65
    2 => 0.82
    _ => 1.0
  }
}

///|
/// Directional face shade associated with packed normal index `0..5`.
pub fn packed_normal_shade(normal : Int32) -> Double {
  match normal {
    0 => 0.80
    1 => 0.80
    2 => 1.00
    3 => 0.55
    4 => 0.88
    5 => 0.88
    _ => 1.00
  }
}

///|
/// Packs a `VertexAttrs` into two 32-bit unsigned words (`8` bytes).
/// Returns `None` if ANY field is outside its valid bit-layout range.
pub fn pack_vertex(v : VertexAttrs) -> (UInt32, UInt32)? {
  if v.x < 0 || v.x > 16 || v.y < 0 || v.y > 16 || v.z < 0 || v.z > 16 {
    return None
  }
  if v.normal < 0 || v.normal > 5 {
    return None
  }
  if v.ao < 0 || v.ao > 3 {
    return None
  }
  if v.u < 0 || v.u > 16 || v.v < 0 || v.v > 16 {
    return None
  }
  if v.emissive < 0 || v.emissive > 1 {
    return None
  }
  if v.tile < 0 || v.tile > 4095 {
    return None
  }
  if v.block_light < 0 || v.block_light > 15 {
    return None
  }
  if v.sky_light < 0 || v.sky_light > 15 {
    return None
  }
  if v.pass < 0 || v.pass > 2 {
    return None
  }
  let w0 = v.x.reinterpret_as_uint() |
    (v.y.reinterpret_as_uint() << 5) |
    (v.z.reinterpret_as_uint() << 10) |
    (v.normal.reinterpret_as_uint() << 15) |
    (v.ao.reinterpret_as_uint() << 18) |
    (v.u.reinterpret_as_uint() << 20) |
    (v.v.reinterpret_as_uint() << 25) |
    (v.emissive.reinterpret_as_uint() << 30)
  let w1 = v.tile.reinterpret_as_uint() |
    (v.block_light.reinterpret_as_uint() << 12) |
    (v.sky_light.reinterpret_as_uint() << 16) |
    (v.pass.reinterpret_as_uint() << 20)
  Some((w0, w1))
}

///|
/// Unpacks two 32-bit unsigned words into `VertexAttrs`.
pub fn unpack_vertex(w0 : UInt32, w1 : UInt32) -> VertexAttrs {
  {
    x: (w0 & 0x1FU).reinterpret_as_int(),
    y: ((w0 >> 5) & 0x1FU).reinterpret_as_int(),
    z: ((w0 >> 10) & 0x1FU).reinterpret_as_int(),
    normal: ((w0 >> 15) & 0x7U).reinterpret_as_int(),
    ao: ((w0 >> 18) & 0x3U).reinterpret_as_int(),
    u: ((w0 >> 20) & 0x1FU).reinterpret_as_int(),
    v: ((w0 >> 25) & 0x1FU).reinterpret_as_int(),
    emissive: ((w0 >> 30) & 0x1U).reinterpret_as_int(),
    tile: (w1 & 0xFFFU).reinterpret_as_int(),
    block_light: ((w1 >> 12) & 0xFU).reinterpret_as_int(),
    sky_light: ((w1 >> 16) & 0xFU).reinterpret_as_int(),
    pass: ((w1 >> 20) & 0x3U).reinterpret_as_int(),
  }
}

///|
fn push_u32_le(out : Array[Byte], word : UInt32) -> Unit {
  out.push((word & 0xFFU).reinterpret_as_int().to_byte())
  out.push(((word >> 8) & 0xFFU).reinterpret_as_int().to_byte())
  out.push(((word >> 16) & 0xFFU).reinterpret_as_int().to_byte())
  out.push(((word >> 24) & 0xFFU).reinterpret_as_int().to_byte())
}

///|
fn read_u32_le(bytes : Bytes, offset : Int32) -> UInt32 {
  let b0 = bytes[offset].to_int().reinterpret_as_uint()
  let b1 = bytes[offset + 1].to_int().reinterpret_as_uint()
  let b2 = bytes[offset + 2].to_int().reinterpret_as_uint()
  let b3 = bytes[offset + 3].to_int().reinterpret_as_uint()
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
/// Encodes a single vertex into an exact 8-byte little-endian `Bytes` buffer.
/// Returns `None` if any attribute is out of range.
pub fn pack_vertex_bytes(v : VertexAttrs) -> Bytes? {
  match pack_vertex(v) {
    None => None
    Some((w0, w1)) => {
      let out : Array[Byte] = Array(capacity=8)
      push_u32_le(out, w0)
      push_u32_le(out, w1)
      Some(Bytes::from_array(out))
    }
  }
}

///|
/// Decodes an 8-byte little-endian vertex buffer into `VertexAttrs`.
/// Returns `None` if `bytes.length() != 8` or if reserved/domain bits are invalid.
pub fn unpack_vertex_bytes(bytes : Bytes) -> VertexAttrs? {
  if bytes.length() != PACKED_VERTEX_BYTES {
    return None
  }
  let w0 = read_u32_le(bytes, 0)
  let w1 = read_u32_le(bytes, 4)
  if ((w0 >> 31) & 1U) != 0U || (w1 >> 22) != 0U {
    return None
  }
  let attrs = unpack_vertex(w0, w1)
  match pack_vertex(attrs) {
    Some(_) => Some(attrs)
    None => None
  }
}

///|
/// Packs a slice of vertices into a tightly packed `8 * vertices.length()` byte buffer.
pub fn pack_vertices_bytes(vertices : Array[VertexAttrs]) -> Bytes? {
  let out : Array[Byte] = Array(capacity=vertices.length() * 8)
  for v in vertices {
    match pack_vertex(v) {
      None => return None
      Some((w0, w1)) => {
        push_u32_le(out, w0)
        push_u32_le(out, w1)
      }
    }
  }
  Some(Bytes::from_array(out))
}
