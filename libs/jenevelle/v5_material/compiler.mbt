///|
/// Canonical 256-byte material UBO packer, 48-byte UV table packer, typed shader
/// variant key derivation, and FIPS 180-4 SHA-256 digest generator aligned bit-for-bit
/// with frozen `N02-A` `tools/jenevelle-v5-qa/shader/abi-descriptor.json` (`3478f464...`)
/// and `abi-vectors.json` (`48a3db5e...`).

///|
/// Packing and pass-domain options controlling `N02-A` material packing bits
/// (`PACKED_AO_IN_MR_R`, `PACKED_SHEEN_ROUGH_IN_COLOR_A`,
/// `PACKED_SPECULAR_FACTOR_IN_COLOR_A`, and `SSAO_RECEIVER`).
#derive(Debug, Eq)
pub(all) struct MaterialPackOptions {
  enable_ssao_receiver : Bool
  pack_ao_in_mr_r : Bool
  pack_sheen_rough_in_color_a : Bool
  pack_specular_factor_in_color_a : Bool
}

///|
/// Returns the default unpacked, non-SSAO `MaterialPackOptions`.
pub fn MaterialPackOptions::default_unpacked() -> MaterialPackOptions {
  {
    enable_ssao_receiver: false,
    pack_ao_in_mr_r: false,
    pack_sheen_rough_in_color_a: false,
    pack_specular_factor_in_color_a: false,
  }
}

///|
/// Typed shader variant key emitted by `v5_material` for `v5_shader` / `v5_render`.
/// Preserves `SPEC-R2-L01`: SSAO unit 15 is enabled ONLY on opaque/masked
/// non-transmissive variants, never on transmissive/blended foreground variants.
#derive(Debug, Eq)
pub(all) struct MaterialVariantKey {
  variant_name : String
  alpha_mode : AlphaMode
  double_sided : Bool
  is_unlit : Bool
  uses_transmission : Bool
  uses_clearcoat : Bool
  uses_sheen : Bool
  uses_specular : Bool
  uses_emissive_strength : Bool
  uses_ssao : Bool
  has_tangents : Bool
  requires_packed_ao_in_mr_r : Bool
  requires_packed_sheen_in_color_a : Bool
  requires_packed_specular_in_color_a : Bool
  logical_material_texture_count : Int32
  physical_material_unit_count : Int32
  abi_feature_flags : UInt32
  presence_flags : UInt32
  canonical_key_string : String
}

///|
/// Compiled binary material record ready for GPU UBO staging and binding cache lookup.
#derive(Debug, Eq)
pub(all) struct CompiledMaterialRecord {
  variant_key : MaterialVariantKey
  ubo_bytes : Bytes
  uv_table_bytes : Bytes
  ubo_sha256 : String
  uv_table_sha256 : String
  material_digest_sha256 : String
}

///|
fn write_u32_le(dst : FixedArray[Byte], off : Int32, v : UInt32) -> Unit {
  dst[off] = (v & 0xFFU).to_byte()
  dst[off + 1] = ((v >> 8) & 0xFFU).to_byte()
  dst[off + 2] = ((v >> 16) & 0xFFU).to_byte()
  dst[off + 3] = ((v >> 24) & 0xFFU).to_byte()
}

///|
fn write_f32_le(dst : FixedArray[Byte], off : Int32, v : Float) -> Unit {
  write_u32_le(dst, off, canonicalize_f32(v).reinterpret_as_uint())
}

///|
fn read_u32_le(src : Bytes, off : Int32) -> UInt32 {
  let b0 = src[off].to_int().reinterpret_as_uint()
  let b1 = src[off + 1].to_int().reinterpret_as_uint()
  let b2 = src[off + 2].to_int().reinterpret_as_uint()
  let b3 = src[off + 3].to_int().reinterpret_as_uint()
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
/// Formats `Bytes` as lowercase hexadecimal string.
pub fn bytes_to_hex(data : Bytes) -> String {
  let hex = "0123456789abcdef"
  let sb = StringBuilder(capacity=data.length() * 2)
  for i = 0; i < data.length(); i = i + 1 {
    let b = data[i].to_int()
    sb.write_char(hex[(b >> 4) & 0xF].to_int().unsafe_to_char())
    sb.write_char(hex[b & 0xF].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
fn rotr32(x : UInt32, n : Int32) -> UInt32 {
  (x >> n) | (x << (32 - n))
}

///|
/// Pure-MoonBit FIPS 180-4 SHA-256 over raw `Bytes`, returning lowercase 64-hex.
pub fn sha256_bytes_hex(data : Bytes) -> String {
  let k : FixedArray[UInt32] = [
    0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U, 0x3956c25bU, 0x59f111f1U,
    0x923f82a4U, 0xab1c5ed5U, 0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U,
    0x72be5d74U, 0x80deb1feU, 0x9bdc06a7U, 0xc19bf174U, 0xe49b69c1U, 0xefbe4786U,
    0x0fc19dc6U, 0x240ca1ccU, 0x2de92c6fU, 0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU,
    0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U, 0xc6e00bf3U, 0xd5a79147U,
    0x06ca6351U, 0x14292967U, 0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU, 0x53380d13U,
    0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U, 0xa2bfe8a1U, 0xa81a664bU,
    0xc24b8b70U, 0xc76c51a3U, 0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U,
    0x19a4c116U, 0x1e376c08U, 0x2748774cU, 0x34b0bcb5U, 0x391c0cb3U, 0x4ed8aa4aU,
    0x5b9cca4fU, 0x682e6ff3U, 0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U,
    0x90befffaU, 0xa4506cebU, 0xbef9a3f7U, 0xc67178f2U,
  ]
  let mut h0 : UInt32 = 0x6a09e667U
  let mut h1 : UInt32 = 0xbb67ae85U
  let mut h2 : UInt32 = 0x3c6ef372U
  let mut h3 : UInt32 = 0xa54ff53aU
  let mut h4 : UInt32 = 0x510e527fU
  let mut h5 : UInt32 = 0x9b05688cU
  let mut h6 : UInt32 = 0x1f83d9abU
  let mut h7 : UInt32 = 0x5be0cd19U
  let msg_len = data.length()
  let bit_len = msg_len.to_int64() * 8L
  let rem = (msg_len + 9) % 64
  let pad_zeros = if rem == 0 { 0 } else { 64 - rem }
  let total_len = msg_len + 1 + pad_zeros + 8
  let padded : FixedArray[Byte] = FixedArray::make(total_len, b'\x00')
  for i = 0; i < msg_len; i = i + 1 {
    padded[i] = data[i]
  }
  padded[msg_len] = b'\x80'
  for i = 0; i < 8; i = i + 1 {
    let shift = (7 - i) * 8
    padded[total_len - 8 + i] = ((bit_len >> shift) & 0xFFL).to_byte()
  }
  let w : FixedArray[UInt32] = FixedArray::make(64, 0U)
  let block_count = total_len / 64
  for blk = 0; blk < block_count; blk = blk + 1 {
    let boff = blk * 64
    for i = 0; i < 16; i = i + 1 {
      let o = boff + i * 4
      let b0 = padded[o].to_int().reinterpret_as_uint()
      let b1 = padded[o + 1].to_int().reinterpret_as_uint()
      let b2 = padded[o + 2].to_int().reinterpret_as_uint()
      let b3 = padded[o + 3].to_int().reinterpret_as_uint()
      w[i] = (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
    }
    for i = 16; i < 64; i = i + 1 {
      let s0 = rotr32(w[i - 15], 7) ^ rotr32(w[i - 15], 18) ^ (w[i - 15] >> 3)
      let s1 = rotr32(w[i - 2], 17) ^ rotr32(w[i - 2], 19) ^ (w[i - 2] >> 10)
      w[i] = w[i - 16] + s0 + w[i - 7] + s1
    }
    let mut a = h0
    let mut b = h1
    let mut c = h2
    let mut d = h3
    let mut e = h4
    let mut f = h5
    let mut g = h6
    let mut h = h7
    for i = 0; i < 64; i = i + 1 {
      let s1 = rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25)
      let ch = (e & f) ^ (e.lnot() & g)
      let temp1 = h + s1 + ch + k[i] + w[i]
      let s0 = rotr32(a, 2) ^ rotr32(a, 13) ^ rotr32(a, 22)
      let maj = (a & b) ^ (a & c) ^ (b & c)
      let temp2 = s0 + maj
      h = g
      g = f
      f = e
      e = d + temp1
      d = c
      c = b
      b = a
      a = temp1 + temp2
    }
    h0 = h0 + a
    h1 = h1 + b
    h2 = h2 + c
    h3 = h3 + d
    h4 = h4 + e
    h5 = h5 + f
    h6 = h6 + g
    h7 = h7 + h
  }
  let digest : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  let hs : Array[UInt32] = [h0, h1, h2, h3, h4, h5, h6, h7]
  for i = 0; i < 8; i = i + 1 {
    let v = hs[i]
    digest[i * 4] = ((v >> 24) & 0xFFU).to_byte()
    digest[i * 4 + 1] = ((v >> 16) & 0xFFU).to_byte()
    digest[i * 4 + 2] = ((v >> 8) & 0xFFU).to_byte()
    digest[i * 4 + 3] = (v & 0xFFU).to_byte()
  }
  bytes_to_hex(Bytes::from_array(digest))
}

///|
/// Computes SHA-256 over UTF-8 encoded `String`.
pub fn sha256_utf8_hex(s : String) -> String {
  sha256_bytes_hex(@utf8.encode(s))
}

///|
/// Computes the effective `N02-A` `feature_flags` word combining `ir.feature_flags_u32()`
/// with packing and `SPEC-R2-L01` SSAO receiver options.
pub fn compute_abi_feature_flags(
  ir : MaterialIR,
  opts? : MaterialPackOptions = MaterialPackOptions::default_unpacked(),
) -> UInt32 {
  let mut flags = ir.feature_flags_u32()
  if opts.pack_ao_in_mr_r {
    flags = flags | ABI_FEATURE_PACKED_AO_IN_MR_R
  }
  if opts.pack_sheen_rough_in_color_a {
    flags = flags | ABI_FEATURE_PACKED_SHEEN_ROUGH_IN_COLOR_A
  }
  if opts.pack_specular_factor_in_color_a {
    flags = flags | ABI_FEATURE_PACKED_SPECULAR_FACTOR_IN_COLOR_A
  }
  // SPEC-R2-L01: unit 15 is SSAO ONLY in opaque/masked non-transmissive passes!
  let is_foreground = ir.extension_flags().has_transmission() ||
    ir.alpha_mode() == AlphaMode::Blend
  if opts.enable_ssao_receiver && !ir.extension_flags().has_unlit() && !is_foreground {
    flags = flags | ABI_FEATURE_SSAO_RECEIVER
  }
  flags
}

///|
/// Derives the canonical typed `MaterialVariantKey` matching `N02-A` variant
/// classification and unit budget rules (`<= 11` physical material units, `SPEC-R2-L01`).
pub fn derive_material_variant_key(
  ir : MaterialIR,
  opts? : MaterialPackOptions = MaterialPackOptions::default_unpacked(),
) -> MaterialVariantKey {
  let ext = ir.extension_flags()
  let is_unlit = ext.has_unlit()
  let uses_transmission = ext.has_transmission()
  let uses_clearcoat = ext.has_clearcoat()
  let uses_sheen = ext.has_sheen()
  let uses_specular = ext.has_specular()
  let uses_emissive_strength = ext.has_emissive_strength()
  let is_foreground = uses_transmission || ir.alpha_mode() == AlphaMode::Blend
  let uses_ssao = opts.enable_ssao_receiver && !is_unlit && !is_foreground
  let logical_count = ir.uv_binding_count()
  let mut saved = 0
  if opts.pack_ao_in_mr_r &&
    ir.has_texture_slot(MetallicRoughness) &&
    ir.has_texture_slot(Occlusion) {
    saved = saved + 1
  }
  if opts.pack_sheen_rough_in_color_a &&
    ir.has_texture_slot(SheenColor) &&
    ir.has_texture_slot(SheenRoughness) {
    saved = saved + 1
  }
  if opts.pack_specular_factor_in_color_a &&
    ir.has_texture_slot(SpecularColor) &&
    ir.has_texture_slot(SpecularFactor) {
    saved = saved + 1
  }
  let physical_count = logical_count - saved
  let variant_name = if is_unlit {
    "unlit"
  } else if uses_transmission && uses_specular {
    "extended_mixed_specular_transmission_ibl_shadow"
  } else if uses_transmission {
    "mixed_clearcoat_sheen_transmission_ibl_shadow"
  } else if uses_specular && (uses_clearcoat || uses_sheen) {
    "extended_opaque_clearcoat_sheen_specular_ibl_shadow_ssao"
  } else if uses_clearcoat || uses_sheen {
    if uses_ssao {
      "clearcoat_sheen_ibl_shadow_ssao"
    } else {
      "clearcoat_sheen_ibl_shadow"
    }
  } else if uses_ssao {
    "core_mr_ibl_shadow_ssao"
  } else {
    "core_mr_ibl_shadow"
  }
  let abi_feature_flags = compute_abi_feature_flags(ir, opts~)
  let presence_flags = ir.presence_flags_u32()
  let canonical_key_string = variant_name +
    "|alpha=" +
    ir.alpha_mode().as_gltf_str() +
    "|feat=0x" +
    abi_feature_flags.to_string() +
    "|pres=0x" +
    presence_flags.to_string() +
    "|phys=" +
    physical_count.to_string()
  {
    variant_name,
    alpha_mode: ir.alpha_mode(),
    double_sided: ir.double_sided(),
    is_unlit,
    uses_transmission,
    uses_clearcoat,
    uses_sheen,
    uses_specular,
    uses_emissive_strength,
    uses_ssao,
    has_tangents: ir.has_tangents(),
    requires_packed_ao_in_mr_r: opts.pack_ao_in_mr_r,
    requires_packed_sheen_in_color_a: opts.pack_sheen_rough_in_color_a,
    requires_packed_specular_in_color_a: opts.pack_specular_factor_in_color_a,
    logical_material_texture_count: logical_count,
    physical_material_unit_count: physical_count,
    abi_feature_flags,
    presence_flags,
    canonical_key_string,
  }
}

///|
/// Packs a validated `MaterialIR` into the canonical 256-byte little-endian
/// all-`vec4` material UBO payload matching `N02-A` `abi-descriptor.json`
/// (`3478f464...`) and `abi-vectors.json` (`48a3db5e...`).
///
/// Guarantees:
/// - Exact length `256 B` (`MATERIAL_UBO_BYTES`).
/// - All 15 reserved `u32` words (`124, 200, 204, 208..252`) are strictly `0`.
/// - `-0.0` canonicalized to `+0.0` (`0x00000000`).
/// - `finite_attenuation_distance` is `0.0` whenever `PRESENCE_INFINITE_ATTENUATION_DISTANCE` is set.
pub fn pack_material_ir_to_ubo_bytes(
  ir : MaterialIR,
  opts? : MaterialPackOptions = MaterialPackOptions::default_unpacked(),
) -> Result[Bytes, MaterialRefusal] {
  let ubo = ir.ubo_fields()
  let feature_flags = compute_abi_feature_flags(ir, opts~)
  let buf : FixedArray[Byte] = FixedArray::make(MATERIAL_UBO_BYTES, b'\x00')
  // Row 0 (0..15): base_color_factor RGBA
  write_f32_le(buf, 0, ubo.row0_base_color.x)
  write_f32_le(buf, 4, ubo.row0_base_color.y)
  write_f32_le(buf, 8, ubo.row0_base_color.z)
  write_f32_le(buf, 12, ubo.row0_base_color.w)
  // Row 1 (16..31): emissive RGB + emissive_strength
  write_f32_le(buf, 16, ubo.row1_emissive_and_strength.x)
  write_f32_le(buf, 20, ubo.row1_emissive_and_strength.y)
  write_f32_le(buf, 24, ubo.row1_emissive_and_strength.z)
  write_f32_le(buf, 28, ubo.row1_emissive_and_strength.w)
  // Row 2 (32..47): metallic, roughness, normal_scale, occlusion_strength
  write_f32_le(buf, 32, ubo.row2_pbr_factors.x)
  write_f32_le(buf, 36, ubo.row2_pbr_factors.y)
  write_f32_le(buf, 40, ubo.row2_pbr_factors.z)
  write_f32_le(buf, 44, ubo.row2_pbr_factors.w)
  // Row 3 (48..63): alpha_cutoff, ior, transmission_factor, thickness_factor
  write_f32_le(buf, 48, ubo.row3_alpha_ior_trans_thick.x)
  write_f32_le(buf, 52, ubo.row3_alpha_ior_trans_thick.y)
  write_f32_le(buf, 56, ubo.row3_alpha_ior_trans_thick.z)
  write_f32_le(buf, 60, ubo.row3_alpha_ior_trans_thick.w)
  // Row 4 (64..79): attenuation RGB + finite attenuation_distance
  write_f32_le(buf, 64, ubo.row4_attenuation.x)
  write_f32_le(buf, 68, ubo.row4_attenuation.y)
  write_f32_le(buf, 72, ubo.row4_attenuation.z)
  write_f32_le(buf, 76, ubo.row4_attenuation.w)
  // Row 5 (80..95): coat_factor, coat_roughness, coat_normal_scale, specular_factor
  write_f32_le(buf, 80, ubo.row5_coat_and_specular.x)
  write_f32_le(buf, 84, ubo.row5_coat_and_specular.y)
  write_f32_le(buf, 88, ubo.row5_coat_and_specular.z)
  write_f32_le(buf, 92, ubo.row5_coat_and_specular.w)
  // Row 6 (96..111): specular_color RGB + sheen_roughness_factor
  write_f32_le(buf, 96, ubo.row6_specular_color_sheen_rough.x)
  write_f32_le(buf, 100, ubo.row6_specular_color_sheen_rough.y)
  write_f32_le(buf, 104, ubo.row6_specular_color_sheen_rough.z)
  write_f32_le(buf, 108, ubo.row6_specular_color_sheen_rough.w)
  // Row 7 (112..127): sheen_color RGB + reserved 0
  write_f32_le(buf, 112, ubo.row7_sheen_color_and_reserved.x)
  write_f32_le(buf, 116, ubo.row7_sheen_color_and_reserved.y)
  write_f32_le(buf, 120, ubo.row7_sheen_color_and_reserved.z)
  write_u32_le(buf, 124, RESERVED_U32_ZERO)
  // Row 8 (128..143): feature_flags, alpha_mode, presence_flags, uv_table_base
  write_u32_le(buf, 128, feature_flags)
  write_u32_le(buf, 132, ubo.row8_alpha_mode)
  write_u32_le(buf, 136, ubo.row8_presence_flags)
  write_u32_le(buf, 140, ubo.row8_uv_table_base)
  // Rows 9..12 (144..207): 14 local UV slot indices + 2 reserved zero words
  let s = ubo.slots
  write_u32_le(buf, 144, s.base_color)
  write_u32_le(buf, 148, s.metallic_roughness)
  write_u32_le(buf, 152, s.normal)
  write_u32_le(buf, 156, s.occlusion)
  write_u32_le(buf, 160, s.emissive)
  write_u32_le(buf, 164, s.clearcoat)
  write_u32_le(buf, 168, s.clearcoat_roughness)
  write_u32_le(buf, 172, s.clearcoat_normal)
  write_u32_le(buf, 176, s.transmission)
  write_u32_le(buf, 180, s.thickness)
  write_u32_le(buf, 184, s.specular_factor)
  write_u32_le(buf, 188, s.specular_color)
  write_u32_le(buf, 192, s.sheen_color)
  write_u32_le(buf, 196, s.sheen_roughness)
  write_u32_le(buf, 200, RESERVED_U32_ZERO)
  write_u32_le(buf, 204, RESERVED_U32_ZERO)
  // Rows 13..15 (208..255): reserved zeros (already zero-initialized, explicit check below)
  let out = Bytes::from_array(buf)
  let reserved_offs : Array[Int32] = [
    124, 200, 204, 208, 212, 216, 220, 224, 228, 232, 236, 240, 244, 248, 252,
  ]
  for i = 0; i < reserved_offs.length(); i = i + 1 {
    let off = reserved_offs[i]
    if read_u32_le(out, off) != 0U {
      return Err(
        MaterialRefusal::new(
          kind=InvalidReservedBits,
          field_path="ubo.offset[" + off.to_string() + "]",
          message="Reserved material UBO word is non-zero",
        ),
      )
    }
  }
  Ok(out)
}

///|
/// Packs up to `14` `UvBinding` entries into canonical `N * 48` little-endian
/// UV UBO bytes matching `N02-A` `abi-descriptor.json` (`<= 672 B`).
///
/// Refuses:
/// - `bindings.length() > 14` (`UvTableLimitExceeded`)
/// - Forbidden `UV_ENC_RENDER_TARGET_V_FLIP_GL_FORBIDDEN` (`0x80`) flag on any entry (`InvalidReservedBits`)
/// - Non-zero reserved `.w` component on `affine_row0` or `affine_row1` (`InvalidReservedBits`)
pub fn pack_uv_bindings_to_bytes(
  bindings : Array[UvBinding],
  opts? : MaterialPackOptions = MaterialPackOptions::default_unpacked(),
) -> Result[Bytes, MaterialRefusal] {
  if bindings.length() > MAX_UV_ENTRIES_PER_MATERIAL {
    return Err(
      MaterialRefusal::new(
        kind=UvTableLimitExceeded,
        field_path="uv_table",
        message="UV table exceeds maximum 14 entries (672 B)",
      ),
    )
  }
  let total_bytes = bindings.length() * UV_ENTRY_BYTES
  let buf : FixedArray[Byte] = FixedArray::make(total_bytes, b'\x00')
  for i = 0; i < bindings.length(); i = i + 1 {
    let b = bindings[i]
    if (b.encoding_flags & UV_ENC_RENDER_TARGET_V_FLIP_GL_FORBIDDEN) != 0U {
      return Err(
        MaterialRefusal::new(
          kind=InvalidReservedBits,
          field_path="uv_table[" + i.to_string() + "].encoding_flags",
          message="Forbidden GL render-target V-flip bit set on material UV entry",
        ),
      )
    }
    if b.affine_row0.w != (0.0 : Float) || b.affine_row1.w != (0.0 : Float) {
      return Err(
        MaterialRefusal::new(
          kind=InvalidReservedBits,
          field_path="uv_table[" + i.to_string() + "].reserved",
          message="Non-zero reserved float in UV affine row",
        ),
      )
    }
    let mut enc = b.encoding_flags
    if opts.pack_ao_in_mr_r &&
      (b.slot == MetallicRoughness || b.slot == Occlusion) {
      enc = enc | UV_ENC_PACKED_SHARED
    }
    if opts.pack_sheen_rough_in_color_a &&
      (b.slot == SheenColor || b.slot == SheenRoughness) {
      enc = enc | UV_ENC_PACKED_SHARED
    }
    if opts.pack_specular_factor_in_color_a &&
      (b.slot == SpecularColor || b.slot == SpecularFactor) {
      enc = enc | UV_ENC_PACKED_SHARED
    }
    let base = i * UV_ENTRY_BYTES
    // Row 0 (0..15): m00, m01, offset_u, 0.0
    write_f32_le(buf, base + 0, b.affine_row0.x)
    write_f32_le(buf, base + 4, b.affine_row0.y)
    write_f32_le(buf, base + 8, b.affine_row0.z)
    write_u32_le(buf, base + 12, RESERVED_U32_ZERO)
    // Row 1 (16..31): m10, m11, offset_v, 0.0
    write_f32_le(buf, base + 16, b.affine_row1.x)
    write_f32_le(buf, base + 20, b.affine_row1.y)
    write_f32_le(buf, base + 24, b.affine_row1.z)
    write_u32_le(buf, base + 28, RESERVED_U32_ZERO)
    // Row 2 (32..47): uv_set, texture_index, sampler_index, encoding_flags
    write_u32_le(buf, base + 32, b.uv_set)
    write_u32_le(buf, base + 36, b.texture_index)
    write_u32_le(buf, base + 40, b.sampler_index)
    write_u32_le(buf, base + 44, enc)
  }
  Ok(Bytes::from_array(buf))
}

///|
/// Compiles a validated `MaterialIR` into its canonical `CompiledMaterialRecord`
/// (typed variant key, 256 B material UBO bytes, `<= 672 B` UV table bytes,
/// and deterministic SHA-256 digests).
pub fn compile_material_record(
  ir : MaterialIR,
  opts? : MaterialPackOptions = MaterialPackOptions::default_unpacked(),
) -> Result[CompiledMaterialRecord, MaterialRefusal] {
  let variant_key = derive_material_variant_key(ir, opts~)
  let ubo_bytes = match pack_material_ir_to_ubo_bytes(ir, opts~) {
    Err(e) => return Err(e)
    Ok(b) => b
  }
  let uv_table_bytes = match
    pack_uv_bindings_to_bytes(ir.uv_bindings_snapshot(), opts~) {
    Err(e) => return Err(e)
    Ok(b) => b
  }
  let ubo_sha256 = sha256_bytes_hex(ubo_bytes)
  let uv_table_sha256 = sha256_bytes_hex(uv_table_bytes)
  let material_digest_sha256 = sha256_utf8_hex(
    "jenevelle-v5-mat-digest/1|" +
    FROZEN_ABI_DESCRIPTOR_SHA256 +
    "|" +
    variant_key.canonical_key_string +
    "|" +
    ubo_sha256 +
    "|" +
    uv_table_sha256,
  )
  Ok({
    variant_key,
    ubo_bytes,
    uv_table_bytes,
    ubo_sha256,
    uv_table_sha256,
    material_digest_sha256,
  })
}
