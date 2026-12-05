///|
/// Pure-MoonBit glTF 2.0 binary (`.glb`) parser, `SC3-D-015` validator,
/// `36 B/vert` interleaved VBO/IBO packer, and rigid-part node validator
/// (`SWB3-077`, zero JavaScript loader code).

///|
/// Interleaved vertex byte stride: `pos(3*f32) + norm(3*f32) + col(3*f32) = 36 bytes`.
pub const GLB_INTERLEAVED_STRIDE : Int = 36

///|
/// GLB magic constant `"glTF"` (`0x46546C67` little-endian).
pub const GLB_MAGIC : UInt = 0x46546C67U

///|
/// GLB JSON chunk type `"JSON"` (`0x4E4F534A` little-endian).
pub const GLB_CHUNK_JSON : UInt = 0x4E4F534AU

///|
/// GLB BIN chunk type `"BIN\0"` (`0x004E4942` little-endian).
pub const GLB_CHUNK_BIN : UInt = 0x004E4942U

///|
/// Typed errors returned by the pure-MoonBit glTF 2.0 binary loader (`SWB3-077`, `SC3-D-015`).
#derive(Eq, Debug)
pub(all) enum GlbError {
  BadMagic
  UnsupportedVersion(UInt)
  TruncatedChunk(Int)
  BadAlignment(Int)
  InvalidJson(String)
  UnsupportedExtension(String)
  ExternalBuffer
  OutOfBounds(String)
  BadAttributeFormat(String)
  NonFiniteFloat(String)
  ColorOutOfRange(String)
  IndexOutOfRange(Int, Int)
  RigMismatch(String)
}

///|
/// Validated, interleaved GPU-ready primitive extracted from a `.glb` mesh.
pub(all) struct GlbPrimitive {
  vertices : FixedArray[Byte]
  indices : FixedArray[Byte]
  vertex_count : Int
  index_count : Int
  triangle_count : Int
  bounds_min : (Float, Float, Float)
  bounds_max : (Float, Float, Float)
}

///|
/// Parsed glTF scene node with resolved parent index (`-1` for root) and mesh index (`-1` for pivot/group).
#derive(Eq, Debug)
pub(all) struct GlbNode {
  name : String
  parent : Int
  mesh : Int
  translation : (Float, Float, Float)
}

///|
/// Parsed and validated glTF 2.0 asset (`SWB3-077`).
/// `mesh_prim_ranges[m]` gives `(start_index, prim_count)` inside `meshes` for glTF mesh `m`,
/// supporting both single-primitive and multi-primitive meshes cleanly.
pub(all) struct GlbAsset {
  meshes : Array[GlbPrimitive]
  mesh_prim_ranges : Array[(Int, Int)]
  nodes : Array[GlbNode]
  total_triangles : Int
}

///|
/// Expected part descriptor from `.parts.json` / `@entities.PartsManifest` for rigid-part parity checking.
#derive(Eq, Debug)
pub(all) struct GlbRigPartSpec {
  name : String
  parent : String
  rest_offset : (Float, Float, Float)
  pivot_only : Bool
}

///|
fn read_u16_le(bytes : Bytes, off : Int) -> Int {
  let b0 = bytes[off].to_int() & 0xFF
  let b1 = bytes[off + 1].to_int() & 0xFF
  b0 | (b1 << 8)
}

///|
fn read_u32_le(bytes : Bytes, off : Int) -> UInt {
  let b0 = bytes[off].to_uint() & 0xFFU
  let b1 = bytes[off + 1].to_uint() & 0xFFU
  let b2 = bytes[off + 2].to_uint() & 0xFFU
  let b3 = bytes[off + 3].to_uint() & 0xFFU
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
fn read_f32_le(bytes : Bytes, off : Int) -> Float {
  Float::reinterpret_from_uint(read_u32_le(bytes, off))
}

///|
fn write_u32_le_arr(dst : FixedArray[Byte], off : Int, v : UInt) -> Unit {
  dst[off] = (v & 0xFFU).to_byte()
  dst[off + 1] = ((v >> 8) & 0xFFU).to_byte()
  dst[off + 2] = ((v >> 16) & 0xFFU).to_byte()
  dst[off + 3] = ((v >> 24) & 0xFFU).to_byte()
}

///|
fn write_u16_le_arr(dst : FixedArray[Byte], off : Int, v : Int) -> Unit {
  dst[off] = (v & 0xFF).to_byte()
  dst[off + 1] = ((v >> 8) & 0xFF).to_byte()
}

///|
fn float_is_finite(f : Float) -> Bool {
  let bits = f.reinterpret_as_uint()
  let exp = (bits >> 23) & 0xFFU
  exp != 0xFFU
}

///|
fn json_as_object(j : Json) -> Map[String, Json]? {
  match j {
    Object(m) => Some(m)
    _ => None
  }
}

///|
fn json_as_array(j : Json) -> Array[Json]? {
  match j {
    Array(a) => Some(a)
    _ => None
  }
}

///|
fn json_as_string(j : Json) -> String? {
  match j {
    String(s) => Some(s)
    _ => None
  }
}

///|
fn json_as_int(j : Json) -> Int? {
  match j {
    Number(n, ..) => {
      let i = n.to_int()
      if i.to_double() == n {
        Some(i)
      } else {
        None
      }
    }
    _ => None
  }
}

///|
fn json_as_float(j : Json) -> Float? {
  match j {
    Number(n, ..) => Some(Float::from_double(n))
    _ => None
  }
}

///|
fn component_byte_size(comp_type : Int) -> Int? {
  match comp_type {
    5120 | 5121 => Some(1)
    5122 | 5123 => Some(2)
    5125 | 5126 => Some(4)
    _ => None
  }
}

///|
fn type_component_count(ty : String) -> Int? {
  match ty {
    "SCALAR" => Some(1)
    "VEC2" => Some(2)
    "VEC3" => Some(3)
    "VEC4" => Some(4)
    "MAT2" => Some(4)
    "MAT3" => Some(9)
    "MAT4" => Some(16)
    _ => None
  }
}

///|
priv struct GlbBufferView {
  byte_offset : Int
  byte_length : Int
  byte_stride : Int
}

///|
priv struct GlbAccessor {
  buffer_view : Int
  byte_offset : Int
  component_type : Int
  count : Int
  ty : String
}

///|
/// Parses and strictly validates a glTF 2.0 binary (`.glb`) in pure MoonBit (`SWB3-077`, `SC3-D-015`).
/// Enforces:
/// - glTF v2 header & 4-byte-aligned JSON + BIN chunk framing
/// - zero `extensionsRequired`, single embedded buffer (no external `uri`)
/// - `TRIANGLES` mode (4), `POSITION`/`NORMAL`/`COLOR_0` = `VEC3:f32`, `indices` = `SCALAR:u16`
/// - every float finite, `COLOR_0` in `[0, 1]`, every index `< vertex_count`
/// - packs each mesh primitive into one `36 B/vert` interleaved VBO + contiguous `u16` IBO.
pub fn parse_glb(bytes : Bytes) -> Result[GlbAsset, GlbError] {
  let total_len = bytes.length()
  if total_len < 20 {
    return Err(GlbError::TruncatedChunk(total_len))
  }
  let magic = read_u32_le(bytes, 0)
  if magic != GLB_MAGIC {
    return Err(GlbError::BadMagic)
  }
  let version = read_u32_le(bytes, 4)
  if version != 2U {
    return Err(GlbError::UnsupportedVersion(version))
  }
  let declared_len = read_u32_le(bytes, 8)
  if declared_len.to_int64() != total_len.to_int64() {
    return Err(GlbError::TruncatedChunk(total_len))
  }

  let mut offset = 12
  let mut json_off = -1
  let mut json_len = 0
  let mut bin_off = -1
  let mut bin_len = 0
  let mut chunk_idx = 0

  while offset < total_len {
    if offset + 8 > total_len {
      return Err(GlbError::TruncatedChunk(offset))
    }
    let chunk_len_u = read_u32_le(bytes, offset)
    let chunk_type = read_u32_le(bytes, offset + 4)
    offset = offset + 8
    if (chunk_len_u & 3U) != 0U {
      return Err(GlbError::BadAlignment(chunk_len_u.reinterpret_as_int()))
    }
    let chunk_len = chunk_len_u.reinterpret_as_int()
    if chunk_len < 0 || offset.to_int64() + chunk_len.to_int64() > total_len.to_int64() {
      return Err(GlbError::TruncatedChunk(offset))
    }
    if chunk_idx == 0 {
      if chunk_type != GLB_CHUNK_JSON {
        return Err(GlbError::InvalidJson("chunk 0 is not JSON"))
      }
      json_off = offset
      json_len = chunk_len
    } else if chunk_type == GLB_CHUNK_BIN {
      if bin_off >= 0 {
        return Err(GlbError::InvalidJson("multiple BIN chunks"))
      }
      bin_off = offset
      bin_len = chunk_len
    }
    offset = offset + chunk_len
    chunk_idx = chunk_idx + 1
  }

  if json_off < 0 || json_len == 0 {
    return Err(GlbError::InvalidJson("missing JSON chunk"))
  }
  let json_slice = bytes[json_off:json_off + json_len]
  let json_text = @utf8.decode(json_slice) catch {
    _ => return Err(GlbError::InvalidJson("utf8 decode failed"))
  }
  let root_json = @json.parse(json_text) catch {
    _ => return Err(GlbError::InvalidJson("json parse failed"))
  }
  let root = match json_as_object(root_json) {
    Some(m) => m
    None => return Err(GlbError::InvalidJson("root must be object"))
  }

  // Check asset.version == "2.0"
  match root.get("asset").bind(json_as_object) {
    Some(asset_obj) =>
      match asset_obj.get("version").bind(json_as_string) {
        Some("2.0") => ()
        _ => return Err(GlbError::InvalidJson("asset.version must be 2.0"))
      }
    None => return Err(GlbError::InvalidJson("missing asset object"))
  }

  // Reject any required extensions (Draco, Meshopt, etc.)
  match root.get("extensionsRequired") {
    Some(ext_j) =>
      match json_as_array(ext_j) {
        Some(exts) =>
          if !exts.is_empty() {
            let first = match json_as_string(exts[0]) {
              Some(s) => s
              None => "unknown"
            }
            return Err(GlbError::UnsupportedExtension(first))
          }
        None =>
          return Err(GlbError::InvalidJson("extensionsRequired must be array"))
      }
    None => ()
  }

  // Require single embedded BIN buffer
  let buffers = match root.get("buffers").bind(json_as_array) {
    Some(a) => a
    None => return Err(GlbError::InvalidJson("missing buffers array"))
  }
  if buffers.length() != 1 {
    return Err(GlbError::ExternalBuffer)
  }
  match json_as_object(buffers[0]) {
    Some(b0) => {
      if b0.contains("uri") {
        return Err(GlbError::ExternalBuffer)
      }
      let declared_buf_len = match b0.get("byteLength").bind(json_as_int) {
        Some(v) => v
        None => return Err(GlbError::InvalidJson("buffer[0] missing byteLength"))
      }
      if bin_off < 0 || declared_buf_len < 0 || declared_buf_len > bin_len {
        return Err(
          GlbError::OutOfBounds(
            "buffer[0].byteLength \{declared_buf_len} > BIN \{bin_len}",
          ),
        )
      }
    }
    None => return Err(GlbError::InvalidJson("buffer[0] must be object"))
  }

  // Parse & bounds-check bufferViews
  let bv_json = match root.get("bufferViews").bind(json_as_array) {
    Some(a) => a
    None => return Err(GlbError::InvalidJson("missing bufferViews"))
  }
  let buffer_views : Array[GlbBufferView] = []
  for i = 0; i < bv_json.length(); i = i + 1 {
    let bv = match json_as_object(bv_json[i]) {
      Some(m) => m
      None => return Err(GlbError::InvalidJson("bufferView[\{i}] not object"))
    }
    let buf_idx = match bv.get("buffer").bind(json_as_int) {
      Some(v) => v
      None => -1
    }
    if buf_idx != 0 {
      return Err(GlbError::OutOfBounds("bufferView[\{i}].buffer != 0"))
    }
    let bo = match bv.get("byteOffset") {
      Some(j) =>
        match json_as_int(j) {
          Some(v) => v
          None => return Err(GlbError::InvalidJson("bad byteOffset"))
        }
      None => 0
    }
    let bl = match bv.get("byteLength").bind(json_as_int) {
      Some(v) => v
      None => return Err(GlbError::InvalidJson("missing byteLength"))
    }
    let bs = match bv.get("byteStride") {
      Some(j) =>
        match json_as_int(j) {
          Some(v) => v
          None => return Err(GlbError::InvalidJson("bad byteStride"))
        }
      None => 0
    }
    if bo < 0 || bl <= 0 || bs < 0 || bo.to_int64() + bl.to_int64() > bin_len.to_int64() {
      return Err(GlbError::OutOfBounds("bufferView[\{i}] out of BIN bounds"))
    }
    buffer_views.push({ byte_offset: bo, byte_length: bl, byte_stride: bs })
  }

  // Parse & bounds-check accessors
  let acc_json = match root.get("accessors").bind(json_as_array) {
    Some(a) => a
    None => return Err(GlbError::InvalidJson("missing accessors"))
  }
  let accessors : Array[GlbAccessor] = []
  for i = 0; i < acc_json.length(); i = i + 1 {
    let acc = match json_as_object(acc_json[i]) {
      Some(m) => m
      None => return Err(GlbError::InvalidJson("accessor[\{i}] not object"))
    }
    if acc.contains("sparse") {
      return Err(
        GlbError::BadAttributeFormat(
          "accessor[\{i}] sparse accessors unsupported",
        ),
      )
    }
    let bvi = match acc.get("bufferView").bind(json_as_int) {
      Some(v) => v
      None => return Err(GlbError::OutOfBounds("accessor[\{i}] missing bufferView"))
    }
    if bvi < 0 || bvi >= buffer_views.length() {
      return Err(GlbError::OutOfBounds("accessor[\{i}] invalid bufferView"))
    }
    let ao = match acc.get("byteOffset") {
      Some(j) =>
        match json_as_int(j) {
          Some(v) => v
          None => return Err(GlbError::InvalidJson("bad accessor byteOffset"))
        }
      None => 0
    }
    let comp = match acc.get("componentType").bind(json_as_int) {
      Some(v) => v
      None => return Err(GlbError::InvalidJson("missing componentType"))
    }
    let cnt = match acc.get("count").bind(json_as_int) {
      Some(v) => v
      None => return Err(GlbError::InvalidJson("missing count"))
    }
    let ty = match acc.get("type").bind(json_as_string) {
      Some(s) => s
      None => return Err(GlbError::InvalidJson("missing type"))
    }
    let csize = match component_byte_size(comp) {
      Some(v) => v
      None => return Err(GlbError::BadAttributeFormat("unknown componentType \{comp}"))
    }
    let ncomp = match type_component_count(ty) {
      Some(v) => v
      None => return Err(GlbError::BadAttributeFormat("unknown type \{ty}"))
    }
    if ao < 0 || cnt < 0 {
      return Err(GlbError::OutOfBounds("accessor[\{i}] negative offset/count"))
    }
    let bv = buffer_views[bvi]
    let elem_size = csize * ncomp
    let stride = if bv.byte_stride > 0 { bv.byte_stride } else { elem_size }
    if stride < elem_size {
      return Err(GlbError::OutOfBounds("accessor[\{i}] stride < elem_size"))
    }
    let needed = if cnt > 0 {
      ao.to_int64() + (cnt - 1).to_int64() * stride.to_int64() + elem_size.to_int64()
    } else {
      ao.to_int64()
    }
    if needed > bv.byte_length.to_int64() {
      return Err(GlbError::OutOfBounds("accessor[\{i}] overruns bufferView"))
    }
    accessors.push({
      buffer_view: bvi,
      byte_offset: ao,
      component_type: comp,
      count: cnt,
      ty,
    })
  }

  // Parse meshes & pack interleaved 36 B/vert VBO + u16 IBO
  let meshes_json = match root.get("meshes").bind(json_as_array) {
    Some(a) => a
    None => return Err(GlbError::InvalidJson("missing meshes"))
  }
  let meshes : Array[GlbPrimitive] = []
  let mesh_prim_ranges : Array[(Int, Int)] = []
  let mut total_tris = 0

  for mi = 0; mi < meshes_json.length(); mi = mi + 1 {
    let mobj = match json_as_object(meshes_json[mi]) {
      Some(m) => m
      None => return Err(GlbError::InvalidJson("mesh[\{mi}] not object"))
    }
    let prims = match mobj.get("primitives").bind(json_as_array) {
      Some(a) => a
      None => return Err(GlbError::InvalidJson("mesh[\{mi}] missing primitives"))
    }
    if prims.is_empty() {
      return Err(
        GlbError::BadAttributeFormat("mesh[\{mi}] has zero primitives"),
      )
    }
    let range_start = meshes.length()
    for pi = 0; pi < prims.length(); pi = pi + 1 {
      let prim = match json_as_object(prims[pi]) {
        Some(m) => m
        None =>
          return Err(
            GlbError::InvalidJson("mesh[\{mi}].prim[\{pi}] not object"),
          )
      }
      let mode = match prim.get("mode") {
        Some(j) =>
          match json_as_int(j) {
            Some(v) => v
            None =>
              return Err(GlbError::BadAttributeFormat("bad primitive mode"))
          }
        None => 4
      }
      if mode != 4 {
        return Err(
          GlbError::BadAttributeFormat(
            "mesh[\{mi}].prim[\{pi}] mode \{mode} != TRIANGLES(4)",
          ),
        )
      }
      let attrs = match prim.get("attributes").bind(json_as_object) {
        Some(m) => m
        None =>
          return Err(
            GlbError::BadAttributeFormat(
              "mesh[\{mi}].prim[\{pi}] missing attributes",
            ),
          )
      }
      let pos_idx = match attrs.get("POSITION").bind(json_as_int) {
        Some(v) if v >= 0 && v < accessors.length() => v
        _ =>
          return Err(
            GlbError::BadAttributeFormat(
              "mesh[\{mi}].prim[\{pi}] missing POSITION",
            ),
          )
      }
      let norm_idx = match attrs.get("NORMAL").bind(json_as_int) {
        Some(v) if v >= 0 && v < accessors.length() => v
        _ =>
          return Err(
            GlbError::BadAttributeFormat(
              "mesh[\{mi}].prim[\{pi}] missing NORMAL",
            ),
          )
      }
      let col_idx = match attrs.get("COLOR_0").bind(json_as_int) {
        Some(v) if v >= 0 && v < accessors.length() => v
        _ =>
          return Err(
            GlbError::BadAttributeFormat(
              "mesh[\{mi}].prim[\{pi}] missing COLOR_0",
            ),
          )
      }
      let idx_acc_i = match prim.get("indices").bind(json_as_int) {
        Some(v) if v >= 0 && v < accessors.length() => v
        _ =>
          return Err(
            GlbError::BadAttributeFormat(
              "mesh[\{mi}].prim[\{pi}] missing indices",
            ),
          )
      }

      let pos_acc = accessors[pos_idx]
      let norm_acc = accessors[norm_idx]
      let col_acc = accessors[col_idx]
      let idx_acc = accessors[idx_acc_i]

      if pos_acc.ty != "VEC3" || pos_acc.component_type != 5126 {
        return Err(
          GlbError::BadAttributeFormat("mesh[\{mi}] POSITION must be VEC3:f32"),
        )
      }
      if norm_acc.ty != "VEC3" || norm_acc.component_type != 5126 {
        return Err(
          GlbError::BadAttributeFormat("mesh[\{mi}] NORMAL must be VEC3:f32"),
        )
      }
      if col_acc.ty != "VEC3" || col_acc.component_type != 5126 {
        return Err(
          GlbError::BadAttributeFormat("mesh[\{mi}] COLOR_0 must be VEC3:f32"),
        )
      }
      if idx_acc.ty != "SCALAR" || idx_acc.component_type != 5123 {
        return Err(
          GlbError::BadAttributeFormat("mesh[\{mi}] indices must be SCALAR:u16"),
        )
      }
      let vcount = pos_acc.count
      if norm_acc.count != vcount || col_acc.count != vcount || vcount <= 0 {
        return Err(
          GlbError::BadAttributeFormat(
            "mesh[\{mi}] mismatched attribute counts",
          ),
        )
      }
      let icount = idx_acc.count
      if icount <= 0 || icount % 3 != 0 {
        return Err(
          GlbError::BadAttributeFormat("mesh[\{mi}] index count \{icount} invalid"),
        )
      }

      let pos_bv = buffer_views[pos_acc.buffer_view]
      let norm_bv = buffer_views[norm_acc.buffer_view]
      let col_bv = buffer_views[col_acc.buffer_view]
      let idx_bv = buffer_views[idx_acc.buffer_view]

      let pos_stride = if pos_bv.byte_stride > 0 { pos_bv.byte_stride } else { 12 }
      let norm_stride = if norm_bv.byte_stride > 0 { norm_bv.byte_stride } else { 12 }
      let col_stride = if col_bv.byte_stride > 0 { col_bv.byte_stride } else { 12 }
      let idx_stride = if idx_bv.byte_stride > 0 { idx_bv.byte_stride } else { 2 }

      let pos_base = bin_off + pos_bv.byte_offset + pos_acc.byte_offset
      let norm_base = bin_off + norm_bv.byte_offset + norm_acc.byte_offset
      let col_base = bin_off + col_bv.byte_offset + col_acc.byte_offset
      let idx_base = bin_off + idx_bv.byte_offset + idx_acc.byte_offset

      let verts = FixedArray::make(vcount * GLB_INTERLEAVED_STRIDE, b'\x00')
      let mut min_x : Float = 0.0
      let mut min_y : Float = 0.0
      let mut min_z : Float = 0.0
      let mut max_x : Float = 0.0
      let mut max_y : Float = 0.0
      let mut max_z : Float = 0.0

      for v = 0; v < vcount; v = v + 1 {
        let po = pos_base + v * pos_stride
        let no = norm_base + v * norm_stride
        let co = col_base + v * col_stride
        let px = read_f32_le(bytes, po)
        let py = read_f32_le(bytes, po + 4)
        let pz = read_f32_le(bytes, po + 8)
        let nx = read_f32_le(bytes, no)
        let ny = read_f32_le(bytes, no + 4)
        let nz = read_f32_le(bytes, no + 8)
        let cr = read_f32_le(bytes, co)
        let cg = read_f32_le(bytes, co + 4)
        let cb = read_f32_le(bytes, co + 8)

        if !float_is_finite(px) || !float_is_finite(py) || !float_is_finite(pz) {
          return Err(GlbError::NonFiniteFloat("mesh[\{mi}].POSITION[\{v}]"))
        }
        if !float_is_finite(nx) || !float_is_finite(ny) || !float_is_finite(nz) {
          return Err(GlbError::NonFiniteFloat("mesh[\{mi}].NORMAL[\{v}]"))
        }
        if !float_is_finite(cr) || !float_is_finite(cg) || !float_is_finite(cb) {
          return Err(GlbError::NonFiniteFloat("mesh[\{mi}].COLOR_0[\{v}]"))
        }
        let lo : Float = -0.000001
        let hi : Float = 1.000001
        if cr < lo || cr > hi || cg < lo || cg > hi || cb < lo || cb > hi {
          return Err(GlbError::ColorOutOfRange("mesh[\{mi}].COLOR_0[\{v}]"))
        }

        if v == 0 {
          min_x = px
          min_y = py
          min_z = pz
          max_x = px
          max_y = py
          max_z = pz
        } else {
          if px < min_x { min_x = px }
          if py < min_y { min_y = py }
          if pz < min_z { min_z = pz }
          if px > max_x { max_x = px }
          if py > max_y { max_y = py }
          if pz > max_z { max_z = pz }
        }

        let dst = v * GLB_INTERLEAVED_STRIDE
        write_u32_le_arr(verts, dst, px.reinterpret_as_uint())
        write_u32_le_arr(verts, dst + 4, py.reinterpret_as_uint())
        write_u32_le_arr(verts, dst + 8, pz.reinterpret_as_uint())
        write_u32_le_arr(verts, dst + 12, nx.reinterpret_as_uint())
        write_u32_le_arr(verts, dst + 16, ny.reinterpret_as_uint())
        write_u32_le_arr(verts, dst + 20, nz.reinterpret_as_uint())
        write_u32_le_arr(verts, dst + 24, cr.reinterpret_as_uint())
        write_u32_le_arr(verts, dst + 28, cg.reinterpret_as_uint())
        write_u32_le_arr(verts, dst + 32, cb.reinterpret_as_uint())
      }

      let indices = FixedArray::make(icount * 2, b'\x00')
      for k = 0; k < icount; k = k + 1 {
        let iv = read_u16_le(bytes, idx_base + k * idx_stride)
        if iv >= vcount {
          return Err(GlbError::IndexOutOfRange(iv, vcount))
        }
        write_u16_le_arr(indices, k * 2, iv)
      }

      let tris = icount / 3
      total_tris = total_tris + tris
      meshes.push({
        vertices: verts,
        indices,
        vertex_count: vcount,
        index_count: icount,
        triangle_count: tris,
        bounds_min: (min_x, min_y, min_z),
        bounds_max: (max_x, max_y, max_z),
      })
    }
    mesh_prim_ranges.push((range_start, prims.length()))
  }

  // Parse node hierarchy & resolve parent indices
  let nodes_json = match root.get("nodes") {
    Some(j) =>
      match json_as_array(j) {
        Some(a) => a
        None => return Err(GlbError::InvalidJson("nodes must be array"))
      }
    None => []
  }
  let ncount = nodes_json.length()
  let parent_arr = FixedArray::make(ncount, -1)
  for i = 0; i < ncount; i = i + 1 {
    let nobj = match json_as_object(nodes_json[i]) {
      Some(m) => m
      None => return Err(GlbError::InvalidJson("node[\{i}] not object"))
    }
    match nobj.get("children").bind(json_as_array) {
      Some(children) =>
        for cj in children {
          match json_as_int(cj) {
            Some(ci) if ci >= 0 && ci < ncount => parent_arr[ci] = i
            _ => return Err(GlbError::OutOfBounds("node[\{i}] child index out of range"))
          }
        }
      None => ()
    }
  }

  let nodes : Array[GlbNode] = []
  for i = 0; i < ncount; i = i + 1 {
    let nobj = match json_as_object(nodes_json[i]) {
      Some(m) => m
      None => return Err(GlbError::InvalidJson("node[\{i}] not object"))
    }
    let name = match nobj.get("name").bind(json_as_string) {
      Some(s) => s
      None => ""
    }
    let mesh_i = match nobj.get("mesh") {
      Some(j) =>
        match json_as_int(j) {
          Some(v) if v >= 0 && v < mesh_prim_ranges.length() => v
          _ => return Err(GlbError::OutOfBounds("node[\{i}].mesh out of range"))
        }
      None => -1
    }
    let (tx, ty, tz) : (Float, Float, Float) = match
      nobj.get("translation").bind(json_as_array) {
      Some(arr) =>
        if arr.length() != 3 {
          return Err(GlbError::InvalidJson("node[\{i}].translation must have 3 floats"))
        } else {
          let x = match json_as_float(arr[0]) {
            Some(f) if float_is_finite(f) => f
            _ => return Err(GlbError::NonFiniteFloat("node[\{i}].translation[0]"))
          }
          let y = match json_as_float(arr[1]) {
            Some(f) if float_is_finite(f) => f
            _ => return Err(GlbError::NonFiniteFloat("node[\{i}].translation[1]"))
          }
          let z = match json_as_float(arr[2]) {
            Some(f) if float_is_finite(f) => f
            _ => return Err(GlbError::NonFiniteFloat("node[\{i}].translation[2]"))
          }
          (x, y, z)
        }
      None => (0.0, 0.0, 0.0)
    }
    nodes.push({ name, parent: parent_arr[i], mesh: mesh_i, translation: (tx, ty, tz) })
  }

  Ok({ meshes, mesh_prim_ranges, nodes, total_triangles: total_tris })
}

///|
fn node_matches_part_name(
  node_name : String,
  member_id : String,
  part_name : String,
) -> Bool {
  node_name == part_name ||
  node_name == "\{member_id}_\{part_name}" ||
  node_name.has_suffix("_\{part_name}")
}

///|
fn abs_f32(v : Float) -> Float {
  if v < 0.0 {
    -v
  } else {
    v
  }
}

///|
/// Validates that a parsed `GlbAsset`'s node hierarchy matches `parts` (from `.parts.json` /
/// `@entities.PartsManifest`): part names, parent links, `pivot_only` vs mesh nodes, and
/// `translation == rest_offset` within `1e-4`. Returns mapped GLB node index per part.
pub fn validate_rig_nodes(
  asset : GlbAsset,
  member_id : String,
  parts : Array[GlbRigPartSpec],
) -> Result[Array[Int], GlbError] {
  let mapped : Array[Int] = []
  let tol : Float = 0.0001
  for part in parts {
    let mut found = -1
    for i = 0; i < asset.nodes.length(); i = i + 1 {
      let node = asset.nodes[i]
      let kind_ok = part.pivot_only || node.mesh >= 0
      if kind_ok && node_matches_part_name(node.name, member_id, part.name) {
        found = i
        break
      }
    }
    if found < 0 {
      return Err(
        GlbError::RigMismatch(
          "\{member_id}: missing GLB node for part \{part.name}",
        ),
      )
    }
    let node = asset.nodes[found]
    let parent_name = if node.parent >= 0 {
      asset.nodes[node.parent].name
    } else {
      ""
    }
    let parent_ok = if part.parent == "root" {
      node.parent < 0 ||
      parent_name == member_id ||
      parent_name == "\{member_id}_root" ||
      parent_name.has_suffix("_root")
    } else {
      node.parent >= 0 &&
      node_matches_part_name(parent_name, member_id, part.parent)
    }
    if !parent_ok {
      return Err(
        GlbError::RigMismatch(
          "\{member_id}.\{part.name}: GLB parent '\{parent_name}' != '\{part.parent}'",
        ),
      )
    }
    let (tx, ty, tz) = node.translation
    let (rx, ry, rz) = part.rest_offset
    if abs_f32(tx - rx) > tol || abs_f32(ty - ry) > tol || abs_f32(tz - rz) > tol {
      return Err(
        GlbError::RigMismatch(
          "\{member_id}.\{part.name}: translation != rest_offset",
        ),
      )
    }
    mapped.push(found)
  }
  Ok(mapped)
}
