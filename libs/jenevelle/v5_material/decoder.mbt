///|
/// Production glTF 2.0 JSON material decoder, texel color-space linearizer,
/// and active-material-preserving atomic admission (`SWB5-001`, `SWB5-003`,
/// `SWB5-005`..`SWB5-008`, `SWB5-010`).

///|
/// Decodes an 8-bit unsigned RGBA texel for `slot` into canonical scene-linear
/// binary32 RGBA (`SWB5-001`, `SWB5-007`, `SWB5-008`).
///
/// For sRGB color slots (`BaseColor`, `Emissive`, `SpecularColor`, `SheenColor`),
/// R/G/B use exact IEC 61966-2-1 sRGB-to-linear transfer while Alpha stays linear.
/// For linear data slots (`MetallicRoughness`, `Normal`, `Occlusion`, `Clearcoat*`,
/// `Transmission`, `Thickness`, `SpecularFactor`, `SheenRoughness`), all 4 channels
/// are preserved linearly (`byte / 255.0`).
pub fn decode_texel_rgba8_for_slot(
  slot : TextureSlot,
  r : Byte,
  g : Byte,
  b : Byte,
  a : Byte,
) -> Vec4F32 {
  let rn = r.to_int().to_double() / 255.0
  let gn = g.to_int().to_double() / 255.0
  let bn = b.to_int().to_double() / 255.0
  let an = a.to_int().to_double() / 255.0
  let spec = slot_channel_spec(slot)
  match spec.rgb_transfer {
    Srgb =>
      Vec4F32::from_doubles(
        srgb_channel_to_linear(rn),
        srgb_channel_to_linear(gn),
        srgb_channel_to_linear(bn),
        an,
      )
    Linear => Vec4F32::from_doubles(rn, gn, bn, an)
  }
}

///|
/// Samples glTF 2.0 `metallicRoughnessTexture` RGBA8 texel (`SWB5-001`, `design.md:38`):
/// Metallic is strictly Blue (`B`), Roughness is strictly Green (`G`), Red (`R`) and
/// Alpha (`A`) are ignored in core decoding. Multiplies by validated scalar factors.
pub fn sample_metallic_roughness_texel(
  _r : Byte,
  g : Byte,
  b : Byte,
  _a : Byte,
  metallic_factor : Float,
  roughness_factor : Float,
) -> (Float, Float) {
  let g_lin = g.to_int().to_double() / 255.0
  let b_lin = b.to_int().to_double() / 255.0
  let metallic = double_to_canonical_f32(b_lin * metallic_factor.to_double())
  let roughness = double_to_canonical_f32(g_lin * roughness_factor.to_double())
  (metallic, roughness)
}

///|
/// Samples glTF 2.0 sRGB `emissiveTexture` RGB8 texel with `emissiveFactor` and
/// `KHR_materials_emissive_strength` in unclamped scene-linear HDR (`SWB5-008`).
pub fn sample_emissive_hdr_texel(
  r : Byte,
  g : Byte,
  b : Byte,
  emissive_factor : Vec3F32,
  emissive_strength : Float,
) -> Vec3F32 {
  let lin = decode_texel_rgba8_for_slot(Emissive, r, g, b, b'\xFF')
  let s = emissive_strength.to_double()
  Vec3F32::from_doubles(
    lin.x.to_double() * emissive_factor.x.to_double() * s,
    lin.y.to_double() * emissive_factor.y.to_double() * s,
    lin.z.to_double() * emissive_factor.z.to_double() * s,
  )
}

///|
/// Internal parsed texture resource entry (`sampler` resolved against `samplers[]`).
priv struct ParsedTextureRef {
  sampler_index : Int32
  sampler : SamplerDescriptor
}

///|
fn json_expect_object(
  val : @json.Json,
  field_path : String,
  extension_name : String?,
  is_known_ext_root? : Bool = false,
) -> Result[Map[String, @json.Json], MaterialRefusal] {
  match val {
    Object(m) => Ok(m)
    _ =>
      Err(
        MaterialRefusal::new(
          kind=if is_known_ext_root {
            MalformedKnownExtension
          } else {
            InvalidFieldType
          },
          field_path~,
          extension_name~,
          message="Expected JSON object",
        ),
      )
  }
}

///|
fn json_expect_array(
  val : @json.Json,
  field_path : String,
  extension_name : String?,
) -> Result[Array[@json.Json], MaterialRefusal] {
  match val {
    Array(a) => Ok(a)
    _ =>
      Err(
        MaterialRefusal::new(
          kind=InvalidFieldType,
          field_path~,
          extension_name~,
          message="Expected JSON array",
        ),
      )
  }
}

///|
fn json_expect_string(
  val : @json.Json,
  field_path : String,
  extension_name : String?,
) -> Result[String, MaterialRefusal] {
  match val {
    String(s) => Ok(s)
    _ =>
      Err(
        MaterialRefusal::new(
          kind=InvalidFieldType,
          field_path~,
          extension_name~,
          message="Expected JSON string",
        ),
      )
  }
}

///|
fn json_expect_bool(
  val : @json.Json,
  field_path : String,
  extension_name : String?,
) -> Result[Bool, MaterialRefusal] {
  match val {
    True => Ok(true)
    False => Ok(false)
    _ =>
      Err(
        MaterialRefusal::new(
          kind=InvalidFieldType,
          field_path~,
          extension_name~,
          message="Expected JSON boolean",
        ),
      )
  }
}

///|
fn json_expect_number(
  val : @json.Json,
  field_path : String,
  extension_name : String?,
) -> Result[Double, MaterialRefusal] {
  match val {
    Number(n, ..) =>
      if is_finite_double(n) {
        Ok(n)
      } else {
        Err(
          MaterialRefusal::new(
            kind=NonFiniteNumber,
            field_path~,
            extension_name~,
            message="Expected finite JSON number",
          ),
        )
      }
    _ =>
      Err(
        MaterialRefusal::new(
          kind=InvalidFieldType,
          field_path~,
          extension_name~,
          message="Expected JSON number",
        ),
      )
  }
}

///|
fn json_expect_int32(
  val : @json.Json,
  field_path : String,
  extension_name : String?,
  kind_on_bad_int? : MaterialRefusalKind = InvalidOrdinal,
) -> Result[Int32, MaterialRefusal] {
  match val {
    Number(n, ..) => {
      if !is_finite_double(n) {
        return Err(
          MaterialRefusal::new(
            kind=NonFiniteNumber,
            field_path~,
            extension_name~,
            message="Expected finite integer",
          ),
        )
      }
      if n.trunc() != n || n < -2147483648.0 || n > 2147483647.0 {
        return Err(
          MaterialRefusal::new(
            kind=kind_on_bad_int,
            field_path~,
            extension_name~,
            message="Expected exact 32-bit integer ordinal",
          ),
        )
      }
      Ok(n.to_int())
    }
    _ =>
      Err(
        MaterialRefusal::new(
          kind=InvalidFieldType,
          field_path~,
          extension_name~,
          message="Expected JSON integer",
        ),
      )
  }
}

///|
fn json_expect_vec2(
  val : @json.Json,
  field_path : String,
  extension_name : String?,
) -> Result[(Double, Double), MaterialRefusal] {
  let arr = match json_expect_array(val, field_path, extension_name) {
    Err(e) => return Err(e)
    Ok(a) => a
  }
  if arr.length() != 2 {
    return Err(
      MaterialRefusal::new(
        kind=SchemaViolation,
        field_path~,
        extension_name~,
        message="Expected 2-component numeric vector",
      ),
    )
  }
  let v0 = match json_expect_number(arr[0], field_path + "[0]", extension_name) {
    Err(e) => return Err(e)
    Ok(x) => x
  }
  let v1 = match json_expect_number(arr[1], field_path + "[1]", extension_name) {
    Err(e) => return Err(e)
    Ok(x) => x
  }
  Ok((v0, v1))
}

///|
fn json_expect_vec3(
  val : @json.Json,
  field_path : String,
  extension_name : String?,
) -> Result[(Double, Double, Double), MaterialRefusal] {
  let arr = match json_expect_array(val, field_path, extension_name) {
    Err(e) => return Err(e)
    Ok(a) => a
  }
  if arr.length() != 3 {
    return Err(
      MaterialRefusal::new(
        kind=SchemaViolation,
        field_path~,
        extension_name~,
        message="Expected 3-component numeric vector",
      ),
    )
  }
  let v0 = match json_expect_number(arr[0], field_path + "[0]", extension_name) {
    Err(e) => return Err(e)
    Ok(x) => x
  }
  let v1 = match json_expect_number(arr[1], field_path + "[1]", extension_name) {
    Err(e) => return Err(e)
    Ok(x) => x
  }
  let v2 = match json_expect_number(arr[2], field_path + "[2]", extension_name) {
    Err(e) => return Err(e)
    Ok(x) => x
  }
  Ok((v0, v1, v2))
}

///|
fn json_expect_vec4(
  val : @json.Json,
  field_path : String,
  extension_name : String?,
) -> Result[(Double, Double, Double, Double), MaterialRefusal] {
  let arr = match json_expect_array(val, field_path, extension_name) {
    Err(e) => return Err(e)
    Ok(a) => a
  }
  if arr.length() != 4 {
    return Err(
      MaterialRefusal::new(
        kind=SchemaViolation,
        field_path~,
        extension_name~,
        message="Expected 4-component numeric vector",
      ),
    )
  }
  let v0 = match json_expect_number(arr[0], field_path + "[0]", extension_name) {
    Err(e) => return Err(e)
    Ok(x) => x
  }
  let v1 = match json_expect_number(arr[1], field_path + "[1]", extension_name) {
    Err(e) => return Err(e)
    Ok(x) => x
  }
  let v2 = match json_expect_number(arr[2], field_path + "[2]", extension_name) {
    Err(e) => return Err(e)
    Ok(x) => x
  }
  let v3 = match json_expect_number(arr[3], field_path + "[3]", extension_name) {
    Err(e) => return Err(e)
    Ok(x) => x
  }
  Ok((v0, v1, v2, v3))
}

///|
fn is_extra_supported_extension(
  name : String,
  extras : Array[String],
) -> Bool {
  for i = 0; i < extras.length(); i = i + 1 {
    if extras[i] == name {
      return true
    }
  }
  false
}

///|
fn parse_samplers(
  root : Map[String, @json.Json],
) -> Result[Array[SamplerDescriptor], MaterialRefusal] {
  match root.get("samplers") {
    None => Ok([])
    Some(samplers_val) => {
      let arr = match json_expect_array(samplers_val, "samplers", None) {
        Err(e) => return Err(e)
        Ok(a) => a
      }
      let out : Array[SamplerDescriptor] = Array(capacity=arr.length())
      for i = 0; i < arr.length(); i = i + 1 {
        let p = "samplers[" + i.to_string() + "]"
        let obj = match json_expect_object(arr[i], p, None) {
          Err(e) => return Err(e)
          Ok(o) => o
        }
        let wrap_s = match obj.get("wrapS") {
          None => SamplerWrapMode::Repeat
          Some(v) => {
            let code = match
              json_expect_int32(
                v,
                p + ".wrapS",
                None,
                kind_on_bad_int=InvalidEnumValue,
              ) {
              Err(e) => return Err(e)
              Ok(c) => c
            }
            match SamplerWrapMode::from_gltf_code(code, field_path=p + ".wrapS") {
              Err(e) => return Err(e)
              Ok(m) => m
            }
          }
        }
        let wrap_t = match obj.get("wrapT") {
          None => SamplerWrapMode::Repeat
          Some(v) => {
            let code = match
              json_expect_int32(
                v,
                p + ".wrapT",
                None,
                kind_on_bad_int=InvalidEnumValue,
              ) {
              Err(e) => return Err(e)
              Ok(c) => c
            }
            match SamplerWrapMode::from_gltf_code(code, field_path=p + ".wrapT") {
              Err(e) => return Err(e)
              Ok(m) => m
            }
          }
        }
        let mag_filter = match obj.get("magFilter") {
          None => SamplerMagFilter::Linear
          Some(v) => {
            let code = match
              json_expect_int32(
                v,
                p + ".magFilter",
                None,
                kind_on_bad_int=InvalidEnumValue,
              ) {
              Err(e) => return Err(e)
              Ok(c) => c
            }
            match
              SamplerMagFilter::from_gltf_code(code, field_path=p + ".magFilter") {
              Err(e) => return Err(e)
              Ok(m) => m
            }
          }
        }
        let min_filter = match obj.get("minFilter") {
          None => SamplerMinFilter::LinearMipmapLinear
          Some(v) => {
            let code = match
              json_expect_int32(
                v,
                p + ".minFilter",
                None,
                kind_on_bad_int=InvalidEnumValue,
              ) {
              Err(e) => return Err(e)
              Ok(c) => c
            }
            match
              SamplerMinFilter::from_gltf_code(code, field_path=p + ".minFilter") {
              Err(e) => return Err(e)
              Ok(m) => m
            }
          }
        }
        out.push({ wrap_s, wrap_t, mag_filter, min_filter })
      }
      Ok(out)
    }
  }
}

///|
fn parse_textures(
  root : Map[String, @json.Json],
  samplers : Array[SamplerDescriptor],
) -> Result[Array[ParsedTextureRef], MaterialRefusal] {
  match root.get("textures") {
    None => Ok([])
    Some(tex_val) => {
      let arr = match json_expect_array(tex_val, "textures", None) {
        Err(e) => return Err(e)
        Ok(a) => a
      }
      let out : Array[ParsedTextureRef] = Array(capacity=arr.length())
      for i = 0; i < arr.length(); i = i + 1 {
        let p = "textures[" + i.to_string() + "]"
        let obj = match json_expect_object(arr[i], p, None) {
          Err(e) => return Err(e)
          Ok(o) => o
        }
        let (sampler_index, sampler) = match obj.get("sampler") {
          None => (0, SamplerDescriptor::default_gltf())
          Some(sv) => {
            let si = match json_expect_int32(sv, p + ".sampler", None) {
              Err(e) => return Err(e)
              Ok(idx) => idx
            }
            if si < 0 {
              return Err(
                MaterialRefusal::new(
                  kind=InvalidOrdinal,
                  field_path=p + ".sampler",
                  message="Negative sampler index on texture",
                ),
              )
            }
            if si >= samplers.length() {
              return Err(
                MaterialRefusal::new(
                  kind=MissingSamplerResource,
                  field_path=p + ".sampler",
                  message="Texture sampler index exceeds declared samplers array",
                ),
              )
            }
            (si, samplers[si])
          }
        }
        out.push({ sampler_index, sampler })
      }
      Ok(out)
    }
  }
}

///|
fn parse_texture_transform(
  tr_val : @json.Json,
  field_path : String,
) -> Result[UvTransformParams, MaterialRefusal] {
  let ext = Some(EXT_KHR_TEXTURE_TRANSFORM)
  let obj = match
    json_expect_object(tr_val, field_path, ext, is_known_ext_root=true) {
    Err(e) => return Err(e)
    Ok(o) => o
  }
  let (offset_u, offset_v) = match obj.get("offset") {
    None => (DEFAULT_UV_OFFSET_U, DEFAULT_UV_OFFSET_V)
    Some(v) =>
      match json_expect_vec2(v, field_path + ".offset", ext) {
        Err(e) => return Err(e)
        Ok(pair) => pair
      }
  }
  let rotation_rad = match obj.get("rotation") {
    None => DEFAULT_UV_ROTATION
    Some(v) =>
      match json_expect_number(v, field_path + ".rotation", ext) {
        Err(e) => return Err(e)
        Ok(r) => r
      }
  }
  let (scale_u, scale_v) = match obj.get("scale") {
    None => (DEFAULT_UV_SCALE_U, DEFAULT_UV_SCALE_V)
    Some(v) =>
      match json_expect_vec2(v, field_path + ".scale", ext) {
        Err(e) => return Err(e)
        Ok(pair) => pair
      }
  }
  let texcoord_override : Int32? = match obj.get("texCoord") {
    None => None
    Some(v) =>
      match json_expect_int32(v, field_path + ".texCoord", ext) {
        Err(e) => return Err(e)
        Ok(tc) => Some(tc)
      }
  }
  Ok({
    offset_u,
    offset_v,
    rotation_rad,
    scale_u,
    scale_v,
    texcoord_override,
  })
}

///|
fn parse_texture_info(
  slot : TextureSlot,
  val : @json.Json,
  textures : Array[ParsedTextureRef],
  field_path : String,
  extension_name : String?,
  optional_extensions : Array[String],
) -> Result[TextureSlotBindingInput, MaterialRefusal] {
  let obj = match json_expect_object(val, field_path, extension_name) {
    Err(e) => return Err(e)
    Ok(o) => o
  }
  let tex_idx_val = match obj.get("index") {
    None =>
      return Err(
        MaterialRefusal::new(
          kind=SchemaViolation,
          field_path=field_path + ".index",
          extension_name~,
          message="Missing required textureInfo.index",
        ),
      )
    Some(v) => v
  }
  let tex_idx = match
    json_expect_int32(tex_idx_val, field_path + ".index", extension_name) {
    Err(e) => return Err(e)
    Ok(i) => i
  }
  if tex_idx < 0 {
    return Err(
      MaterialRefusal::new(
        kind=InvalidOrdinal,
        field_path=field_path + ".index",
        extension_name~,
        message="Negative glTF texture ordinal",
      ),
    )
  }
  if tex_idx >= textures.length() {
    return Err(
      MaterialRefusal::new(
        kind=MissingTextureResource,
        field_path=field_path + ".index",
        extension_name~,
        message="Texture index exceeds declared glTF textures array",
      ),
    )
  }
  let base_texcoord = match obj.get("texCoord") {
    None => 0
    Some(v) =>
      match json_expect_int32(v, field_path + ".texCoord", extension_name) {
        Err(e) => return Err(e)
        Ok(tc) => tc
      }
  }
  let mut transform : UvTransformParams? = None
  match obj.get("extensions") {
    None => ()
    Some(exts_val) => {
      let exts_obj = match
        json_expect_object(exts_val, field_path + ".extensions", extension_name) {
        Err(e) => return Err(e)
        Ok(o) => o
      }
      for k, v in exts_obj {
        if k == EXT_KHR_TEXTURE_TRANSFORM {
          match
            parse_texture_transform(
              v,
              field_path + ".extensions.KHR_texture_transform",
            ) {
            Err(e) => return Err(e)
            Ok(tr) => transform = Some(tr)
          }
        } else if !is_supported_material_extension(k) {
          optional_extensions.push(k)
        }
      }
    }
  }
  let tref = textures[tex_idx]
  Ok({
    slot,
    texture_index: tex_idx,
    sampler_index: tref.sampler_index,
    base_texcoord,
    sampler: tref.sampler,
    transform,
  })
}

///|
/// Decodes and validates a single glTF 2.0 material from a parsed `@json.Json`
/// document into an immutable `MaterialIR` (`SWB5-001`, `SWB5-003`,
/// `SWB5-005`..`SWB5-008`, `SWB5-010`).
pub fn decode_gltf_material_from_value(
  root_json : @json.Json,
  material_index : Int32,
  available_uv_set_count? : Int32 = 1,
  has_valid_gltf_tangents? : Bool = false,
  normal_uv_degenerate? : Bool = false,
  uv_table_base? : UInt32 = 0U,
  extra_supported_document_extensions? : Array[String] = [],
) -> Result[MaterialIR, MaterialRefusal] {
  let root = match json_expect_object(root_json, "$", None) {
    Err(e) => return Err(e)
    Ok(o) => o
  }
  // 1. Resolve extensionsRequired BEFORE parsing/allocating any resources (SWB5-010).
  let extensions_required : Array[String] = []
  match root.get("extensionsRequired") {
    None => ()
    Some(req_val) => {
      let req_arr = match
        json_expect_array(req_val, "extensionsRequired", None) {
        Err(e) => return Err(e)
        Ok(a) => a
      }
      for i = 0; i < req_arr.length(); i = i + 1 {
        let p = "extensionsRequired[" + i.to_string() + "]"
        let name = match json_expect_string(req_arr[i], p, None) {
          Err(e) => return Err(e)
          Ok(s) => s
        }
        if !is_supported_material_extension(name) &&
          !is_extra_supported_extension(
            name,
            extra_supported_document_extensions,
          ) {
          return Err(
            MaterialRefusal::new(
              kind=UnsupportedRequiredExtension,
              field_path=p,
              extension_name=Some(name),
              message="Unsupported required glTF material extension: " + name,
            ),
          )
        }
        if is_supported_material_extension(name) {
          extensions_required.push(name)
        }
      }
    }
  }
  // 2. Validate material_index ordinal and materials array.
  if material_index < 0 {
    return Err(
      MaterialRefusal::new(
        kind=InvalidOrdinal,
        field_path="materials",
        message="Negative glTF material index ordinal",
      ),
    )
  }
  let materials_val = match root.get("materials") {
    None =>
      return Err(
        MaterialRefusal::new(
          kind=SchemaViolation,
          field_path="materials",
          message="glTF document contains no materials array",
        ),
      )
    Some(v) => v
  }
  let materials_arr = match json_expect_array(materials_val, "materials", None) {
    Err(e) => return Err(e)
    Ok(a) => a
  }
  if material_index >= materials_arr.length() {
    return Err(
      MaterialRefusal::new(
        kind=InvalidOrdinal,
        field_path="materials[" + material_index.to_string() + "]",
        message="Material index out of bounds",
      ),
    )
  }
  // 3. Parse samplers[] and textures[] tables.
  let samplers = match parse_samplers(root) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let textures = match parse_textures(root, samplers) {
    Err(e) => return Err(e)
    Ok(t) => t
  }
  let prefix = "materials[" + material_index.to_string() + "]"
  let mat_obj = match json_expect_object(materials_arr[material_index], prefix, None) {
    Err(e) => return Err(e)
    Ok(o) => o
  }
  // 4. Parse optional root-level extensionsUsed unknown entries if also present on material.
  let optional_extensions : Array[String] = []
  let texture_slots : Array[TextureSlotBindingInput] = []
  let mut name = ""
  match mat_obj.get("name") {
    None => ()
    Some(v) =>
      match json_expect_string(v, prefix + ".name", None) {
        Err(e) => return Err(e)
        Ok(s) => name = s
      }
  }
  let mut alpha_mode_raw = "OPAQUE"
  match mat_obj.get("alphaMode") {
    None => ()
    Some(v) =>
      match json_expect_string(v, prefix + ".alphaMode", None) {
        Err(e) => return Err(e)
        Ok(s) => alpha_mode_raw = s
      }
  }
  let mut alpha_cutoff = DEFAULT_ALPHA_CUTOFF
  match mat_obj.get("alphaCutoff") {
    None => ()
    Some(v) =>
      match json_expect_number(v, prefix + ".alphaCutoff", None) {
        Err(e) => return Err(e)
        Ok(x) => alpha_cutoff = x
      }
  }
  let mut double_sided = DEFAULT_DOUBLE_SIDED
  match mat_obj.get("doubleSided") {
    None => ()
    Some(v) =>
      match json_expect_bool(v, prefix + ".doubleSided", None) {
        Err(e) => return Err(e)
        Ok(b) => double_sided = b
      }
  }
  let mut base_color_r = DEFAULT_BASE_COLOR_R
  let mut base_color_g = DEFAULT_BASE_COLOR_G
  let mut base_color_b = DEFAULT_BASE_COLOR_B
  let mut base_color_a = DEFAULT_BASE_COLOR_A
  let mut metallic_factor = DEFAULT_METALLIC_FACTOR
  let mut roughness_factor = DEFAULT_ROUGHNESS_FACTOR
  match mat_obj.get("pbrMetallicRoughness") {
    None => ()
    Some(pbr_val) => {
      let pbr_path = prefix + ".pbrMetallicRoughness"
      let pbr_obj = match json_expect_object(pbr_val, pbr_path, None) {
        Err(e) => return Err(e)
        Ok(o) => o
      }
      match pbr_obj.get("baseColorFactor") {
        None => ()
        Some(v) =>
          match json_expect_vec4(v, pbr_path + ".baseColorFactor", None) {
            Err(e) => return Err(e)
            Ok((r, g, b, a)) => {
              base_color_r = r
              base_color_g = g
              base_color_b = b
              base_color_a = a
            }
          }
      }
      match pbr_obj.get("metallicFactor") {
        None => ()
        Some(v) =>
          match json_expect_number(v, pbr_path + ".metallicFactor", None) {
            Err(e) => return Err(e)
            Ok(x) => metallic_factor = x
          }
      }
      match pbr_obj.get("roughnessFactor") {
        None => ()
        Some(v) =>
          match json_expect_number(v, pbr_path + ".roughnessFactor", None) {
            Err(e) => return Err(e)
            Ok(x) => roughness_factor = x
          }
      }
      match pbr_obj.get("baseColorTexture") {
        None => ()
        Some(v) =>
          match
            parse_texture_info(
              BaseColor,
              v,
              textures,
              pbr_path + ".baseColorTexture",
              None,
              optional_extensions,
            ) {
            Err(e) => return Err(e)
            Ok(b) => texture_slots.push(b)
          }
      }
      match pbr_obj.get("metallicRoughnessTexture") {
        None => ()
        Some(v) =>
          match
            parse_texture_info(
              MetallicRoughness,
              v,
              textures,
              pbr_path + ".metallicRoughnessTexture",
              None,
              optional_extensions,
            ) {
            Err(e) => return Err(e)
            Ok(b) => texture_slots.push(b)
          }
      }
    }
  }
  let mut normal_scale = DEFAULT_NORMAL_SCALE
  match mat_obj.get("normalTexture") {
    None => ()
    Some(v) => {
      let np = prefix + ".normalTexture"
      let nobj = match json_expect_object(v, np, None) {
        Err(e) => return Err(e)
        Ok(o) => o
      }
      match nobj.get("scale") {
        None => ()
        Some(sv) =>
          match json_expect_number(sv, np + ".scale", None) {
            Err(e) => return Err(e)
            Ok(x) => normal_scale = x
          }
      }
      match
        parse_texture_info(Normal, v, textures, np, None, optional_extensions) {
        Err(e) => return Err(e)
        Ok(b) => texture_slots.push(b)
      }
    }
  }
  let mut occlusion_strength = DEFAULT_OCCLUSION_STRENGTH
  match mat_obj.get("occlusionTexture") {
    None => ()
    Some(v) => {
      let op = prefix + ".occlusionTexture"
      let oobj = match json_expect_object(v, op, None) {
        Err(e) => return Err(e)
        Ok(o) => o
      }
      match oobj.get("strength") {
        None => ()
        Some(sv) =>
          match json_expect_number(sv, op + ".strength", None) {
            Err(e) => return Err(e)
            Ok(x) => occlusion_strength = x
          }
      }
      match
        parse_texture_info(Occlusion, v, textures, op, None, optional_extensions) {
        Err(e) => return Err(e)
        Ok(b) => texture_slots.push(b)
      }
    }
  }
  let mut emissive_r = DEFAULT_EMISSIVE_R
  let mut emissive_g = DEFAULT_EMISSIVE_G
  let mut emissive_b = DEFAULT_EMISSIVE_B
  match mat_obj.get("emissiveFactor") {
    None => ()
    Some(v) =>
      match json_expect_vec3(v, prefix + ".emissiveFactor", None) {
        Err(e) => return Err(e)
        Ok((r, g, b)) => {
          emissive_r = r
          emissive_g = g
          emissive_b = b
        }
      }
  }
  match mat_obj.get("emissiveTexture") {
    None => ()
    Some(v) =>
      match
        parse_texture_info(
          Emissive,
          v,
          textures,
          prefix + ".emissiveTexture",
          None,
          optional_extensions,
        ) {
        Err(e) => return Err(e)
        Ok(b) => texture_slots.push(b)
      }
  }
  // 5. Parse material extensions strictly (known invalid => REFUSE; unknown optional => degrade).
  let mut emissive_strength = DEFAULT_EMISSIVE_STRENGTH
  let mut has_emissive_strength_ext = false
  let mut ior = DEFAULT_IOR
  let mut has_ior_ext = false
  let mut clearcoat_factor = DEFAULT_CLEARCOAT_FACTOR
  let mut clearcoat_roughness = DEFAULT_CLEARCOAT_ROUGHNESS
  let mut clearcoat_normal_scale = DEFAULT_CLEARCOAT_NORMAL_SCALE
  let mut has_clearcoat_ext = false
  let mut transmission_factor = DEFAULT_TRANSMISSION_FACTOR
  let mut has_transmission_ext = false
  let mut thickness_factor = DEFAULT_THICKNESS_FACTOR
  let mut attenuation_color_r = DEFAULT_ATTENUATION_COLOR_R
  let mut attenuation_color_g = DEFAULT_ATTENUATION_COLOR_G
  let mut attenuation_color_b = DEFAULT_ATTENUATION_COLOR_B
  let mut attenuation_distance : Double? = None
  let mut has_volume_ext = false
  let mut specular_factor = DEFAULT_SPECULAR_FACTOR
  let mut specular_color_r = DEFAULT_SPECULAR_COLOR_R
  let mut specular_color_g = DEFAULT_SPECULAR_COLOR_G
  let mut specular_color_b = DEFAULT_SPECULAR_COLOR_B
  let mut has_specular_ext = false
  let mut sheen_color_r = DEFAULT_SHEEN_COLOR_R
  let mut sheen_color_g = DEFAULT_SHEEN_COLOR_G
  let mut sheen_color_b = DEFAULT_SHEEN_COLOR_B
  let mut sheen_roughness = DEFAULT_SHEEN_ROUGHNESS
  let mut has_sheen_ext = false
  let mut is_unlit = false
  match mat_obj.get("extensions") {
    None => ()
    Some(exts_val) => {
      let exts_obj = match
        json_expect_object(exts_val, prefix + ".extensions", None) {
        Err(e) => return Err(e)
        Ok(o) => o
      }
      for ext_key, ext_val in exts_obj {
        let ep = prefix + ".extensions." + ext_key
        match ext_key {
          "KHR_materials_clearcoat" => {
            has_clearcoat_ext = true
            let ext_opt = Some(EXT_KHR_MATERIALS_CLEARCOAT)
            let obj = match
              json_expect_object(ext_val, ep, ext_opt, is_known_ext_root=true) {
              Err(e) => return Err(e)
              Ok(o) => o
            }
            match obj.get("clearcoatFactor") {
              None => ()
              Some(v) =>
                match
                  json_expect_number(v, ep + ".clearcoatFactor", ext_opt) {
                  Err(e) => return Err(e)
                  Ok(x) => clearcoat_factor = x
                }
            }
            match obj.get("clearcoatRoughnessFactor") {
              None => ()
              Some(v) =>
                match
                  json_expect_number(
                    v,
                    ep + ".clearcoatRoughnessFactor",
                    ext_opt,
                  ) {
                  Err(e) => return Err(e)
                  Ok(x) => clearcoat_roughness = x
                }
            }
            match obj.get("clearcoatTexture") {
              None => ()
              Some(v) =>
                match
                  parse_texture_info(
                    Clearcoat,
                    v,
                    textures,
                    ep + ".clearcoatTexture",
                    ext_opt,
                    optional_extensions,
                  ) {
                  Err(e) => return Err(e)
                  Ok(b) => texture_slots.push(b)
                }
            }
            match obj.get("clearcoatRoughnessTexture") {
              None => ()
              Some(v) =>
                match
                  parse_texture_info(
                    ClearcoatRoughness,
                    v,
                    textures,
                    ep + ".clearcoatRoughnessTexture",
                    ext_opt,
                    optional_extensions,
                  ) {
                  Err(e) => return Err(e)
                  Ok(b) => texture_slots.push(b)
                }
            }
            match obj.get("clearcoatNormalTexture") {
              None => ()
              Some(v) => {
                let cnp = ep + ".clearcoatNormalTexture"
                let cn_obj = match json_expect_object(v, cnp, ext_opt) {
                  Err(e) => return Err(e)
                  Ok(o) => o
                }
                match cn_obj.get("scale") {
                  None => ()
                  Some(sv) =>
                    match json_expect_number(sv, cnp + ".scale", ext_opt) {
                      Err(e) => return Err(e)
                      Ok(x) => clearcoat_normal_scale = x
                    }
                }
                match
                  parse_texture_info(
                    ClearcoatNormal,
                    v,
                    textures,
                    cnp,
                    ext_opt,
                    optional_extensions,
                  ) {
                  Err(e) => return Err(e)
                  Ok(b) => texture_slots.push(b)
                }
              }
            }
          }
          "KHR_materials_transmission" => {
            has_transmission_ext = true
            let ext_opt = Some(EXT_KHR_MATERIALS_TRANSMISSION)
            let obj = match
              json_expect_object(ext_val, ep, ext_opt, is_known_ext_root=true) {
              Err(e) => return Err(e)
              Ok(o) => o
            }
            match obj.get("transmissionFactor") {
              None => ()
              Some(v) =>
                match
                  json_expect_number(v, ep + ".transmissionFactor", ext_opt) {
                  Err(e) => return Err(e)
                  Ok(x) => transmission_factor = x
                }
            }
            match obj.get("transmissionTexture") {
              None => ()
              Some(v) =>
                match
                  parse_texture_info(
                    Transmission,
                    v,
                    textures,
                    ep + ".transmissionTexture",
                    ext_opt,
                    optional_extensions,
                  ) {
                  Err(e) => return Err(e)
                  Ok(b) => texture_slots.push(b)
                }
            }
          }
          "KHR_materials_volume" => {
            has_volume_ext = true
            let ext_opt = Some(EXT_KHR_MATERIALS_VOLUME)
            let obj = match
              json_expect_object(ext_val, ep, ext_opt, is_known_ext_root=true) {
              Err(e) => return Err(e)
              Ok(o) => o
            }
            match obj.get("thicknessFactor") {
              None => ()
              Some(v) =>
                match
                  json_expect_number(v, ep + ".thicknessFactor", ext_opt) {
                  Err(e) => return Err(e)
                  Ok(x) => thickness_factor = x
                }
            }
            match obj.get("thicknessTexture") {
              None => ()
              Some(v) =>
                match
                  parse_texture_info(
                    Thickness,
                    v,
                    textures,
                    ep + ".thicknessTexture",
                    ext_opt,
                    optional_extensions,
                  ) {
                  Err(e) => return Err(e)
                  Ok(b) => texture_slots.push(b)
                }
            }
            match obj.get("attenuationDistance") {
              None => ()
              Some(v) =>
                match
                  json_expect_number(v, ep + ".attenuationDistance", ext_opt) {
                  Err(e) => return Err(e)
                  Ok(x) => attenuation_distance = Some(x)
                }
            }
            match obj.get("attenuationColor") {
              None => ()
              Some(v) =>
                match json_expect_vec3(v, ep + ".attenuationColor", ext_opt) {
                  Err(e) => return Err(e)
                  Ok((r, g, b)) => {
                    attenuation_color_r = r
                    attenuation_color_g = g
                    attenuation_color_b = b
                  }
                }
            }
          }
          "KHR_materials_ior" => {
            has_ior_ext = true
            let ext_opt = Some(EXT_KHR_MATERIALS_IOR)
            let obj = match
              json_expect_object(ext_val, ep, ext_opt, is_known_ext_root=true) {
              Err(e) => return Err(e)
              Ok(o) => o
            }
            match obj.get("ior") {
              None => ()
              Some(v) =>
                match json_expect_number(v, ep + ".ior", ext_opt) {
                  Err(e) => return Err(e)
                  Ok(x) => ior = x
                }
            }
          }
          "KHR_materials_specular" => {
            has_specular_ext = true
            let ext_opt = Some(EXT_KHR_MATERIALS_SPECULAR)
            let obj = match
              json_expect_object(ext_val, ep, ext_opt, is_known_ext_root=true) {
              Err(e) => return Err(e)
              Ok(o) => o
            }
            match obj.get("specularFactor") {
              None => ()
              Some(v) =>
                match json_expect_number(v, ep + ".specularFactor", ext_opt) {
                  Err(e) => return Err(e)
                  Ok(x) => specular_factor = x
                }
            }
            match obj.get("specularTexture") {
              None => ()
              Some(v) =>
                match
                  parse_texture_info(
                    SpecularFactor,
                    v,
                    textures,
                    ep + ".specularTexture",
                    ext_opt,
                    optional_extensions,
                  ) {
                  Err(e) => return Err(e)
                  Ok(b) => texture_slots.push(b)
                }
            }
            match obj.get("specularColorFactor") {
              None => ()
              Some(v) =>
                match
                  json_expect_vec3(v, ep + ".specularColorFactor", ext_opt) {
                  Err(e) => return Err(e)
                  Ok((r, g, b)) => {
                    specular_color_r = r
                    specular_color_g = g
                    specular_color_b = b
                  }
                }
            }
            match obj.get("specularColorTexture") {
              None => ()
              Some(v) =>
                match
                  parse_texture_info(
                    SpecularColor,
                    v,
                    textures,
                    ep + ".specularColorTexture",
                    ext_opt,
                    optional_extensions,
                  ) {
                  Err(e) => return Err(e)
                  Ok(b) => texture_slots.push(b)
                }
            }
          }
          "KHR_materials_sheen" => {
            has_sheen_ext = true
            let ext_opt = Some(EXT_KHR_MATERIALS_SHEEN)
            let obj = match
              json_expect_object(ext_val, ep, ext_opt, is_known_ext_root=true) {
              Err(e) => return Err(e)
              Ok(o) => o
            }
            match obj.get("sheenColorFactor") {
              None => ()
              Some(v) =>
                match json_expect_vec3(v, ep + ".sheenColorFactor", ext_opt) {
                  Err(e) => return Err(e)
                  Ok((r, g, b)) => {
                    sheen_color_r = r
                    sheen_color_g = g
                    sheen_color_b = b
                  }
                }
            }
            match obj.get("sheenColorTexture") {
              None => ()
              Some(v) =>
                match
                  parse_texture_info(
                    SheenColor,
                    v,
                    textures,
                    ep + ".sheenColorTexture",
                    ext_opt,
                    optional_extensions,
                  ) {
                  Err(e) => return Err(e)
                  Ok(b) => texture_slots.push(b)
                }
            }
            match obj.get("sheenRoughnessFactor") {
              None => ()
              Some(v) =>
                match
                  json_expect_number(v, ep + ".sheenRoughnessFactor", ext_opt) {
                  Err(e) => return Err(e)
                  Ok(x) => sheen_roughness = x
                }
            }
            match obj.get("sheenRoughnessTexture") {
              None => ()
              Some(v) =>
                match
                  parse_texture_info(
                    SheenRoughness,
                    v,
                    textures,
                    ep + ".sheenRoughnessTexture",
                    ext_opt,
                    optional_extensions,
                  ) {
                  Err(e) => return Err(e)
                  Ok(b) => texture_slots.push(b)
                }
            }
          }
          "KHR_materials_emissive_strength" => {
            has_emissive_strength_ext = true
            let ext_opt = Some(EXT_KHR_MATERIALS_EMISSIVE_STRENGTH)
            let obj = match
              json_expect_object(ext_val, ep, ext_opt, is_known_ext_root=true) {
              Err(e) => return Err(e)
              Ok(o) => o
            }
            match obj.get("emissiveStrength") {
              None => ()
              Some(v) =>
                match
                  json_expect_number(v, ep + ".emissiveStrength", ext_opt) {
                  Err(e) => return Err(e)
                  Ok(x) => emissive_strength = x
                }
            }
          }
          "KHR_materials_unlit" => {
            is_unlit = true
            let ext_opt = Some(EXT_KHR_MATERIALS_UNLIT)
            match
              json_expect_object(ext_val, ep, ext_opt, is_known_ext_root=true) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
          }
          _ => optional_extensions.push(ext_key)
        }
      }
    }
  }
  let sampler_count_eff = if samplers.length() > 0 {
    samplers.length()
  } else {
    1
  }
  let ctx : MaterialResourceContext = {
    texture_count: textures.length(),
    sampler_count: sampler_count_eff,
    available_uv_set_count,
    has_valid_gltf_tangents,
    normal_uv_degenerate,
  }
  let desc : MaterialDescriptorInput = {
    material_index,
    name,
    extensions_required,
    optional_extensions,
    malformed_known_extensions: [],
    base_color_r,
    base_color_g,
    base_color_b,
    base_color_a,
    emissive_r,
    emissive_g,
    emissive_b,
    emissive_strength,
    has_emissive_strength_ext,
    metallic_factor,
    roughness_factor,
    normal_scale,
    occlusion_strength,
    alpha_mode_raw,
    alpha_cutoff,
    double_sided,
    ior,
    has_ior_ext,
    clearcoat_factor,
    clearcoat_roughness,
    clearcoat_normal_scale,
    has_clearcoat_ext,
    transmission_factor,
    has_transmission_ext,
    thickness_factor,
    attenuation_color_r,
    attenuation_color_g,
    attenuation_color_b,
    attenuation_distance,
    has_volume_ext,
    specular_factor,
    specular_color_r,
    specular_color_g,
    specular_color_b,
    has_specular_ext,
    sheen_color_r,
    sheen_color_g,
    sheen_color_b,
    sheen_roughness,
    has_sheen_ext,
    is_unlit,
    uv_table_base,
    texture_slots,
  }
  validate_and_build_material(desc, ctx)
}

///|
/// Strictly parses a glTF 2.0 JSON string (rejecting duplicate keys and syntax
/// errors) and decodes `materials[material_index]` into an immutable `MaterialIR`.
pub fn decode_gltf_material_json(
  doc_json : String,
  material_index : Int32,
  available_uv_set_count? : Int32 = 1,
  has_valid_gltf_tangents? : Bool = false,
  normal_uv_degenerate? : Bool = false,
  uv_table_base? : UInt32 = 0U,
  extra_supported_document_extensions? : Array[String] = [],
) -> Result[MaterialIR, MaterialRefusal] {
  let parsed = @json.parse(doc_json, reject_duplicate_keys=true) catch {
    _ =>
      return Err(
        MaterialRefusal::new(
          kind=SchemaViolation,
          field_path="$",
          message="glTF material JSON failed strict parse (syntax error or duplicate key)",
        ),
      )
  }
  decode_gltf_material_from_value(
    parsed,
    material_index,
    available_uv_set_count~,
    has_valid_gltf_tangents~,
    normal_uv_degenerate~,
    uv_table_base~,
    extra_supported_document_extensions~,
  )
}

///|
/// Decodes all materials in a glTF 2.0 JSON document atomically: if ANY material
/// is malformed or an unsupported required extension is declared, returns `Err`
/// without admitting partial results (`SWB5-010`).
pub fn decode_all_gltf_materials_json(
  doc_json : String,
  available_uv_set_count? : Int32 = 1,
  has_valid_gltf_tangents? : Bool = false,
  normal_uv_degenerate? : Bool = false,
  extra_supported_document_extensions? : Array[String] = [],
) -> Result[Array[MaterialIR], MaterialRefusal] {
  let parsed = @json.parse(doc_json, reject_duplicate_keys=true) catch {
    _ =>
      return Err(
        MaterialRefusal::new(
          kind=SchemaViolation,
          field_path="$",
          message="glTF material JSON failed strict parse (syntax error or duplicate key)",
        ),
      )
  }
  let root = match json_expect_object(parsed, "$", None) {
    Err(e) => return Err(e)
    Ok(o) => o
  }
  // Check extensionsRequired before allocating array.
  match root.get("extensionsRequired") {
    None => ()
    Some(req_val) => {
      let req_arr = match
        json_expect_array(req_val, "extensionsRequired", None) {
        Err(e) => return Err(e)
        Ok(a) => a
      }
      for i = 0; i < req_arr.length(); i = i + 1 {
        let p = "extensionsRequired[" + i.to_string() + "]"
        let name = match json_expect_string(req_arr[i], p, None) {
          Err(e) => return Err(e)
          Ok(s) => s
        }
        if !is_supported_material_extension(name) &&
          !is_extra_supported_extension(
            name,
            extra_supported_document_extensions,
          ) {
          return Err(
            MaterialRefusal::new(
              kind=UnsupportedRequiredExtension,
              field_path=p,
              extension_name=Some(name),
              message="Unsupported required glTF material extension: " + name,
            ),
          )
        }
      }
    }
  }
  let mats_arr = match root.get("materials") {
    None => return Ok([])
    Some(v) =>
      match json_expect_array(v, "materials", None) {
        Err(e) => return Err(e)
        Ok(a) => a
      }
  }
  let out : Array[MaterialIR] = Array(capacity=mats_arr.length())
  for i = 0; i < mats_arr.length(); i = i + 1 {
    match
      decode_gltf_material_from_value(
        parsed,
        i,
        available_uv_set_count~,
        has_valid_gltf_tangents~,
        normal_uv_degenerate~,
        extra_supported_document_extensions~,
      ) {
      Err(e) => return Err(e)
      Ok(ir) => out.push(ir)
    }
  }
  Ok(out)
}

///|
/// Atomic frame-preserving material admission (`SWB5-010`): attempts to decode
/// `doc_json[material_index]`; on success returns `(Some(new_ir), Ok(new_ir))`,
/// on refusal preserves `active_material` completely unchanged and returns
/// `(active_material, Err(refusal))`.
pub fn admit_material_preserving_active(
  active_material : MaterialIR?,
  doc_json : String,
  material_index : Int32,
  available_uv_set_count? : Int32 = 1,
  has_valid_gltf_tangents? : Bool = false,
  normal_uv_degenerate? : Bool = false,
) -> (MaterialIR?, Result[MaterialIR, MaterialRefusal]) {
  match
    decode_gltf_material_json(
      doc_json,
      material_index,
      available_uv_set_count~,
      has_valid_gltf_tangents~,
      normal_uv_degenerate~,
    ) {
    Ok(ir) => (Some(ir), Ok(ir))
    Err(refusal) => (active_material, Err(refusal))
  }
}
