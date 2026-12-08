///|
/// JSON codec, Base64 encoder, and structured parsers/serializers for the
/// authoritative `v6_bridge` JS ESM foreign library.

///|
fn j_str(s : String) -> @json.Json {
  @json.Json::string(s)
}

///|
fn j_int(n : Int) -> @json.Json {
  @json.Json::number(n.to_double())
}

///|
fn j_u32(n : UInt) -> @json.Json {
  @json.Json::number(n.to_double())
}

///|
fn j_num(n : Double) -> @json.Json {
  @json.Json::number(n)
}

///|
fn j_f32(n : Float) -> @json.Json {
  @json.Json::number(n.to_double())
}

///|
fn j_bool(b : Bool) -> @json.Json {
  @json.Json::boolean(b)
}

///|
fn j_null() -> @json.Json {
  @json.Json::null()
}

///|
fn j_arr(xs : Array[@json.Json]) -> @json.Json {
  @json.Json::array(xs)
}

///|
fn j_obj(pairs : Array[(String, @json.Json)]) -> @json.Json {
  let m : Map[String, @json.Json] = Map([])
  for p in pairs {
    m[p.0] = p.1
  }
  @json.Json::object(m)
}

///|
fn err_json(code : String, message : String) -> String {
  j_obj([
    ("ok", j_bool(false)),
    ("code", j_str(code)),
    ("error", j_str(message)),
  ]).stringify()
}

///|
fn parse_json_strict(raw : String) -> Result[@json.Json, String] {
  Ok(@json.parse(raw, reject_duplicate_keys=true)) catch {
    e => Err("JSON parse error: " + repr(e))
  }
}

///|
fn as_obj(j : @json.Json) -> Map[String, @json.Json]? {
  match j {
    Object(m) => Some(m)
    _ => None
  }
}

///|
fn as_arr(j : @json.Json) -> Array[@json.Json]? {
  match j {
    Array(a) => Some(a)
    _ => None
  }
}

///|
fn as_num(j : @json.Json) -> Double? {
  match j {
    Number(n, ..) => Some(n)
    _ => None
  }
}

///|
fn as_int(j : @json.Json) -> Int? {
  match j {
    Number(n, ..) =>
      if n == n && n >= -2147483648.0 && n <= 2147483647.0 {
        Some(n.to_int())
      } else {
        None
      }
    _ => None
  }
}

///|
fn as_u32(j : @json.Json) -> UInt? {
  match j {
    Number(n, ..) =>
      if n == n && n >= 0.0 && n <= 4294967295.0 {
        Some(n.to_uint())
      } else {
        None
      }
    _ => None
  }
}

///|
fn opt_str(m : Map[String, @json.Json], key : String, def : String) -> String {
  match m.get(key) {
    Some(String(s)) => s
    _ => def
  }
}

///|
fn opt_int(m : Map[String, @json.Json], key : String, def : Int) -> Int {
  match m.get(key) {
    Some(v) =>
      match as_int(v) {
        Some(n) => n
        None => def
      }
    None => def
  }
}

///|
fn opt_u32(m : Map[String, @json.Json], key : String, def : UInt) -> UInt {
  match m.get(key) {
    Some(v) =>
      match as_u32(v) {
        Some(n) => n
        None => def
      }
    None => def
  }
}

///|
fn opt_num(m : Map[String, @json.Json], key : String, def : Double) -> Double {
  match m.get(key) {
    Some(Number(n, ..)) => n
    _ => def
  }
}

///|
fn opt_bool(m : Map[String, @json.Json], key : String, def : Bool) -> Bool {
  match m.get(key) {
    Some(True) => true
    Some(False) => false
    _ => def
  }
}

///|
fn opt_str_arr(m : Map[String, @json.Json], key : String) -> Array[String] {
  let out : Array[String] = []
  match m.get(key) {
    Some(Array(xs)) =>
      for x in xs {
        match x {
          String(s) => out.push(s)
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
fn opt_int_arr(m : Map[String, @json.Json], key : String) -> Array[Int] {
  let out : Array[Int] = []
  match m.get(key) {
    Some(Array(xs)) =>
      for x in xs {
        match as_int(x) {
          Some(n) => out.push(n)
          None => ()
        }
      }
    _ => ()
  }
  out
}

///|
fn opt_num_arr(m : Map[String, @json.Json], key : String) -> Array[Double] {
  let out : Array[Double] = []
  match m.get(key) {
    Some(Array(xs)) =>
      for x in xs {
        match as_num(x) {
          Some(n) => out.push(n)
          None => ()
        }
      }
    _ => ()
  }
  out
}

///|
fn b64_char(idx : Int) -> Char {
  let alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  alphabet.code_unit_at(idx).to_int().unsafe_to_char()
}

///|
fn encode_base64(bytes : Bytes) -> String {
  let len = bytes.length()
  if len == 0 {
    return ""
  }
  let sb = StringBuilder()
  let mut i = 0
  while i < len {
    let b0 = bytes[i].to_int()
    let has1 = i + 1 < len
    let has2 = i + 2 < len
    let b1 = if has1 { bytes[i + 1].to_int() } else { 0 }
    let b2 = if has2 { bytes[i + 2].to_int() } else { 0 }
    let triple = (b0 << 16) | (b1 << 8) | b2
    sb.write_char(b64_char((triple >> 18) & 0x3F))
    sb.write_char(b64_char((triple >> 12) & 0x3F))
    if has1 {
      sb.write_char(b64_char((triple >> 6) & 0x3F))
    } else {
      sb.write_char('=')
    }
    if has2 {
      sb.write_char(b64_char(triple & 0x3F))
    } else {
      sb.write_char('=')
    }
    i = i + 3
  }
  sb.to_string()
}

///|
fn encode_rgb_f32_le_bytes(linear_rgba : Array[Float]) -> Bytes {
  let pixel_count = linear_rgba.length() / 4
  let out : Array[Byte] = []
  for p = 0; p < pixel_count; p = p + 1 {
    let base = p * 4
    for c = 0; c < 3; c = c + 1 {
      let bits = linear_rgba[base + c].reinterpret_as_uint()
      out.push((bits & 0xFFU).to_byte())
      out.push(((bits >> 8) & 0xFFU).to_byte())
      out.push(((bits >> 16) & 0xFFU).to_byte())
      out.push(((bits >> 24) & 0xFFU).to_byte())
    }
  }
  Bytes::from_array(out)
}

///|
fn parse_v5l_vec3(j : @json.Json?, def : @v5l.Vec3) -> @v5l.Vec3 {
  match j {
    Some(Array(xs)) =>
      if xs.length() >= 3 {
        let x = match as_num(xs[0]) {
          Some(v) => v
          None => def.x
        }
        let y = match as_num(xs[1]) {
          Some(v) => v
          None => def.y
        }
        let z = match as_num(xs[2]) {
          Some(v) => v
          None => def.z
        }
        @v5l.vec3(x, y, z)
      } else {
        def
      }
    Some(Object(m)) =>
      @v5l.vec3(
        opt_num(m, "x", def.x),
        opt_num(m, "y", def.y),
        opt_num(m, "z", def.z),
      )
    _ => def
  }
}

///|
fn parse_v4sc_vec3(j : @json.Json?, def : @v4sc.Vec3) -> @v4sc.Vec3 {
  match j {
    Some(Array(xs)) =>
      if xs.length() >= 3 {
        let x = match as_num(xs[0]) {
          Some(v) => v
          None => def.x
        }
        let y = match as_num(xs[1]) {
          Some(v) => v
          None => def.y
        }
        let z = match as_num(xs[2]) {
          Some(v) => v
          None => def.z
        }
        @v4sc.Vec3::new(x, y, z)
      } else {
        def
      }
    Some(Object(m)) =>
      @v4sc.Vec3::new(
        opt_num(m, "x", def.x),
        opt_num(m, "y", def.y),
        opt_num(m, "z", def.z),
      )
    _ => def
  }
}

///|
fn parse_v4sc_quat(j : @json.Json?, def : @v4sc.Quat) -> @v4sc.Quat {
  match j {
    Some(Array(xs)) =>
      if xs.length() >= 4 {
        let x = match as_num(xs[0]) {
          Some(v) => v
          None => def.x
        }
        let y = match as_num(xs[1]) {
          Some(v) => v
          None => def.y
        }
        let z = match as_num(xs[2]) {
          Some(v) => v
          None => def.z
        }
        let w = match as_num(xs[3]) {
          Some(v) => v
          None => def.w
        }
        @v4sc.Quat::new(x, y, z, w)
      } else {
        def
      }
    Some(Object(m)) =>
      @v4sc.Quat::new(
        opt_num(m, "x", def.x),
        opt_num(m, "y", def.y),
        opt_num(m, "z", def.z),
        opt_num(m, "w", def.w),
      )
    _ => def
  }
}

///|
fn parse_v4sc_trs(j : @json.Json?) -> @v4sc.Trs {
  match j {
    Some(Object(m)) =>
      @v4sc.Trs::new(
        parse_v4sc_vec3(m.get("translation"), @v4sc.Vec3::zero()),
        parse_v4sc_quat(m.get("rotation"), @v4sc.Quat::identity()),
        parse_v4sc_vec3(m.get("scale"), @v4sc.Vec3::one()),
      )
    _ => @v4sc.Trs::identity()
  }
}

///|
fn trs_to_json(trs : @v4sc.Trs) -> @json.Json {
  j_obj([
    (
      "translation",
      j_arr([
        j_num(trs.translation.x),
        j_num(trs.translation.y),
        j_num(trs.translation.z),
      ]),
    ),
    (
      "rotation",
      j_arr([
        j_num(trs.rotation.x),
        j_num(trs.rotation.y),
        j_num(trs.rotation.z),
        j_num(trs.rotation.w),
      ]),
    ),
    (
      "scale",
      j_arr([j_num(trs.scale.x), j_num(trs.scale.y), j_num(trs.scale.z)]),
    ),
  ])
}

///|
fn snapshot_to_json(snap : @v4sc.SceneSnapshot) -> @json.Json {
  let node_ids : Array[@json.Json] = []
  for id in snap.node_ids {
    node_ids.push(j_int(id))
  }
  let parent_indices : Array[@json.Json] = []
  for p in snap.parent_indices {
    parent_indices.push(j_int(p))
  }
  let local_trs : Array[@json.Json] = []
  for t in snap.local_trs {
    local_trs.push(trs_to_json(t))
  }
  j_obj([
    ("revision", j_int(snap.revision)),
    ("nodeIds", j_arr(node_ids)),
    ("parentIndices", j_arr(parent_indices)),
    ("localTrs", j_arr(local_trs)),
  ])
}

///|
fn parse_shader_value_type(s : String) -> Result[@v5s.ShaderValueType, String] {
  match s {
    "float" | "f32" | "TyFloat" => Ok(@v5s.TyFloat)
    "int" | "i32" | "TyInt" => Ok(@v5s.TyInt)
    "uint" | "u32" | "TyUInt" => Ok(@v5s.TyUInt)
    "bool" | "TyBool" => Ok(@v5s.TyBool)
    "vec2" | "TyVec2" => Ok(@v5s.TyVec2)
    "vec3" | "TyVec3" => Ok(@v5s.TyVec3)
    "vec4" | "TyVec4" => Ok(@v5s.TyVec4)
    "mat4" | "TyMat4" => Ok(@v5s.TyMat4)
    "sampler2D" | "sampler2d" | "TySampler2D" => Ok(@v5s.TySampler2D)
    _ => Err("unknown ShaderValueType: " + s)
  }
}

///|
fn parse_shader_stage(s : String) -> Result[@v5s.ShaderStage, String] {
  match s {
    "vertex" | "VertexStage" => Ok(@v5s.VertexStage)
    "fragment" | "FragmentStage" => Ok(@v5s.FragmentStage)
    "compute" | "ComputeStage" => Ok(@v5s.ComputeStage)
    _ => Err("unknown ShaderStage: " + s)
  }
}

///|
fn parse_shader_slot_hook(s : String) -> Result[@v5s.ShaderSlotHook, String] {
  match s {
    "position" | "PositionHook" => Ok(@v5s.PositionHook)
    "baseColor" | "base_color" | "BaseColorHook" => Ok(@v5s.BaseColorHook)
    "roughness" | "RoughnessHook" => Ok(@v5s.RoughnessHook)
    "normal" | "NormalHook" => Ok(@v5s.NormalHook)
    "passOutput" | "pass_output" | "PassOutputHook" => Ok(@v5s.PassOutputHook)
    _ => Err("unknown ShaderSlotHook: " + s)
  }
}

///|
fn parse_shader_node(j : @json.Json) -> Result[@v5s.ShaderIrNode, String] {
  let m = match as_obj(j) {
    Some(o) => o
    None => return Err("node entry must be a JSON object")
  }
  let id = match m.get("id") {
    Some(v) =>
      match as_int(v) {
        Some(n) => n
        None => return Err("node.id must be an integer")
      }
    None => return Err("node.id is required")
  }
  let declared_type = match
    parse_shader_value_type(opt_str(m, "type", opt_str(m, "declaredType", "float"))) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let stage = match parse_shader_stage(opt_str(m, "stage", "fragment")) {
    Ok(st) => st
    Err(e) => return Err(e)
  }
  let op_name = opt_str(m, "op", "")
  let op : @v5s.ShaderNodeOp = match op_name {
    "constFloat" | "ConstFloat" => @v5s.ConstFloat(opt_num(m, "value", 0.0))
    "constInt" | "ConstInt" => @v5s.ConstInt(opt_int(m, "value", 0))
    "constBool" | "ConstBool" => @v5s.ConstBool(opt_bool(m, "value", false))
    "constVec2" | "ConstVec2" => {
      let vals = opt_num_arr(m, "value")
      let x = if vals.length() > 0 { vals[0] } else { opt_num(m, "x", 0.0) }
      let y = if vals.length() > 1 { vals[1] } else { opt_num(m, "y", 0.0) }
      @v5s.ConstVec2(x, y)
    }
    "constVec3" | "ConstVec3" => {
      let vals = opt_num_arr(m, "value")
      let x = if vals.length() > 0 { vals[0] } else { opt_num(m, "x", 0.0) }
      let y = if vals.length() > 1 { vals[1] } else { opt_num(m, "y", 0.0) }
      let z = if vals.length() > 2 { vals[2] } else { opt_num(m, "z", 0.0) }
      @v5s.ConstVec3(x, y, z)
    }
    "constVec4" | "ConstVec4" => {
      let vals = opt_num_arr(m, "value")
      let x = if vals.length() > 0 { vals[0] } else { opt_num(m, "x", 0.0) }
      let y = if vals.length() > 1 { vals[1] } else { opt_num(m, "y", 0.0) }
      let z = if vals.length() > 2 { vals[2] } else { opt_num(m, "z", 0.0) }
      let w = if vals.length() > 3 { vals[3] } else { opt_num(m, "w", 1.0) }
      @v5s.ConstVec4(x, y, z, w)
    }
    "constMat4" | "ConstMat4" => @v5s.ConstMat4(opt_num_arr(m, "value"))
    "paramRef" | "ParamRef" =>
      @v5s.ParamRef(name=opt_str(m, "name", ""), ty=declared_type)
    "stageInput" | "StageInput" => {
      let input_stage = match
        parse_shader_stage(opt_str(m, "inputStage", opt_str(m, "stage", "fragment"))) {
        Ok(st) => st
        Err(e) => return Err(e)
      }
      @v5s.StageInput(
        name=opt_str(m, "name", ""),
        ty=declared_type,
        stage=input_stage,
      )
    }
    "uniformInput" | "UniformInput" =>
      @v5s.UniformInput(name=opt_str(m, "name", ""), ty=declared_type)
    "textureSampler" | "TextureSampler" =>
      @v5s.TextureSampler(
        name=opt_str(m, "name", "u_tex"),
        unit_index=opt_int(m, "unitIndex", 0),
      )
    "add" | "Add" => @v5s.Add(lhs=opt_int(m, "lhs", 0), rhs=opt_int(m, "rhs", 0))
    "sub" | "Sub" => @v5s.Sub(lhs=opt_int(m, "lhs", 0), rhs=opt_int(m, "rhs", 0))
    "mul" | "Mul" => @v5s.Mul(lhs=opt_int(m, "lhs", 0), rhs=opt_int(m, "rhs", 0))
    "div" | "Div" => @v5s.Div(lhs=opt_int(m, "lhs", 0), rhs=opt_int(m, "rhs", 0))
    "neg" | "Neg" => @v5s.Neg(src=opt_int(m, "src", 0))
    "dot" | "Dot" => @v5s.Dot(lhs=opt_int(m, "lhs", 0), rhs=opt_int(m, "rhs", 0))
    "cross" | "Cross" =>
      @v5s.Cross(lhs=opt_int(m, "lhs", 0), rhs=opt_int(m, "rhs", 0))
    "normalize" | "Normalize" => @v5s.Normalize(src=opt_int(m, "src", 0))
    "length" | "Length" => @v5s.Length(src=opt_int(m, "src", 0))
    "min" | "Min" => @v5s.Min(lhs=opt_int(m, "lhs", 0), rhs=opt_int(m, "rhs", 0))
    "max" | "Max" => @v5s.Max(lhs=opt_int(m, "lhs", 0), rhs=opt_int(m, "rhs", 0))
    "clamp" | "Clamp" =>
      @v5s.Clamp(
        val=opt_int(m, "val", 0),
        lo=opt_int(m, "lo", 0),
        hi=opt_int(m, "hi", 0),
      )
    "mix" | "Mix" =>
      @v5s.Mix(
        a=opt_int(m, "a", 0),
        b=opt_int(m, "b", 0),
        t=opt_int(m, "t", 0),
      )
    "sin" | "Sin" => @v5s.Sin(src=opt_int(m, "src", 0))
    "cos" | "Cos" => @v5s.Cos(src=opt_int(m, "src", 0))
    "sqrt" | "Sqrt" => @v5s.Sqrt(src=opt_int(m, "src", 0))
    "abs" | "Abs" => @v5s.Abs(src=opt_int(m, "src", 0))
    "pow" | "Pow" =>
      @v5s.Pow(base=opt_int(m, "base", 0), exp=opt_int(m, "exp", 0))
    "constructVec2" | "ConstructVec2" =>
      @v5s.ConstructVec2(x=opt_int(m, "x", 0), y=opt_int(m, "y", 0))
    "constructVec3" | "ConstructVec3" =>
      @v5s.ConstructVec3(
        x=opt_int(m, "x", 0),
        y=opt_int(m, "y", 0),
        z=opt_int(m, "z", 0),
      )
    "constructVec4" | "ConstructVec4" =>
      @v5s.ConstructVec4(
        x=opt_int(m, "x", 0),
        y=opt_int(m, "y", 0),
        z=opt_int(m, "z", 0),
        w=opt_int(m, "w", 0),
      )
    "swizzle" | "Swizzle" =>
      @v5s.Swizzle(
        src=opt_int(m, "src", 0),
        components=opt_str(m, "components", "x"),
      )
    "sample2D" | "Sample2D" =>
      @v5s.Sample2D(
        sampler_node=opt_int(m, "samplerNode", 0),
        uv_node=opt_int(m, "uvNode", 0),
      )
    "sample2DLod" | "Sample2DLod" =>
      @v5s.Sample2DLod(
        sampler_node=opt_int(m, "samplerNode", 0),
        uv_node=opt_int(m, "uvNode", 0),
        lod_node=opt_int(m, "lodNode", 0),
      )
    "dfdx" | "Dfdx" => @v5s.Dfdx(src=opt_int(m, "src", 0))
    "dfdy" | "Dfdy" => @v5s.Dfdy(src=opt_int(m, "src", 0))
    "linearToSrgb" | "LinearToSrgb" =>
      @v5s.LinearToSrgb(src=opt_int(m, "src", 0))
    "srgbToLinear" | "SrgbToLinear" =>
      @v5s.SrgbToLinear(src=opt_int(m, "src", 0))
    "compareLt" | "CompareLt" =>
      @v5s.CompareLt(lhs=opt_int(m, "lhs", 0), rhs=opt_int(m, "rhs", 0))
    "compareLe" | "CompareLe" =>
      @v5s.CompareLe(lhs=opt_int(m, "lhs", 0), rhs=opt_int(m, "rhs", 0))
    "compareGt" | "CompareGt" =>
      @v5s.CompareGt(lhs=opt_int(m, "lhs", 0), rhs=opt_int(m, "rhs", 0))
    "compareGe" | "CompareGe" =>
      @v5s.CompareGe(lhs=opt_int(m, "lhs", 0), rhs=opt_int(m, "rhs", 0))
    "compareEq" | "CompareEq" =>
      @v5s.CompareEq(lhs=opt_int(m, "lhs", 0), rhs=opt_int(m, "rhs", 0))
    "selectBranch" | "SelectBranch" =>
      @v5s.SelectBranch(
        cond=opt_int(m, "cond", 0),
        then_val=opt_int(m, "thenVal", 0),
        else_val=opt_int(m, "elseVal", 0),
      )
    "callFunction" | "CallFunction" =>
      @v5s.CallFunction(
        fn_name=opt_str(m, "fnName", ""),
        args=opt_int_arr(m, "args"),
      )
    "boundedLoop" | "BoundedLoop" =>
      @v5s.BoundedLoop(
        init_val=opt_int(m, "initVal", 0),
        step_fn_name=opt_str(m, "stepFnName", ""),
        iterations=opt_int(m, "iterations", 1),
        extra_arg=opt_int(m, "extraArg", 0),
      )
    _ => return Err("unknown ShaderNodeOp: " + op_name)
  }
  Ok({ id, op, declared_type, stage })
}

///|
fn parse_shader_cpu_value(j : @json.Json) -> Result[@v5s.ShaderCpuValue, String] {
  match j {
    Number(n, ..) => Ok(@v5s.CpuFloat(n))
    True => Ok(@v5s.CpuBool(true))
    False => Ok(@v5s.CpuBool(false))
    Array(xs) => {
      let nums : Array[Double] = []
      for x in xs {
        match as_num(x) {
          Some(v) => nums.push(v)
          None => return Err("cpu input array elements must be numbers")
        }
      }
      if nums.length() == 2 {
        Ok(@v5s.CpuVec2(nums[0], nums[1]))
      } else if nums.length() == 3 {
        Ok(@v5s.CpuVec3(nums[0], nums[1], nums[2]))
      } else if nums.length() == 4 {
        Ok(@v5s.CpuVec4(nums[0], nums[1], nums[2], nums[3]))
      } else if nums.length() == 16 {
        Ok(@v5s.CpuMat4(nums))
      } else {
        Err("unsupported cpu input array length: " + nums.length().to_string())
      }
    }
    Object(m) => {
      let kind = opt_str(m, "kind", "float")
      match kind {
        "int" => Ok(@v5s.CpuInt(opt_int(m, "value", 0)))
        "bool" => Ok(@v5s.CpuBool(opt_bool(m, "value", false)))
        "float" => Ok(@v5s.CpuFloat(opt_num(m, "value", 0.0)))
        _ => Err("unknown cpu input object kind: " + kind)
      }
    }
    _ => Err("unsupported cpu input value")
  }
}

///|
fn shader_cpu_value_to_json(v : @v5s.ShaderCpuValue) -> @json.Json {
  match v {
    @v5s.CpuFloat(f) => j_num(f)
    @v5s.CpuInt(i) => j_int(i)
    @v5s.CpuBool(b) => j_bool(b)
    @v5s.CpuVec2(x, y) => j_arr([j_num(x), j_num(y)])
    @v5s.CpuVec3(x, y, z) => j_arr([j_num(x), j_num(y), j_num(z)])
    @v5s.CpuVec4(x, y, z, w) => j_arr([j_num(x), j_num(y), j_num(z), j_num(w)])
    @v5s.CpuMat4(xs) => {
      let arr : Array[@json.Json] = []
      for x in xs {
        arr.push(j_num(x))
      }
      j_arr(arr)
    }
  }
}

///|
fn parse_v6_light_descriptors(
  arr : Array[@json.Json],
) -> Result[Array[@v5l.V6LightDescriptor], String] {
  let out : Array[@v5l.V6LightDescriptor] = []
  for idx = 0; idx < arr.length(); idx = idx + 1 {
    let m = match as_obj(arr[idx]) {
      Some(o) => o
      None => return Err("light entry must be a JSON object")
    }
    let type_tag = opt_str(m, "type", opt_str(m, "kind", ""))
    let stable_id = opt_u32(m, "stableId", (idx + 1).reinterpret_as_uint())
    let declared_priority = opt_int(m, "priority", 0)
    let importance_score = opt_num(m, "importance", 1.0)
    let enabled = opt_bool(m, "enabled", true)
    let color = parse_v5l_vec3(m.get("color"), @v5l.vec3(1.0, 1.0, 1.0))
    let intensity = opt_num(m, "intensity", 1.0)
    let pos = parse_v5l_vec3(m.get("position"), @v5l.vec3(0.0, 5.0, 0.0))
    let dir = parse_v5l_vec3(m.get("direction"), @v5l.vec3(0.0, -1.0, 0.0))
    let casts_shadow = opt_bool(m, "castsShadow", false)
    let light : @v5l.V6Light = match type_tag {
      "directional" | "Directional" =>
        @v5l.V6Light::Directional({
          stable_id,
          color_linear: color,
          intensity,
          emission_direction: dir,
          casts_shadow,
          csm_enabled: opt_bool(m, "csmEnabled", casts_shadow),
        })
      "point" | "Point" =>
        @v5l.V6Light::Point({
          stable_id,
          position: pos,
          color_linear: color,
          intensity,
          range: opt_num(m, "range", 10.0),
          casts_shadow,
          shadow_near: opt_num(m, "shadowNear", 0.1),
        })
      "spot" | "Spot" =>
        @v5l.V6Light::Spot({
          stable_id,
          position: pos,
          emission_direction: dir,
          color_linear: color,
          intensity,
          range: opt_num(m, "range", 15.0),
          inner_cone_angle: opt_num(m, "innerConeAngle", 0.3),
          outer_cone_angle: opt_num(m, "outerConeAngle", 0.6),
          casts_shadow,
          shadow_near: opt_num(m, "shadowNear", 0.1),
        })
      "ambient" | "Ambient" =>
        @v5l.V6Light::Ambient({ stable_id, color_linear: color, intensity })
      "hemisphere" | "Hemisphere" =>
        @v5l.V6Light::Hemisphere({
          stable_id,
          sky_color_linear: parse_v5l_vec3(m.get("skyColor"), color),
          ground_color_linear: parse_v5l_vec3(
            m.get("groundColor"),
            @v5l.vec3(0.2, 0.2, 0.2),
          ),
          intensity,
          up_direction: parse_v5l_vec3(m.get("up"), @v5l.vec3(0.0, 1.0, 0.0)),
        })
      "rect_area" | "RectArea" | "rectArea" => {
        let default_up = if dir.x * dir.x + dir.z * dir.z < 1.0e-6 {
          @v5l.vec3(0.0, 0.0, 1.0)
        } else {
          @v5l.vec3(0.0, 1.0, 0.0)
        }
        @v5l.V6Light::RectArea({
          stable_id,
          position: pos,
          emission_direction: dir,
          up_direction: parse_v5l_vec3(m.get("up"), default_up),
          width: opt_num(m, "width", 2.0),
          height: opt_num(m, "height", 2.0),
          color_linear: color,
          intensity,
        })
      }
      _ =>
        // Preserve the exact unrecognized `type_tag` so `v5_lighting::admit_frame_lights`
        // emits the authoritative `LightAdmissionRefusal`.
        @v5l.V6Light::Ambient({ stable_id, color_linear: color, intensity })
    }
    out.push({
      type_tag,
      light,
      declared_priority,
      importance_score,
      enabled,
    })
  }
  Ok(out)
}

///|
fn parse_post_format(s : String) -> Result[@v5p.AttachmentFormat, String] {
  match s {
    "rgba16float" | "Rgba16Float" => Ok(@v5p.Rgba16Float)
    "rgba16f" | "Rgba16fHalfFloat" => Ok(@v5p.Rgba16fHalfFloat)
    "rg11b10ufloat" | "Rg11b10Ufloat" => Ok(@v5p.Rg11b10Ufloat)
    "rgba8unorm" | "Rgba8Unorm" | "rgba8" => Ok(@v5p.Rgba8Unorm)
    "rgba8unorm-srgb" | "Rgba8UnormSrgb" => Ok(@v5p.Rgba8UnormSrgb)
    "bgra8unorm" | "Bgra8Unorm" => Ok(@v5p.Bgra8Unorm)
    "bgra8unorm-srgb" | "Bgra8UnormSrgb" => Ok(@v5p.Bgra8UnormSrgb)
    "srgb8alpha8" | "Srgb8Alpha8" => Ok(@v5p.Srgb8Alpha8)
    "depth32float" | "Depth32Float" => Ok(@v5p.Depth32Float)
    "depth24plus" | "Depth24Plus" => Ok(@v5p.Depth24Plus)
    "depth_component24" | "DepthComponent24" => Ok(@v5p.DepthComponent24)
    "r8unorm" | "R8Unorm" => Ok(@v5p.R8Unorm)
    "rgba16float_view_normal" | "Rgba16FloatViewNormal" =>
      Ok(@v5p.Rgba16FloatViewNormal)
    _ => Err("unknown AttachmentFormat: " + s)
  }
}

///|
fn parse_post_color_domain(s : String) -> Result[@v5p.ColorDomain, String] {
  match s {
    "scene_linear_hdr" | "SceneLinearHdr" => Ok(@v5p.SceneLinearHdr)
    "display_linear_srgb" | "DisplayLinearSrgb" => Ok(@v5p.DisplayLinearSrgb)
    "display_encoded_srgb" | "DisplayEncodedSrgb" => Ok(@v5p.DisplayEncodedSrgb)
    "depth_linear" | "DepthLinear" => Ok(@v5p.DepthLinear)
    "view_space_normal" | "ViewSpaceNormal" => Ok(@v5p.ViewSpaceNormal)
    "scalar_occlusion" | "ScalarOcclusion" => Ok(@v5p.ScalarOcclusion)
    _ => Err("unknown ColorDomain: " + s)
  }
}

///|
fn parse_post_stage(
  s : String,
  custom_label : String,
) -> Result[@v5p.ComposablePassStage, String] {
  match s {
    "depth_prepass" | "DepthPrepass" => Ok(@v5p.DepthPrepass)
    "gtao" | "GtaoPass" => Ok(@v5p.GtaoPass)
    "opaque_scene" | "OpaqueScene" => Ok(@v5p.OpaqueScene)
    "transmission_copy" | "TransmissionCopy" => Ok(@v5p.TransmissionCopy)
    "reflection" | "ReflectionPass" => Ok(@v5p.ReflectionPass)
    "temporal_accumulation" | "TemporalAccumulation" =>
      Ok(@v5p.TemporalAccumulation)
    "linear_hdr_bloom" | "bloom" | "LinearHdrBloom" => Ok(@v5p.LinearHdrBloom)
    "depth_of_field" | "dof" | "DepthOfField" => Ok(@v5p.DepthOfField)
    "stable_id_outline" | "outline" | "StableIdOutlinePass" =>
      Ok(@v5p.StableIdOutlinePass)
    "color_grading_lut" | "lut" | "ColorGradingLut" => Ok(@v5p.ColorGradingLut)
    "tone_mapping" | "tonemap" | "ToneMappingPass" => Ok(@v5p.ToneMappingPass)
    "post_aa" | "PostAntiAliasing" => Ok(@v5p.PostAntiAliasing)
    "display_encode" | "DisplayEncode" => Ok(@v5p.DisplayEncode)
    "custom" | "CustomUserPass" =>
      Ok(@v5p.CustomUserPass(if custom_label == "" { "custom" } else { custom_label }))
    _ => Ok(@v5p.CustomUserPass(s))
  }
}

///|
fn parse_post_attachment(
  j : @json.Json,
  default_w : Int,
  default_h : Int,
) -> Result[@v5p.ComposableAttachmentDecl, String] {
  let m = match as_obj(j) {
    Some(o) => o
    None => return Err("attachment declaration must be a JSON object")
  }
  let attachment_id = opt_str(m, "attachmentId", opt_str(m, "id", ""))
  if attachment_id == "" {
    return Err("attachment.id is required")
  }
  let format = match
    parse_post_format(opt_str(m, "format", "rgba16float")) {
    Ok(f) => f
    Err(e) => return Err(e)
  }
  let color_domain = match
    parse_post_color_domain(opt_str(m, "colorDomain", "scene_linear_hdr")) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  Ok({
    attachment_id,
    format,
    color_domain,
    width: opt_int(m, "width", default_w),
    height: opt_int(m, "height", default_h),
    sample_count: opt_int(m, "sampleCount", 1),
    is_external_input: opt_bool(m, "isExternalInput", false),
    is_presentation_output: opt_bool(m, "isPresentationOutput", false),
  })
}

///|
fn parse_post_pass(j : @json.Json) -> Result[@v5p.ComposablePassDecl, String] {
  let m = match as_obj(j) {
    Some(o) => o
    None => return Err("pass declaration must be a JSON object")
  }
  let pass_id = opt_str(m, "passId", opt_str(m, "id", ""))
  if pass_id == "" {
    return Err("pass.id is required")
  }
  let stage = match
    parse_post_stage(
      opt_str(m, "stage", "custom"),
      opt_str(m, "customLabel", pass_id),
    ) {
    Ok(st) => st
    Err(e) => return Err(e)
  }
  Ok({
    pass_id,
    stage,
    reads: opt_str_arr(m, "reads"),
    writes: opt_str_arr(m, "writes"),
    explicit_after: opt_str_arr(m, "explicitAfter"),
    receives_subpixel_jitter: opt_bool(m, "receivesSubpixelJitter", false),
    applies_srgb_encode: opt_bool(m, "appliesSrgbEncode", false),
    requires_hdr_target: opt_bool(m, "requiresHdrTarget", false),
    texture_binding_count: opt_int(m, "textureBindingCount", 1),
  })
}

///|
fn serialize_gltf_asset(asset : @v4g.V6NormalizedAsset) -> String {
  let mut instance_count = 0
  for node in asset.nodes {
    match node.gpu_instancing {
      Some(inst) => instance_count = instance_count + inst.instance_count
      None => ()
    }
  }
  let mats_json : Array[@json.Json] = []
  for mat in asset.materials {
    mats_json.push(
      j_obj([
        ("index", j_int(mat.index)),
        ("name", j_str(mat.name)),
        (
          "baseColor",
          j_arr([
            j_f32(mat.base_color_r),
            j_f32(mat.base_color_g),
            j_f32(mat.base_color_b),
            j_f32(mat.base_color_a),
          ]),
        ),
        ("metallicFactor", j_f32(mat.metallic_factor)),
        ("roughnessFactor", j_f32(mat.roughness_factor)),
        ("alphaMode", j_str(mat.alpha_mode.as_str())),
        ("alphaCutoff", j_f32(mat.alpha_cutoff)),
        ("doubleSided", j_bool(mat.double_sided)),
        ("unlit", j_bool(mat.unlit)),
        ("ior", j_f32(mat.ior)),
        ("emissiveStrength", j_f32(mat.emissive_strength)),
        ("hasClearcoat", j_bool(mat.clearcoat is Some(_))),
        ("hasSheen", j_bool(mat.sheen is Some(_))),
        ("hasSpecular", j_bool(mat.specular is Some(_))),
        ("hasTransmission", j_bool(mat.transmission is Some(_))),
        ("hasVolume", j_bool(mat.volume is Some(_))),
      ]),
    )
  }
  let anims_json : Array[@json.Json] = []
  for clip in asset.clips {
    anims_json.push(
      j_obj([
        ("clipId", j_str(clip.clip_id)),
        ("gltfIndex", j_int(clip.gltf_index)),
        ("durationSec", j_f32(clip.duration_sec)),
        ("channelCount", j_int(clip.channels.length())),
        ("samplerCount", j_int(clip.samplers.length())),
      ]),
    )
  }
  let lights_json : Array[@json.Json] = []
  for lt in asset.lights {
    let range_json = match lt.range {
      Some(r) => j_f32(r)
      None => j_null()
    }
    lights_json.push(
      j_obj([
        ("index", j_int(lt.index)),
        ("name", j_str(lt.name)),
        ("type", j_str(lt.light_type.as_str())),
        (
          "color",
          j_arr([j_f32(lt.color.x), j_f32(lt.color.y), j_f32(lt.color.z)]),
        ),
        ("intensity", j_f32(lt.intensity)),
        ("range", range_json),
        ("innerConeAngle", j_f32(lt.spot_inner_cone_angle)),
        ("outerConeAngle", j_f32(lt.spot_outer_cone_angle)),
      ]),
    )
  }
  j_obj([
    ("ok", j_bool(true)),
    ("canonicalDigest", j_str(asset.canonical_digest)),
    ("artifactDigest", j_str(asset.artifact_digest)),
    ("nodeCount", j_int(asset.nodes.length())),
    ("meshCount", j_int(asset.meshes.length())),
    ("materialCount", j_int(asset.materials.length())),
    ("animationCount", j_int(asset.clips.length())),
    ("skinCount", j_int(asset.skins.length())),
    ("lightCount", j_int(asset.lights.length())),
    ("instanceCount", j_int(instance_count)),
    ("totalVertices", j_int(asset.total_vertices)),
    ("totalTriangles", j_int(asset.total_triangles)),
    ("materials", j_arr(mats_json)),
    ("animations", j_arr(anims_json)),
    ("lights", j_arr(lights_json)),
    ("refusal", j_null()),
  ]).stringify()
}

///|
fn serialize_gltf_refusal(err : @v4g.V4GlbError) -> String {
  let diag = @v4g.classify_refusal(err)
  j_obj([
    ("ok", j_bool(false)),
    ("canonicalDigest", j_str("")),
    ("nodeCount", j_int(0)),
    ("meshCount", j_int(0)),
    ("materialCount", j_int(0)),
    ("animationCount", j_int(0)),
    ("skinCount", j_int(0)),
    ("lightCount", j_int(0)),
    ("instanceCount", j_int(0)),
    ("materials", j_arr([])),
    ("animations", j_arr([])),
    ("lights", j_arr([])),
    (
      "refusal",
      j_obj([
        ("requirementId", j_str(diag.requirement_id)),
        ("verdict", j_str(diag.verdict.as_str())),
        ("reason", j_str(diag.reason)),
        ("offendingSubject", j_str(diag.offending_subject)),
        ("recoveryAction", j_str(diag.recovery_action)),
        ("error", j_str(repr(err))),
      ]),
    ),
  ]).stringify()
}

///|
fn j_int_arr(xs : Array[Int]) -> @json.Json {
  let out : Array[@json.Json] = Array(capacity=xs.length())
  for x in xs {
    out.push(j_int(x))
  }
  j_arr(out)
}

///|
fn j_f32_arr(xs : Array[Float]) -> @json.Json {
  let out : Array[@json.Json] = Array(capacity=xs.length())
  for x in xs {
    out.push(j_f32(x))
  }
  j_arr(out)
}

///|
fn j_str_arr(xs : Array[String]) -> @json.Json {
  let out : Array[@json.Json] = Array(capacity=xs.length())
  for x in xs {
    out.push(j_str(x))
  }
  j_arr(out)
}

///|
fn j_v4_vec3(v : @v4g.V4Vec3) -> @json.Json {
  j_arr([j_f32(v.x), j_f32(v.y), j_f32(v.z)])
}

///|
fn j_v4_trs(trs : @v4g.V4NodeTrs) -> @json.Json {
  j_obj([
    ("translation", j_v4_vec3(trs.translation)),
    (
      "rotation",
      j_arr([
        j_f32(trs.rotation.x),
        j_f32(trs.rotation.y),
        j_f32(trs.rotation.z),
        j_f32(trs.rotation.w),
      ]),
    ),
    ("scale", j_v4_vec3(trs.scale)),
  ])
}

///|
fn j_v6_tex_transform(t : @v4g.V6TextureTransform?) -> @json.Json {
  match t {
    None => j_null()
    Some(xf) =>
      j_obj([
        ("offset", j_arr([j_f32(xf.offset_u), j_f32(xf.offset_v)])),
        ("rotation", j_f32(xf.rotation)),
        ("scale", j_arr([j_f32(xf.scale_u), j_f32(xf.scale_v)])),
        (
          "texCoordOverride",
          match xf.tex_coord_override {
            Some(tc) => j_int(tc)
            None => j_null()
          },
        ),
      ])
  }
}

///|
fn j_v6_tex_ref(r : @v4g.V6TextureRef?) -> @json.Json {
  match r {
    None => j_null()
    Some(tr) =>
      j_obj([
        ("textureIndex", j_int(tr.texture_index)),
        ("texCoord", j_int(tr.tex_coord)),
        ("baseTexCoord", j_int(tr.base_tex_coord)),
        ("transform", j_v6_tex_transform(tr.transform)),
      ])
  }
}

///|
fn serialize_gltf_material_full(mat : @v4g.V6Material) -> @json.Json {
  let clearcoat_json = match mat.clearcoat {
    None => j_null()
    Some(cc) =>
      j_obj([
        ("factor", j_f32(cc.factor)),
        ("texture", j_v6_tex_ref(cc.texture)),
        ("roughnessFactor", j_f32(cc.roughness_factor)),
        ("roughnessTexture", j_v6_tex_ref(cc.roughness_texture)),
        ("normalTexture", j_v6_tex_ref(cc.normal_texture)),
        ("normalScale", j_f32(cc.normal_scale)),
      ])
  }
  let sheen_json = match mat.sheen {
    None => j_null()
    Some(sh) =>
      j_obj([
        ("colorFactor", j_v4_vec3(sh.color_factor)),
        ("colorTexture", j_v6_tex_ref(sh.color_texture)),
        ("roughnessFactor", j_f32(sh.roughness_factor)),
        ("roughnessTexture", j_v6_tex_ref(sh.roughness_texture)),
      ])
  }
  let specular_json = match mat.specular {
    None => j_null()
    Some(sp) =>
      j_obj([
        ("factor", j_f32(sp.factor)),
        ("texture", j_v6_tex_ref(sp.texture)),
        ("colorFactor", j_v4_vec3(sp.color_factor)),
        ("colorTexture", j_v6_tex_ref(sp.color_texture)),
      ])
  }
  let transmission_json = match mat.transmission {
    None => j_null()
    Some(tr) =>
      j_obj([
        ("factor", j_f32(tr.factor)),
        ("texture", j_v6_tex_ref(tr.texture)),
      ])
  }
  let volume_json = match mat.volume {
    None => j_null()
    Some(vol) =>
      j_obj([
        ("thicknessFactor", j_f32(vol.thickness_factor)),
        ("thicknessTexture", j_v6_tex_ref(vol.thickness_texture)),
        ("attenuationDistance", j_f32(vol.attenuation_distance)),
        ("attenuationColor", j_v4_vec3(vol.attenuation_color)),
      ])
  }
  j_obj([
    ("index", j_int(mat.index)),
    ("name", j_str(mat.name)),
    (
      "baseColor",
      j_arr([
        j_f32(mat.base_color_r),
        j_f32(mat.base_color_g),
        j_f32(mat.base_color_b),
        j_f32(mat.base_color_a),
      ]),
    ),
    ("metallicFactor", j_f32(mat.metallic_factor)),
    ("roughnessFactor", j_f32(mat.roughness_factor)),
    ("baseColorTexture", j_v6_tex_ref(mat.base_color_texture)),
    ("metallicRoughnessTexture", j_v6_tex_ref(mat.metallic_roughness_texture)),
    ("normalTexture", j_v6_tex_ref(mat.normal_texture)),
    ("normalScale", j_f32(mat.normal_scale)),
    ("occlusionTexture", j_v6_tex_ref(mat.occlusion_texture)),
    ("occlusionStrength", j_f32(mat.occlusion_strength)),
    ("emissiveFactor", j_v4_vec3(mat.emissive_factor)),
    ("emissiveTexture", j_v6_tex_ref(mat.emissive_texture)),
    ("emissiveStrength", j_f32(mat.emissive_strength)),
    ("alphaMode", j_str(mat.alpha_mode.as_str())),
    ("alphaCutoff", j_f32(mat.alpha_cutoff)),
    ("doubleSided", j_bool(mat.double_sided)),
    ("unlit", j_bool(mat.unlit)),
    ("ior", j_f32(mat.ior)),
    ("hasClearcoat", j_bool(mat.clearcoat is Some(_))),
    ("hasSheen", j_bool(mat.sheen is Some(_))),
    ("hasSpecular", j_bool(mat.specular is Some(_))),
    ("hasTransmission", j_bool(mat.transmission is Some(_))),
    ("hasVolume", j_bool(mat.volume is Some(_))),
    ("clearcoat", clearcoat_json),
    ("sheen", sheen_json),
    ("specular", specular_json),
    ("transmission", transmission_json),
    ("volume", volume_json),
  ])
}

///|
fn serialize_gltf_decoded_payload(asset : @v4g.V6NormalizedAsset) -> String {
  let payload = @v4g.extract_v6_decoded_payload(asset)
  let mut instance_count = 0
  let buffer_views_json : Array[@json.Json] = Array(
    capacity=payload.buffer_views.length(),
  )
  for bv in payload.buffer_views {
    buffer_views_json.push(
      j_obj([
        ("index", j_int(bv.index)),
        ("bufferIndex", j_int(bv.buffer_index)),
        ("byteLength", j_int(bv.byte_length)),
        ("byteStride", j_int(bv.byte_stride)),
        ("wasMeshoptDecoded", j_bool(bv.was_meshopt_decoded)),
        ("dataB64", j_str(encode_base64(bv.data))),
      ]),
    )
  }
  let meshes_json : Array[@json.Json] = Array(
    capacity=payload.meshes.length(),
  )
  for mesh in payload.meshes {
    let prims_json : Array[@json.Json] = Array(
      capacity=mesh.primitives.length(),
    )
    for prim in mesh.primitives {
      let morphs_json : Array[@json.Json] = Array(
        capacity=prim.morph_targets.length(),
      )
      for mt in prim.morph_targets {
        morphs_json.push(
          j_obj([
            (
              "positionDeltasF32B64",
              j_str(encode_base64(mt.position_deltas_f32_le)),
            ),
            (
              "normalDeltasF32B64",
              j_str(encode_base64(mt.normal_deltas_f32_le)),
            ),
            (
              "tangentDeltasF32B64",
              j_str(encode_base64(mt.tangent_deltas_f32_le)),
            ),
          ]),
        )
      }
      prims_json.push(
        j_obj([
          ("vertexCount", j_int(prim.vertex_count)),
          ("indexCount", j_int(prim.index_count)),
          ("triangleCount", j_int(prim.triangle_count)),
          ("isIndexed", j_bool(prim.is_indexed)),
          ("materialIndex", j_int(prim.material_index)),
          ("mode", j_int(prim.mode)),
          ("isSkinned", j_bool(prim.is_skinned)),
          ("boundsMin", j_v4_vec3(prim.bounds_min)),
          ("boundsMax", j_v4_vec3(prim.bounds_max)),
          ("positionsF32B64", j_str(encode_base64(prim.positions_f32_le))),
          ("normalsF32B64", j_str(encode_base64(prim.normals_f32_le))),
          ("tangentsF32B64", j_str(encode_base64(prim.tangents_f32_le))),
          ("uv0F32B64", j_str(encode_base64(prim.uv0_f32_le))),
          ("uv1F32B64", j_str(encode_base64(prim.uv1_f32_le))),
          ("color0F32B64", j_str(encode_base64(prim.color0_f32_le))),
          ("joints0U16B64", j_str(encode_base64(prim.joints0_u16_le))),
          ("weights0F32B64", j_str(encode_base64(prim.weights0_f32_le))),
          ("indicesU32B64", j_str(encode_base64(prim.indices_u32_le))),
          ("morphTargets", j_arr(morphs_json)),
        ]),
      )
    }
    meshes_json.push(
      j_obj([
        ("name", j_str(mesh.name)),
        ("defaultMorphWeights", j_f32_arr(mesh.default_morph_weights)),
        (
          "defaultMorphWeightsF32B64",
          j_str(encode_base64(mesh.default_morph_weights_f32_le)),
        ),
        ("primitives", j_arr(prims_json)),
      ]),
    )
  }
  let nodes_json : Array[@json.Json] = Array(
    capacity=payload.nodes.length(),
  )
  for node in payload.nodes {
    instance_count = instance_count + node.instance_count
    let inst_trs_json : Array[@json.Json] = Array(
      capacity=node.instance_transforms.length(),
    )
    for trs in node.instance_transforms {
      inst_trs_json.push(j_v4_trs(trs))
    }
    nodes_json.push(
      j_obj([
        ("index", j_int(node.index)),
        ("name", j_str(node.name)),
        ("parent", j_int(node.parent)),
        ("children", j_int_arr(node.children)),
        ("mesh", j_int(node.mesh)),
        ("skin", j_int(node.skin)),
        ("light", j_int(node.light)),
        ("hasExplicitMatrix", j_bool(node.has_explicit_matrix)),
        ("trs", j_v4_trs(node.trs)),
        ("matrixF32B64", j_str(encode_base64(node.matrix_f32_le))),
        ("morphWeights", j_f32_arr(node.morph_weights)),
        ("instanceCount", j_int(node.instance_count)),
        ("instanceTransforms", j_arr(inst_trs_json)),
        (
          "instanceMatricesF32B64",
          j_str(encode_base64(node.instance_matrices_f32_le)),
        ),
      ]),
    )
  }
  let skins_json : Array[@json.Json] = Array(
    capacity=payload.skins.length(),
  )
  for skin in payload.skins {
    skins_json.push(
      j_obj([
        ("name", j_str(skin.name)),
        ("skeleton", j_int(skin.skeleton)),
        ("joints", j_int_arr(skin.joints)),
        (
          "inverseBindMatricesF32B64",
          j_str(encode_base64(skin.inverse_bind_matrices_f32_le)),
        ),
      ]),
    )
  }
  let anims_json : Array[@json.Json] = Array(
    capacity=payload.animations.length(),
  )
  for anim in payload.animations {
    let samplers_json : Array[@json.Json] = Array(
      capacity=anim.samplers.length(),
    )
    for smp in anim.samplers {
      samplers_json.push(
        j_obj([
          ("interpolation", j_str(smp.interpolation_str)),
          ("strideFloats", j_int(smp.stride_floats)),
          ("inputTimesF32B64", j_str(encode_base64(smp.input_times_f32_le))),
          (
            "outputValuesF32B64",
            j_str(encode_base64(smp.output_values_f32_le)),
          ),
        ]),
      )
    }
    let channels_json : Array[@json.Json] = Array(
      capacity=anim.channels.length(),
    )
    for ch in anim.channels {
      channels_json.push(
        j_obj([
          ("samplerIndex", j_int(ch.sampler_index)),
          ("targetNode", j_int(ch.target_node)),
          ("path", j_str(ch.path_str)),
        ]),
      )
    }
    anims_json.push(
      j_obj([
        ("clipId", j_str(anim.clip_id)),
        ("gltfIndex", j_int(anim.gltf_index)),
        ("durationSec", j_f32(anim.duration_sec)),
        ("samplerCount", j_int(anim.samplers.length())),
        ("channelCount", j_int(anim.channels.length())),
        ("samplers", j_arr(samplers_json)),
        ("channels", j_arr(channels_json)),
      ]),
    )
  }
  let images_json : Array[@json.Json] = Array(
    capacity=payload.images.length(),
  )
  for img in payload.images {
    images_json.push(
      j_obj([
        ("index", j_int(img.index)),
        ("name", j_str(img.name)),
        ("mimeType", j_str(img.mime_type)),
        ("uri", j_str(img.uri)),
        ("bufferView", j_int(img.buffer_view)),
        ("byteLength", j_int(img.byte_length)),
        ("dataB64", j_str(encode_base64(img.data))),
      ]),
    )
  }
  let mats_json : Array[@json.Json] = Array(
    capacity=asset.materials.length(),
  )
  for mat in asset.materials {
    mats_json.push(serialize_gltf_material_full(mat))
  }
  let textures_json : Array[@json.Json] = Array(
    capacity=asset.textures.length(),
  )
  for tex in asset.textures {
    textures_json.push(
      j_obj([
        ("index", j_int(tex.index)),
        ("name", j_str(tex.name)),
        ("sampler", j_int(tex.sampler)),
        ("baseSource", j_int(tex.base_source)),
        ("webpSource", j_int(tex.webp_source)),
        ("avifSource", j_int(tex.avif_source)),
        ("basisuSource", j_int(tex.basisu_source)),
        ("resolvedSource", j_int(tex.resolved_source)),
        ("resolvedSourceKind", j_str(tex.resolved_source_kind.as_str())),
      ]),
    )
  }
  let samplers_json : Array[@json.Json] = Array(
    capacity=asset.samplers.length(),
  )
  for i = 0; i < asset.samplers.length(); i = i + 1 {
    let smp = asset.samplers[i]
    samplers_json.push(
      j_obj([
        ("index", j_int(i)),
        ("magFilter", j_int(smp.mag_filter)),
        ("minFilter", j_int(smp.min_filter)),
        ("wrapS", j_int(smp.wrap_s)),
        ("wrapT", j_int(smp.wrap_t)),
      ]),
    )
  }
  let lights_json : Array[@json.Json] = Array(
    capacity=asset.lights.length(),
  )
  for lt in asset.lights {
    let range_json = match lt.range {
      Some(r) => j_f32(r)
      None => j_null()
    }
    lights_json.push(
      j_obj([
        ("index", j_int(lt.index)),
        ("name", j_str(lt.name)),
        ("type", j_str(lt.light_type.as_str())),
        ("color", j_v4_vec3(lt.color)),
        ("intensity", j_f32(lt.intensity)),
        ("range", range_json),
        ("innerConeAngle", j_f32(lt.spot_inner_cone_angle)),
        ("outerConeAngle", j_f32(lt.spot_outer_cone_angle)),
      ]),
    )
  }
  j_obj([
    ("ok", j_bool(true)),
    ("canonicalDigest", j_str(payload.canonical_digest)),
    ("artifactDigest", j_str(payload.artifact_digest)),
    ("profileName", j_str(asset.profile_name)),
    ("sceneRevision", j_int(asset.scene_revision)),
    ("extensionsUsed", j_str_arr(asset.extensions_used)),
    ("extensionsRequired", j_str_arr(asset.extensions_required)),
    ("rootNodes", j_int_arr(payload.root_nodes)),
    ("topologicalOrder", j_int_arr(payload.topological_order)),
    ("nodeCount", j_int(payload.nodes.length())),
    ("meshCount", j_int(payload.meshes.length())),
    ("materialCount", j_int(asset.materials.length())),
    ("textureCount", j_int(asset.textures.length())),
    ("imageCount", j_int(payload.images.length())),
    ("samplerCount", j_int(asset.samplers.length())),
    ("animationCount", j_int(payload.animations.length())),
    ("skinCount", j_int(payload.skins.length())),
    ("lightCount", j_int(asset.lights.length())),
    ("instanceCount", j_int(instance_count)),
    ("totalVertices", j_int(asset.total_vertices)),
    ("totalTriangles", j_int(asset.total_triangles)),
    ("bufferViews", j_arr(buffer_views_json)),
    ("meshes", j_arr(meshes_json)),
    ("nodes", j_arr(nodes_json)),
    ("skins", j_arr(skins_json)),
    ("animations", j_arr(anims_json)),
    ("images", j_arr(images_json)),
    ("materials", j_arr(mats_json)),
    ("textures", j_arr(textures_json)),
    ("samplers", j_arr(samplers_json)),
    ("lights", j_arr(lights_json)),
    ("refusal", j_null()),
  ]).stringify()
}

///|
fn serialize_gltf_decoded_payload_refusal(err : @v4g.V4GlbError) -> String {
  let diag = @v4g.classify_refusal(err)
  j_obj([
    ("ok", j_bool(false)),
    ("canonicalDigest", j_str("")),
    ("artifactDigest", j_str("")),
    ("rootNodes", j_arr([])),
    ("topologicalOrder", j_arr([])),
    ("nodeCount", j_int(0)),
    ("meshCount", j_int(0)),
    ("materialCount", j_int(0)),
    ("textureCount", j_int(0)),
    ("imageCount", j_int(0)),
    ("samplerCount", j_int(0)),
    ("animationCount", j_int(0)),
    ("skinCount", j_int(0)),
    ("lightCount", j_int(0)),
    ("instanceCount", j_int(0)),
    ("totalVertices", j_int(0)),
    ("totalTriangles", j_int(0)),
    ("bufferViews", j_arr([])),
    ("meshes", j_arr([])),
    ("nodes", j_arr([])),
    ("skins", j_arr([])),
    ("animations", j_arr([])),
    ("images", j_arr([])),
    ("materials", j_arr([])),
    ("textures", j_arr([])),
    ("samplers", j_arr([])),
    ("lights", j_arr([])),
    ("gpuCallsPermitted", j_int(0)),
    (
      "refusal",
      j_obj([
        ("requirementId", j_str(diag.requirement_id)),
        ("verdict", j_str(diag.verdict.as_str())),
        ("reason", j_str(diag.reason)),
        ("offendingSubject", j_str(diag.offending_subject)),
        ("recoveryAction", j_str(diag.recovery_action)),
        ("error", j_str(repr(err))),
      ]),
    ),
  ]).stringify()
}
