///|
/// Typed Shader Node DAG IR, Static Validator (acyclicity, types, stage legality,
/// texture-unit budget, linear-color hook discipline), Dual WGSL & GLSL ES 3.00
/// Portable Lowering, and CPU Reference Evaluator (`SWB6-038`, `SWB6-039`,
/// `SWB6-040`, `SWB6-041`).

///|
pub const NODE_IR_MAX_LOOP_ITERATIONS : Int = 64

///|
#derive(Eq, Debug)
pub(all) enum ShaderValueType {
  TyFloat
  TyInt
  TyUInt
  TyBool
  TyVec2
  TyVec3
  TyVec4
  TyMat4
  TySampler2D
}

///|
#derive(Eq, Debug)
pub(all) enum ShaderStage {
  VertexStage
  FragmentStage
  ComputeStage
}

///|
#derive(Eq, Debug)
pub(all) enum ShaderSlotHook {
  PositionHook
  BaseColorHook
  RoughnessHook
  NormalHook
  PassOutputHook
}

///|
#derive(Eq, Debug)
pub(all) enum ShaderNodeOp {
  ConstFloat(Double)
  ConstInt(Int)
  ConstBool(Bool)
  ConstVec2(Double, Double)
  ConstVec3(Double, Double, Double)
  ConstVec4(Double, Double, Double, Double)
  /// Column-major 4x4 matrix (16 elements: `m[col * 4 + row]`) matching WGSL & GLSL.
  ConstMat4(Array[Double])
  ParamRef(name~ : String, ty~ : ShaderValueType)
  StageInput(name~ : String, ty~ : ShaderValueType, stage~ : ShaderStage)
  UniformInput(name~ : String, ty~ : ShaderValueType)
  TextureSampler(name~ : String, unit_index~ : Int)
  Add(lhs~ : Int, rhs~ : Int)
  Sub(lhs~ : Int, rhs~ : Int)
  Mul(lhs~ : Int, rhs~ : Int)
  Div(lhs~ : Int, rhs~ : Int)
  Neg(src~ : Int)
  Dot(lhs~ : Int, rhs~ : Int)
  Cross(lhs~ : Int, rhs~ : Int)
  Normalize(src~ : Int)
  Length(src~ : Int)
  Min(lhs~ : Int, rhs~ : Int)
  Max(lhs~ : Int, rhs~ : Int)
  Clamp(val~ : Int, lo~ : Int, hi~ : Int)
  Mix(a~ : Int, b~ : Int, t~ : Int)
  Sin(src~ : Int)
  Cos(src~ : Int)
  Sqrt(src~ : Int)
  Abs(src~ : Int)
  Pow(base~ : Int, exp~ : Int)
  ConstructVec2(x~ : Int, y~ : Int)
  ConstructVec3(x~ : Int, y~ : Int, z~ : Int)
  ConstructVec4(x~ : Int, y~ : Int, z~ : Int, w~ : Int)
  Swizzle(src~ : Int, components~ : String)
  /// Implicit-LOD fragment texture sampling (illegal in vertex/compute stages).
  Sample2D(sampler_node~ : Int, uv_node~ : Int)
  /// Explicit-LOD texture sampling (allowed in vertex or fragment stages).
  Sample2DLod(sampler_node~ : Int, uv_node~ : Int, lod_node~ : Int)
  /// Fragment-only screen-space X derivative (`dFdx` / `dpdx`).
  Dfdx(src~ : Int)
  /// Fragment-only screen-space Y derivative (`dFdy` / `dpdy`).
  Dfdy(src~ : Int)
  /// Linear-to-sRGB display encode (forbidden in material hooks; allowed in `PassOutputHook` only).
  LinearToSrgb(src~ : Int)
  /// sRGB-to-linear decode.
  SrgbToLinear(src~ : Int)
  CompareLt(lhs~ : Int, rhs~ : Int)
  CompareLe(lhs~ : Int, rhs~ : Int)
  CompareGt(lhs~ : Int, rhs~ : Int)
  CompareGe(lhs~ : Int, rhs~ : Int)
  CompareEq(lhs~ : Int, rhs~ : Int)
  SelectBranch(cond~ : Int, then_val~ : Int, else_val~ : Int)
  CallFunction(fn_name~ : String, args~ : Array[Int])
  /// Bounded loop accumulating `iterations` (`1..=64`) steps through `step_fn(acc, iter_f32, extra_arg) -> T`.
  BoundedLoop(
    init_val~ : Int,
    step_fn_name~ : String,
    iterations~ : Int,
    extra_arg~ : Int
  )
}

///|
#derive(Eq, Debug)
pub(all) struct ShaderIrNode {
  id : Int
  op : ShaderNodeOp
  declared_type : ShaderValueType
  stage : ShaderStage
}

///|
#derive(Eq, Debug)
pub(all) struct ShaderIrParam {
  name : String
  ty : ShaderValueType
}

///|
#derive(Eq, Debug)
pub(all) struct ShaderIrFunction {
  name : String
  params : Array[ShaderIrParam]
  return_type : ShaderValueType
  body_nodes : Array[ShaderIrNode]
  return_node_id : Int
}

///|
#derive(Eq, Debug)
pub(all) struct ShaderSlotBinding {
  slot : ShaderSlotHook
  node_id : Int
}

///|
#derive(Eq, Debug)
pub(all) struct ShaderNodeGraph {
  name : String
  functions : Array[ShaderIrFunction]
  nodes : Array[ShaderIrNode]
  hooks : Array[ShaderSlotBinding]
  /// Base fragment texture units already occupied before splicing hook samplers (`SWB6-040`).
  base_fragment_texture_units : Int
}

///|
#derive(Eq, Debug)
pub(all) enum NodeIrError {
  DuplicateNodeId(node_id~ : Int)
  DuplicateFunctionName(fn_name~ : String)
  UnknownNodeReference(node_id~ : Int, referenced_id~ : Int)
  CycleDetected(node_id~ : Int, cycle_path~ : Array[Int])
  TypeMismatch(node_id~ : Int, expected~ : String, actual~ : String)
  IllegalStageDependency(
    node_id~ : Int,
    consumer_stage~ : ShaderStage,
    producer_stage~ : ShaderStage,
    reason~ : String
  )
  EarlySrgbInMaterialHook(node_id~ : Int, slot~ : ShaderSlotHook)
  HookTextureBudgetExceeded(node_id~ : Int, total_units~ : Int, limit~ : Int)
  HookTypeMismatch(
    node_id~ : Int,
    slot~ : ShaderSlotHook,
    expected~ : ShaderValueType,
    actual~ : ShaderValueType
  )
  DuplicateSlotHook(slot~ : ShaderSlotHook)
  InvalidLoopBound(node_id~ : Int, iterations~ : Int, max_iterations~ : Int)
  UnknownFunction(node_id~ : Int, fn_name~ : String)
  FunctionSignatureMismatch(node_id~ : Int, fn_name~ : String, reason~ : String)
  InvalidMat4Constant(node_id~ : Int, length~ : Int)
  InvalidSwizzle(node_id~ : Int, components~ : String)
  NonFiniteConstant(node_id~ : Int)
}

///|
#derive(Eq, Debug)
pub(all) struct ValidatedShaderGraph {
  graph : ShaderNodeGraph
  topo_order : Array[Int]
  fn_topo_orders : Map[String, Array[Int]]
  hook_fragment_units : Int
  total_fragment_units : Int
  ir_digest_sha256 : String
}

///|
#derive(Eq, Debug)
pub(all) struct NodeIrLoweringOptions {
  /// Negative-control fault hook (`SWB6-039`): transpose Mat4 literals on GLSL only
  transpose_mat4_on_webgl2_only : Bool
  /// Negative-control fault hook (`SWB6-041`): invert conditional branch predicates
  flip_branch_predicate : Bool
  /// Negative-control fault hook (`SWB6-041`): drop final loop iteration
  truncate_loop_final_iteration : Bool
}

///|
pub fn default_node_ir_lowering_options() -> NodeIrLoweringOptions {
  {
    transpose_mat4_on_webgl2_only: false,
    flip_branch_predicate: false,
    truncate_loop_final_iteration: false,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct LoweredShaderNodeProgram {
  graph_name : String
  ir_digest_sha256 : String
  wgsl_source : String
  glsl_source : String
  wgsl_sha256 : String
  glsl_sha256 : String
  hook_fragment_units : Int
  total_fragment_units : Int
}

///|
#derive(Eq, Debug)
pub(all) enum ShaderCpuValue {
  CpuFloat(Double)
  CpuInt(Int)
  CpuBool(Bool)
  CpuVec2(Double, Double)
  CpuVec3(Double, Double, Double)
  CpuVec4(Double, Double, Double, Double)
  CpuMat4(Array[Double])
}

///|
fn ty_name(ty : ShaderValueType) -> String {
  match ty {
    TyFloat => "f32"
    TyInt => "i32"
    TyUInt => "u32"
    TyBool => "bool"
    TyVec2 => "vec2<f32>"
    TyVec3 => "vec3<f32>"
    TyVec4 => "vec4<f32>"
    TyMat4 => "mat4x4<f32>"
    TySampler2D => "sampler2d"
  }
}

///|
fn wgsl_type(ty : ShaderValueType) -> String {
  match ty {
    TyFloat => "f32"
    TyInt => "i32"
    TyUInt => "u32"
    TyBool => "bool"
    TyVec2 => "vec2<f32>"
    TyVec3 => "vec3<f32>"
    TyVec4 => "vec4<f32>"
    TyMat4 => "mat4x4<f32>"
    TySampler2D => "texture_2d<f32>"
  }
}

///|
fn glsl_type(ty : ShaderValueType) -> String {
  match ty {
    TyFloat => "float"
    TyInt => "int"
    TyUInt => "uint"
    TyBool => "bool"
    TyVec2 => "vec2"
    TyVec3 => "vec3"
    TyVec4 => "vec4"
    TyMat4 => "mat4"
    TySampler2D => "sampler2D"
  }
}

///|
fn stage_name(s : ShaderStage) -> String {
  match s {
    VertexStage => "vertex"
    FragmentStage => "fragment"
    ComputeStage => "compute"
  }
}

///|
fn slot_hook_spec(slot : ShaderSlotHook) -> (String, ShaderStage, ShaderValueType, Bool) {
  // Returns (name, required_stage, required_type, allow_linear_to_srgb)
  match slot {
    PositionHook => ("position", VertexStage, TyVec3, false)
    BaseColorHook => ("baseColor", FragmentStage, TyVec4, false)
    RoughnessHook => ("roughness", FragmentStage, TyFloat, false)
    NormalHook => ("normal", FragmentStage, TyVec3, false)
    PassOutputHook => ("passOutput", FragmentStage, TyVec4, true)
  }
}

///|
fn is_float_or_vec(ty : ShaderValueType) -> Bool {
  match ty {
    TyFloat | TyVec2 | TyVec3 | TyVec4 => true
    _ => false
  }
}

///|
fn is_numeric_arith(ty : ShaderValueType) -> Bool {
  match ty {
    TyFloat | TyInt | TyUInt | TyVec2 | TyVec3 | TyVec4 => true
    _ => false
  }
}

///|
fn is_vec(ty : ShaderValueType) -> Bool {
  match ty {
    TyVec2 | TyVec3 | TyVec4 => true
    _ => false
  }
}

///|
fn vec_width(ty : ShaderValueType) -> Int {
  match ty {
    TyVec2 => 2
    TyVec3 => 3
    TyVec4 => 4
    _ => 0
  }
}

///|
fn node_dependencies(op : ShaderNodeOp) -> Array[Int] {
  match op {
    ConstFloat(_)
    | ConstInt(_)
    | ConstBool(_)
    | ConstVec2(_, _)
    | ConstVec3(_, _, _)
    | ConstVec4(_, _, _, _)
    | ConstMat4(_)
    | ParamRef(_)
    | StageInput(_)
    | UniformInput(_)
    | TextureSampler(_) => []
    Add(lhs~, rhs~)
    | Sub(lhs~, rhs~)
    | Mul(lhs~, rhs~)
    | Div(lhs~, rhs~)
    | Dot(lhs~, rhs~)
    | Cross(lhs~, rhs~)
    | Min(lhs~, rhs~)
    | Max(lhs~, rhs~)
    | CompareLt(lhs~, rhs~)
    | CompareLe(lhs~, rhs~)
    | CompareGt(lhs~, rhs~)
    | CompareGe(lhs~, rhs~)
    | CompareEq(lhs~, rhs~) => [lhs, rhs]
    Neg(src~)
    | Normalize(src~)
    | Length(src~)
    | Sin(src~)
    | Cos(src~)
    | Sqrt(src~)
    | Abs(src~)
    | Swizzle(src~, ..)
    | Dfdx(src~)
    | Dfdy(src~)
    | LinearToSrgb(src~)
    | SrgbToLinear(src~) => [src]
    Pow(base~, exp~) => [base, exp]
    Clamp(val~, lo~, hi~) => [val, lo, hi]
    Mix(a~, b~, t~) => [a, b, t]
    ConstructVec2(x~, y~) => [x, y]
    ConstructVec3(x~, y~, z~) => [x, y, z]
    ConstructVec4(x~, y~, z~, w~) => [x, y, z, w]
    Sample2D(sampler_node~, uv_node~) => [sampler_node, uv_node]
    Sample2DLod(sampler_node~, uv_node~, lod_node~) =>
      [sampler_node, uv_node, lod_node]
    SelectBranch(cond~, then_val~, else_val~) => [cond, then_val, else_val]
    CallFunction(args~, ..) => args.copy()
    BoundedLoop(init_val~, extra_arg~, ..) => [init_val, extra_arg]
  }
}

///|
fn swizzle_result_type(
  src_ty : ShaderValueType,
  components : String,
) -> ShaderValueType? {
  let w = vec_width(src_ty)
  if w == 0 || components.length() < 1 || components.length() > 4 {
    return None
  }
  for i = 0; i < components.length(); i = i + 1 {
    let c = components[i].to_int()
    let lane = if c == 120 || c == 114 {
      0 // x or r
    } else if c == 121 || c == 103 {
      1 // y or g
    } else if c == 122 || c == 98 {
      2 // z or b
    } else if c == 119 || c == 97 {
      3 // w or a
    } else {
      -1
    }
    if lane < 0 || lane >= w {
      return None
    }
  }
  match components.length() {
    1 => Some(TyFloat)
    2 => Some(TyVec2)
    3 => Some(TyVec3)
    4 => Some(TyVec4)
    _ => None
  }
}

///|
fn stage_code(s : ShaderStage) -> Int {
  match s {
    VertexStage => 0
    FragmentStage => 1
    ComputeStage => 2
  }
}

///|
fn check_stage_edge(
  consumer_id : Int,
  consumer_stage : ShaderStage,
  producer_stage : ShaderStage,
) -> Result[Unit, NodeIrError] {
  if @v6p.shader_stage_dependency_valid(
      stage_code(producer_stage),
      stage_code(consumer_stage),
      0,
    ) {
    Ok(())
  } else {
    Err(
      IllegalStageDependency(
        node_id=consumer_id,
        consumer_stage~,
        producer_stage~,
        reason=stage_name(consumer_stage) +
        " node cannot depend on " +
        stage_name(producer_stage) +
        " expression",
      ),
    )
  }
}

///|
fn validate_dag_nodes(
  nodes : Array[ShaderIrNode],
  fn_map : Map[String, ShaderIrFunction],
  allowed_params : Map[String, ShaderValueType],
  allow_fragment_only_ops : Bool,
) -> Result[(Array[Int], Map[Int, ShaderIrNode]), NodeIrError] {
  let node_map : Map[Int, ShaderIrNode] = Map([])
  for i = 0; i < nodes.length(); i = i + 1 {
    let n = nodes[i]
    if node_map.contains(n.id) {
      return Err(DuplicateNodeId(node_id=n.id))
    }
    node_map[n.id] = n
  }
  // 1. Verify references exist
  for i = 0; i < nodes.length(); i = i + 1 {
    let n = nodes[i]
    let deps = node_dependencies(n.op)
    for j = 0; j < deps.length(); j = j + 1 {
      if !node_map.contains(deps[j]) {
        return Err(UnknownNodeReference(node_id=n.id, referenced_id=deps[j]))
      }
    }
  }
  // 2. 3-color DFS for cycle detection + topological ordering (0=unvisited, 1=visiting, 2=done)
  let color : Map[Int, Int] = Map([])
  let topo : Array[Int] = []
  let stack : Array[Int] = []
  fn dfs(uid : Int) -> Result[Unit, NodeIrError] {
    color[uid] = 1
    stack.push(uid)
    let node = match node_map.get(uid) {
      Some(n) => n
      None => return Err(UnknownNodeReference(node_id=uid, referenced_id=uid))
    }
    let deps = node_dependencies(node.op)
    for k = 0; k < deps.length(); k = k + 1 {
      let dep_id = deps[k]
      let c = match color.get(dep_id) {
        Some(v) => v
        None => 0
      }
      if c == 1 {
        let path : Array[Int] = []
        let mut found = false
        for s = 0; s < stack.length(); s = s + 1 {
          if stack[s] == dep_id {
            found = true
          }
          if found {
            path.push(stack[s])
          }
        }
        path.push(dep_id)
        return Err(CycleDetected(node_id=uid, cycle_path=path))
      }
      if c == 0 {
        match dfs(dep_id) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      }
    }
    let _ = stack.pop()
    color[uid] = 2
    topo.push(uid)
    Ok(())
  }
  for i = 0; i < nodes.length(); i = i + 1 {
    let nid = nodes[i].id
    let c = match color.get(nid) {
      Some(v) => v
      None => 0
    }
    if c == 0 {
      match dfs(nid) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    }
  }
  // 3. Validate types, constants, stage dependencies, function calls, and loop bounds in topo order
  for i = 0; i < topo.length(); i = i + 1 {
    let nid = topo[i]
    let n = node_map.get(nid).unwrap()
    let deps = node_dependencies(n.op)
    for j = 0; j < deps.length(); j = j + 1 {
      let dep = node_map.get(deps[j]).unwrap()
      match check_stage_edge(n.id, n.stage, dep.stage) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    }
    let inferred : ShaderValueType = match n.op {
      ConstFloat(v) => {
        if !double_is_finite(v) {
          return Err(NonFiniteConstant(node_id=n.id))
        }
        TyFloat
      }
      ConstInt(_) => TyInt
      ConstBool(_) => TyBool
      ConstVec2(x, y) => {
        if !(double_is_finite(x) && double_is_finite(y)) {
          return Err(NonFiniteConstant(node_id=n.id))
        }
        TyVec2
      }
      ConstVec3(x, y, z) => {
        if !(double_is_finite(x) && double_is_finite(y) && double_is_finite(z)) {
          return Err(NonFiniteConstant(node_id=n.id))
        }
        TyVec3
      }
      ConstVec4(x, y, z, w) => {
        if !(double_is_finite(x) &&
          double_is_finite(y) &&
          double_is_finite(z) &&
          double_is_finite(w)) {
          return Err(NonFiniteConstant(node_id=n.id))
        }
        TyVec4
      }
      ConstMat4(elems) => {
        if elems.length() != 16 {
          return Err(InvalidMat4Constant(node_id=n.id, length=elems.length()))
        }
        for k = 0; k < 16; k = k + 1 {
          if !double_is_finite(elems[k]) {
            return Err(NonFiniteConstant(node_id=n.id))
          }
        }
        TyMat4
      }
      ParamRef(name~, ty~) => {
        match allowed_params.get(name) {
          Some(pty) =>
            if pty != ty {
              return Err(
                TypeMismatch(
                  node_id=n.id,
                  expected=ty_name(pty),
                  actual=ty_name(ty),
                ),
              )
            }
          None =>
            return Err(
              TypeMismatch(
                node_id=n.id,
                expected="declared parameter",
                actual="unknown param " + name,
              ),
            )
        }
        ty
      }
      StageInput(ty~, stage~, ..) => {
        match check_stage_edge(n.id, n.stage, stage) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
        ty
      }
      UniformInput(ty~, ..) => ty
      TextureSampler(..) => TySampler2D
      Add(lhs~, rhs~) | Sub(lhs~, rhs~) | Div(lhs~, rhs~) => {
        let lt = node_map.get(lhs).unwrap().declared_type
        let rt = node_map.get(rhs).unwrap().declared_type
        if !is_numeric_arith(lt) || lt != rt {
          return Err(
            TypeMismatch(
              node_id=n.id,
              expected=ty_name(lt),
              actual=ty_name(rt),
            ),
          )
        }
        lt
      }
      Mul(lhs~, rhs~) => {
        let lt = node_map.get(lhs).unwrap().declared_type
        let rt = node_map.get(rhs).unwrap().declared_type
        match (lt, rt) {
          (TyMat4, TyVec4) => TyVec4
          (TyMat4, TyMat4) => TyMat4
          (TyFloat, TyVec2) | (TyVec2, TyFloat) => TyVec2
          (TyFloat, TyVec3) | (TyVec3, TyFloat) => TyVec3
          (TyFloat, TyVec4) | (TyVec4, TyFloat) => TyVec4
          _ =>
            if is_numeric_arith(lt) && lt == rt {
              lt
            } else {
              return Err(
                TypeMismatch(
                  node_id=n.id,
                  expected="compatible mul operands",
                  actual=ty_name(lt) + " * " + ty_name(rt),
                ),
              )
            }
        }
      }
      Neg(src~) | Abs(src~) => {
        let st = node_map.get(src).unwrap().declared_type
        if !is_numeric_arith(st) {
          return Err(
            TypeMismatch(node_id=n.id, expected="numeric", actual=ty_name(st)),
          )
        }
        st
      }
      Sin(src~) | Cos(src~) | Sqrt(src~) => {
        let st = node_map.get(src).unwrap().declared_type
        if !is_float_or_vec(st) {
          return Err(
            TypeMismatch(
              node_id=n.id,
              expected="f32 or float vec",
              actual=ty_name(st),
            ),
          )
        }
        st
      }
      Pow(base~, exp~) | Min(lhs=base, rhs=exp) | Max(lhs=base, rhs=exp) => {
        let bt = node_map.get(base).unwrap().declared_type
        let et = node_map.get(exp).unwrap().declared_type
        if !is_float_or_vec(bt) || bt != et {
          return Err(
            TypeMismatch(
              node_id=n.id,
              expected=ty_name(bt),
              actual=ty_name(et),
            ),
          )
        }
        bt
      }
      Dot(lhs~, rhs~) => {
        let lt = node_map.get(lhs).unwrap().declared_type
        let rt = node_map.get(rhs).unwrap().declared_type
        if !is_vec(lt) || lt != rt {
          return Err(
            TypeMismatch(
              node_id=n.id,
              expected="matching float vectors",
              actual=ty_name(lt) + ", " + ty_name(rt),
            ),
          )
        }
        TyFloat
      }
      Cross(lhs~, rhs~) => {
        let lt = node_map.get(lhs).unwrap().declared_type
        let rt = node_map.get(rhs).unwrap().declared_type
        if lt != TyVec3 || rt != TyVec3 {
          return Err(
            TypeMismatch(
              node_id=n.id,
              expected="vec3<f32>, vec3<f32>",
              actual=ty_name(lt) + ", " + ty_name(rt),
            ),
          )
        }
        TyVec3
      }
      Normalize(src~) => {
        let st = node_map.get(src).unwrap().declared_type
        if !is_vec(st) {
          return Err(
            TypeMismatch(
              node_id=n.id,
              expected="float vector",
              actual=ty_name(st),
            ),
          )
        }
        st
      }
      Length(src~) => {
        let st = node_map.get(src).unwrap().declared_type
        if !is_vec(st) {
          return Err(
            TypeMismatch(
              node_id=n.id,
              expected="float vector",
              actual=ty_name(st),
            ),
          )
        }
        TyFloat
      }
      Clamp(val~, lo~, hi~) => {
        let vt = node_map.get(val).unwrap().declared_type
        let lt = node_map.get(lo).unwrap().declared_type
        let ht = node_map.get(hi).unwrap().declared_type
        if !is_float_or_vec(vt) || vt != lt || vt != ht {
          return Err(
            TypeMismatch(
              node_id=n.id,
              expected=ty_name(vt),
              actual=ty_name(lt) + ", " + ty_name(ht),
            ),
          )
        }
        vt
      }
      Mix(a~, b~, t~) => {
        let at = node_map.get(a).unwrap().declared_type
        let bt = node_map.get(b).unwrap().declared_type
        let tt = node_map.get(t).unwrap().declared_type
        if !is_float_or_vec(at) || at != bt || (tt != at && tt != TyFloat) {
          return Err(
            TypeMismatch(
              node_id=n.id,
              expected=ty_name(at) + " with f32 or " + ty_name(at) + " factor",
              actual=ty_name(bt) + " / " + ty_name(tt),
            ),
          )
        }
        at
      }
      ConstructVec2(x~, y~) => {
        if node_map.get(x).unwrap().declared_type != TyFloat ||
          node_map.get(y).unwrap().declared_type != TyFloat {
          return Err(
            TypeMismatch(node_id=n.id, expected="f32, f32", actual="non-f32"),
          )
        }
        TyVec2
      }
      ConstructVec3(x~, y~, z~) => {
        if node_map.get(x).unwrap().declared_type != TyFloat ||
          node_map.get(y).unwrap().declared_type != TyFloat ||
          node_map.get(z).unwrap().declared_type != TyFloat {
          return Err(
            TypeMismatch(
              node_id=n.id,
              expected="f32, f32, f32",
              actual="non-f32",
            ),
          )
        }
        TyVec3
      }
      ConstructVec4(x~, y~, z~, w~) => {
        if node_map.get(x).unwrap().declared_type != TyFloat ||
          node_map.get(y).unwrap().declared_type != TyFloat ||
          node_map.get(z).unwrap().declared_type != TyFloat ||
          node_map.get(w).unwrap().declared_type != TyFloat {
          return Err(
            TypeMismatch(
              node_id=n.id,
              expected="f32, f32, f32, f32",
              actual="non-f32",
            ),
          )
        }
        TyVec4
      }
      Swizzle(src~, components~) => {
        let st = node_map.get(src).unwrap().declared_type
        match swizzle_result_type(st, components) {
          Some(rt) => rt
          None => return Err(InvalidSwizzle(node_id=n.id, components~))
        }
      }
      Sample2D(sampler_node~, uv_node~) => {
        if !allow_fragment_only_ops ||
          !@v6p.shader_stage_dependency_valid(
            stage_code(n.stage),
            stage_code(n.stage),
            1,
          ) {
          return Err(
            IllegalStageDependency(
              node_id=n.id,
              consumer_stage=n.stage,
              producer_stage=FragmentStage,
              reason="implicit-LOD Sample2D is legal only in fragment stage",
            ),
          )
        }
        let st = node_map.get(sampler_node).unwrap().declared_type
        let ut = node_map.get(uv_node).unwrap().declared_type
        if st != TySampler2D || ut != TyVec2 {
          return Err(
            TypeMismatch(
              node_id=n.id,
              expected="sampler2d, vec2<f32>",
              actual=ty_name(st) + ", " + ty_name(ut),
            ),
          )
        }
        TyVec4
      }
      Sample2DLod(sampler_node~, uv_node~, lod_node~) => {
        let st = node_map.get(sampler_node).unwrap().declared_type
        let ut = node_map.get(uv_node).unwrap().declared_type
        let lt = node_map.get(lod_node).unwrap().declared_type
        if st != TySampler2D || ut != TyVec2 || lt != TyFloat {
          return Err(
            TypeMismatch(
              node_id=n.id,
              expected="sampler2d, vec2<f32>, f32",
              actual=ty_name(st) + ", " + ty_name(ut) + ", " + ty_name(lt),
            ),
          )
        }
        TyVec4
      }
      Dfdx(src~) | Dfdy(src~) => {
        // SWB6-038 negative control: fragment screen-space derivatives are strictly illegal outside FragmentStage!
        if !allow_fragment_only_ops ||
          !@v6p.shader_stage_dependency_valid(
            stage_code(n.stage),
            stage_code(n.stage),
            1,
          ) {
          return Err(
            IllegalStageDependency(
              node_id=n.id,
              consumer_stage=n.stage,
              producer_stage=FragmentStage,
              reason="SWB6-038: screen-space derivative dFdx/dFdy is legal only in fragment stage",
            ),
          )
        }
        let st = node_map.get(src).unwrap().declared_type
        if !is_float_or_vec(st) {
          return Err(
            TypeMismatch(
              node_id=n.id,
              expected="f32 or float vec",
              actual=ty_name(st),
            ),
          )
        }
        st
      }
      LinearToSrgb(src~) | SrgbToLinear(src~) => {
        let st = node_map.get(src).unwrap().declared_type
        if st != TyVec3 && st != TyVec4 {
          return Err(
            TypeMismatch(
              node_id=n.id,
              expected="vec3<f32> or vec4<f32>",
              actual=ty_name(st),
            ),
          )
        }
        st
      }
      CompareLt(lhs~, rhs~)
      | CompareLe(lhs~, rhs~)
      | CompareGt(lhs~, rhs~)
      | CompareGe(lhs~, rhs~)
      | CompareEq(lhs~, rhs~) => {
        let lt = node_map.get(lhs).unwrap().declared_type
        let rt = node_map.get(rhs).unwrap().declared_type
        let ok_cmp = match lt {
          TyFloat | TyInt | TyUInt => lt == rt
          _ => false
        }
        if !ok_cmp {
          return Err(
            TypeMismatch(
              node_id=n.id,
              expected="matching scalar operands",
              actual=ty_name(lt) + ", " + ty_name(rt),
            ),
          )
        }
        TyBool
      }
      SelectBranch(cond~, then_val~, else_val~) => {
        let ct = node_map.get(cond).unwrap().declared_type
        let tt = node_map.get(then_val).unwrap().declared_type
        let et = node_map.get(else_val).unwrap().declared_type
        if ct != TyBool {
          return Err(
            TypeMismatch(node_id=n.id, expected="bool", actual=ty_name(ct)),
          )
        }
        if tt != et || tt == TySampler2D {
          return Err(
            TypeMismatch(
              node_id=n.id,
              expected=ty_name(tt),
              actual=ty_name(et),
            ),
          )
        }
        tt
      }
      CallFunction(fn_name~, args~) => {
        let f = match fn_map.get(fn_name) {
          Some(fn_def) => fn_def
          None => return Err(UnknownFunction(node_id=n.id, fn_name~))
        }
        if args.length() != f.params.length() {
          return Err(
            FunctionSignatureMismatch(
              node_id=n.id,
              fn_name~,
              reason="expected " +
              f.params.length().to_string() +
              " args, got " +
              args.length().to_string(),
            ),
          )
        }
        for a = 0; a < args.length(); a = a + 1 {
          let at = node_map.get(args[a]).unwrap().declared_type
          if at != f.params[a].ty {
            return Err(
              FunctionSignatureMismatch(
                node_id=n.id,
                fn_name~,
                reason="arg " +
                a.to_string() +
                " expected " +
                ty_name(f.params[a].ty) +
                ", got " +
                ty_name(at),
              ),
            )
          }
        }
        f.return_type
      }
      BoundedLoop(init_val~, step_fn_name~, iterations~, extra_arg~) => {
        if iterations <= 0 || iterations > NODE_IR_MAX_LOOP_ITERATIONS {
          return Err(
            InvalidLoopBound(
              node_id=n.id,
              iterations~,
              max_iterations=NODE_IR_MAX_LOOP_ITERATIONS,
            ),
          )
        }
        let f = match fn_map.get(step_fn_name) {
          Some(fn_def) => fn_def
          None =>
            return Err(UnknownFunction(node_id=n.id, fn_name=step_fn_name))
        }
        let init_ty = node_map.get(init_val).unwrap().declared_type
        let extra_ty = node_map.get(extra_arg).unwrap().declared_type
        if f.params.length() != 3 ||
          f.params[0].ty != init_ty ||
          f.params[1].ty != TyFloat ||
          f.params[2].ty != extra_ty ||
          f.return_type != init_ty {
          return Err(
            FunctionSignatureMismatch(
              node_id=n.id,
              fn_name=step_fn_name,
              reason="bounded loop step function must have signature (T, f32, E) -> T",
            ),
          )
        }
        init_ty
      }
    }
    if inferred != n.declared_type {
      return Err(
        TypeMismatch(
          node_id=n.id,
          expected=ty_name(inferred),
          actual=ty_name(n.declared_type),
        ),
      )
    }
  }
  Ok((topo, node_map))
}

///|
fn find_reachable_linear_to_srgb(
  root_id : Int,
  node_map : Map[Int, ShaderIrNode],
  fn_map : Map[String, ShaderIrFunction],
) -> Int? {
  let visited : Map[Int, Bool] = Map([])
  let queue : Array[Int] = [root_id]
  while queue.length() > 0 {
    let curr = queue.pop().unwrap()
    if visited.contains(curr) {
      continue
    }
    visited[curr] = true
    match node_map.get(curr) {
      None => ()
      Some(n) => {
        match n.op {
          LinearToSrgb(_) => return Some(n.id)
          CallFunction(fn_name~, ..) | BoundedLoop(step_fn_name=fn_name, ..) =>
            match fn_map.get(fn_name) {
              Some(fn_def) =>
                for k = 0; k < fn_def.body_nodes.length(); k = k + 1 {
                  match fn_def.body_nodes[k].op {
                    LinearToSrgb(_) => return Some(n.id)
                    _ => ()
                  }
                }
              None => ()
            }
          _ => ()
        }
        let deps = node_dependencies(n.op)
        for j = 0; j < deps.length(); j = j + 1 {
          queue.push(deps[j])
        }
      }
    }
  }
  None
}

///|
fn serialize_node_op(sb : StringBuilder, op : ShaderNodeOp) -> Unit {
  match op {
    ConstFloat(v) => sb.write_string("cf(" + v.to_string() + ")")
    ConstInt(v) => sb.write_string("ci(" + v.to_string() + ")")
    ConstBool(v) => sb.write_string("cb(" + v.to_string() + ")")
    ConstVec2(x, y) =>
      sb.write_string("cv2(" + x.to_string() + "," + y.to_string() + ")")
    ConstVec3(x, y, z) =>
      sb.write_string(
        "cv3(" + x.to_string() + "," + y.to_string() + "," + z.to_string() + ")",
      )
    ConstVec4(x, y, z, w) =>
      sb.write_string(
        "cv4(" +
        x.to_string() +
        "," +
        y.to_string() +
        "," +
        z.to_string() +
        "," +
        w.to_string() +
        ")",
      )
    ConstMat4(m) => {
      sb.write_string("cm4(")
      for i = 0; i < m.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        sb.write_string(m[i].to_string())
      }
      sb.write_char(')')
    }
    ParamRef(name~, ty~) =>
      sb.write_string("param(" + name + ":" + ty_name(ty) + ")")
    StageInput(name~, ty~, stage~) =>
      sb.write_string(
        "in(" + name + ":" + ty_name(ty) + "@" + stage_name(stage) + ")",
      )
    UniformInput(name~, ty~) =>
      sb.write_string("uni(" + name + ":" + ty_name(ty) + ")")
    TextureSampler(name~, unit_index~) =>
      sb.write_string("tex(" + name + "@" + unit_index.to_string() + ")")
    Add(lhs~, rhs~) =>
      sb.write_string("add(" + lhs.to_string() + "," + rhs.to_string() + ")")
    Sub(lhs~, rhs~) =>
      sb.write_string("sub(" + lhs.to_string() + "," + rhs.to_string() + ")")
    Mul(lhs~, rhs~) =>
      sb.write_string("mul(" + lhs.to_string() + "," + rhs.to_string() + ")")
    Div(lhs~, rhs~) =>
      sb.write_string("div(" + lhs.to_string() + "," + rhs.to_string() + ")")
    Neg(src~) => sb.write_string("neg(" + src.to_string() + ")")
    Dot(lhs~, rhs~) =>
      sb.write_string("dot(" + lhs.to_string() + "," + rhs.to_string() + ")")
    Cross(lhs~, rhs~) =>
      sb.write_string("cross(" + lhs.to_string() + "," + rhs.to_string() + ")")
    Normalize(src~) => sb.write_string("norm(" + src.to_string() + ")")
    Length(src~) => sb.write_string("len(" + src.to_string() + ")")
    Min(lhs~, rhs~) =>
      sb.write_string("min(" + lhs.to_string() + "," + rhs.to_string() + ")")
    Max(lhs~, rhs~) =>
      sb.write_string("max(" + lhs.to_string() + "," + rhs.to_string() + ")")
    Clamp(val~, lo~, hi~) =>
      sb.write_string(
        "clamp(" +
        val.to_string() +
        "," +
        lo.to_string() +
        "," +
        hi.to_string() +
        ")",
      )
    Mix(a~, b~, t~) =>
      sb.write_string(
        "mix(" + a.to_string() + "," + b.to_string() + "," + t.to_string() + ")",
      )
    Sin(src~) => sb.write_string("sin(" + src.to_string() + ")")
    Cos(src~) => sb.write_string("cos(" + src.to_string() + ")")
    Sqrt(src~) => sb.write_string("sqrt(" + src.to_string() + ")")
    Abs(src~) => sb.write_string("abs(" + src.to_string() + ")")
    Pow(base~, exp~) =>
      sb.write_string("pow(" + base.to_string() + "," + exp.to_string() + ")")
    ConstructVec2(x~, y~) =>
      sb.write_string("v2(" + x.to_string() + "," + y.to_string() + ")")
    ConstructVec3(x~, y~, z~) =>
      sb.write_string(
        "v3(" + x.to_string() + "," + y.to_string() + "," + z.to_string() + ")",
      )
    ConstructVec4(x~, y~, z~, w~) =>
      sb.write_string(
        "v4(" +
        x.to_string() +
        "," +
        y.to_string() +
        "," +
        z.to_string() +
        "," +
        w.to_string() +
        ")",
      )
    Swizzle(src~, components~) =>
      sb.write_string("swiz(" + src.to_string() + "." + components + ")")
    Sample2D(sampler_node~, uv_node~) =>
      sb.write_string(
        "s2d(" + sampler_node.to_string() + "," + uv_node.to_string() + ")",
      )
    Sample2DLod(sampler_node~, uv_node~, lod_node~) =>
      sb.write_string(
        "s2dlod(" +
        sampler_node.to_string() +
        "," +
        uv_node.to_string() +
        "," +
        lod_node.to_string() +
        ")",
      )
    Dfdx(src~) => sb.write_string("dfdx(" + src.to_string() + ")")
    Dfdy(src~) => sb.write_string("dfdy(" + src.to_string() + ")")
    LinearToSrgb(src~) => sb.write_string("l2s(" + src.to_string() + ")")
    SrgbToLinear(src~) => sb.write_string("s2l(" + src.to_string() + ")")
    CompareLt(lhs~, rhs~) =>
      sb.write_string("lt(" + lhs.to_string() + "," + rhs.to_string() + ")")
    CompareLe(lhs~, rhs~) =>
      sb.write_string("le(" + lhs.to_string() + "," + rhs.to_string() + ")")
    CompareGt(lhs~, rhs~) =>
      sb.write_string("gt(" + lhs.to_string() + "," + rhs.to_string() + ")")
    CompareGe(lhs~, rhs~) =>
      sb.write_string("ge(" + lhs.to_string() + "," + rhs.to_string() + ")")
    CompareEq(lhs~, rhs~) =>
      sb.write_string("eq(" + lhs.to_string() + "," + rhs.to_string() + ")")
    SelectBranch(cond~, then_val~, else_val~) =>
      sb.write_string(
        "sel(" +
        cond.to_string() +
        "," +
        then_val.to_string() +
        "," +
        else_val.to_string() +
        ")",
      )
    CallFunction(fn_name~, args~) => {
      sb.write_string("call(" + fn_name + ";")
      for i = 0; i < args.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        sb.write_string(args[i].to_string())
      }
      sb.write_char(')')
    }
    BoundedLoop(init_val~, step_fn_name~, iterations~, extra_arg~) =>
      sb.write_string(
        "loop(" +
        init_val.to_string() +
        "," +
        step_fn_name +
        "," +
        iterations.to_string() +
        "," +
        extra_arg.to_string() +
        ")",
      )
  }
}

///|
/// Computes a deterministic structural SHA-256 digest of a `ShaderNodeGraph` (`SWB6-042`).
pub fn shader_node_graph_structural_digest(graph : ShaderNodeGraph) -> String {
  let sb = StringBuilder()
  sb.write_string("jenevelle-node-ir/1|name=" + graph.name)
  sb.write_string("|base_units=" + graph.base_fragment_texture_units.to_string())
  sb.write_string("|fns=[")
  for i = 0; i < graph.functions.length(); i = i + 1 {
    let f = graph.functions[i]
    sb.write_string(f.name + "(")
    for p = 0; p < f.params.length(); p = p + 1 {
      sb.write_string(f.params[p].name + ":" + ty_name(f.params[p].ty) + ",")
    }
    sb.write_string(")->" + ty_name(f.return_type) + "{")
    for k = 0; k < f.body_nodes.length(); k = k + 1 {
      let bn = f.body_nodes[k]
      sb.write_string(bn.id.to_string() + ":" + ty_name(bn.declared_type) + "=")
      serialize_node_op(sb, bn.op)
      sb.write_char(';')
    }
    sb.write_string("ret=" + f.return_node_id.to_string() + "};")
  }
  sb.write_string("]|nodes=[")
  for i = 0; i < graph.nodes.length(); i = i + 1 {
    let n = graph.nodes[i]
    sb.write_string(
      n.id.to_string() +
      "@" +
      stage_name(n.stage) +
      ":" +
      ty_name(n.declared_type) +
      "=",
    )
    serialize_node_op(sb, n.op)
    sb.write_char(';')
  }
  sb.write_string("]|hooks=[")
  for i = 0; i < graph.hooks.length(); i = i + 1 {
    let (sname, _, _, _) = slot_hook_spec(graph.hooks[i].slot)
    sb.write_string(sname + "->" + graph.hooks[i].node_id.to_string() + ";")
  }
  sb.write_string("]")
  sha256_string_hex(sb.to_string())
}

///|
/// Validates a `ShaderNodeGraph` before any backend lowering (`SWB6-038`, `SWB6-040`, `SWB6-041`):
/// - Acyclic DAG check with node-local cycle diagnostics
/// - Strict value-type checking across every node, swizzle, function call, branch, and bounded loop
/// - Stage-dependency legality (refuses `dFdx`/`dFdy` or fragment nodes wired into vertex stage)
/// - Linear-color hook convention (refuses early `LinearToSrgb` in material hooks)
/// - Fragment texture-unit budget enforcement (`base_fragment_texture_units + hook_units <= limit`)
pub fn validate_shader_node_graph(
  graph : ShaderNodeGraph,
  fragment_unit_limit? : Int = FRAGMENT_MAX_TEXTURES,
) -> Result[ValidatedShaderGraph, NodeIrError] {
  if graph.base_fragment_texture_units < 0 ||
    graph.base_fragment_texture_units > fragment_unit_limit {
    return Err(
      HookTextureBudgetExceeded(
        node_id=-1,
        total_units=graph.base_fragment_texture_units,
        limit=fragment_unit_limit,
      ),
    )
  }
  // 1. Validate helper functions in order (no recursion: each function may call only prior functions)
  let fn_map : Map[String, ShaderIrFunction] = Map([])
  let fn_topo_orders : Map[String, Array[Int]] = Map([])
  for i = 0; i < graph.functions.length(); i = i + 1 {
    let f = graph.functions[i]
    if fn_map.contains(f.name) {
      return Err(DuplicateFunctionName(fn_name=f.name))
    }
    let param_map : Map[String, ShaderValueType] = Map([])
    for p = 0; p < f.params.length(); p = p + 1 {
      param_map[f.params[p].name] = f.params[p].ty
    }
    let (ftopo, fnodes) = match
      validate_dag_nodes(f.body_nodes, fn_map, param_map, false) {
      Ok(res) => res
      Err(e) => return Err(e)
    }
    match fnodes.get(f.return_node_id) {
      None =>
        return Err(
          UnknownNodeReference(
            node_id=f.return_node_id,
            referenced_id=f.return_node_id,
          ),
        )
      Some(ret_node) =>
        if ret_node.declared_type != f.return_type {
          return Err(
            TypeMismatch(
              node_id=ret_node.id,
              expected=ty_name(f.return_type),
              actual=ty_name(ret_node.declared_type),
            ),
          )
        }
    }
    fn_map[f.name] = f
    fn_topo_orders[f.name] = ftopo
  }
  // 2. Validate main graph DAG
  let empty_params : Map[String, ShaderValueType] = Map([])
  let (topo_order, node_map) = match
    validate_dag_nodes(graph.nodes, fn_map, empty_params, true) {
    Ok(res) => res
    Err(e) => return Err(e)
  }
  // 3. Validate texture-unit budget for hook samplers (SWB6-040)
  let seen_frag_units : Map[Int, Bool] = Map([])
  let mut hook_frag_units = 0
  for i = 0; i < topo_order.length(); i = i + 1 {
    let n = node_map.get(topo_order[i]).unwrap()
    match n.op {
      TextureSampler(unit_index~, ..) =>
        if n.stage == FragmentStage {
          if unit_index < 0 || unit_index >= fragment_unit_limit {
            return Err(
              HookTextureBudgetExceeded(
                node_id=n.id,
                total_units=unit_index + 1,
                limit=fragment_unit_limit,
              ),
            )
          }
          if !seen_frag_units.contains(unit_index) {
            seen_frag_units[unit_index] = true
            hook_frag_units = hook_frag_units + 1
            let total = graph.base_fragment_texture_units + hook_frag_units
            if total > fragment_unit_limit {
              return Err(
                HookTextureBudgetExceeded(
                  node_id=n.id,
                  total_units=total,
                  limit=fragment_unit_limit,
                ),
              )
            }
          }
        }
      _ => ()
    }
  }
  // 4. Validate slot hooks: uniqueness, type match, stage legality, linear-color discipline
  let seen_slots : Array[ShaderSlotHook] = []
  for i = 0; i < graph.hooks.length(); i = i + 1 {
    let h = graph.hooks[i]
    for j = 0; j < seen_slots.length(); j = j + 1 {
      if seen_slots[j] == h.slot {
        return Err(DuplicateSlotHook(slot=h.slot))
      }
    }
    seen_slots.push(h.slot)
    let target = match node_map.get(h.node_id) {
      Some(n) => n
      None =>
        return Err(
          UnknownNodeReference(node_id=h.node_id, referenced_id=h.node_id),
        )
    }
    let (_, req_stage, req_ty, allow_srgb) = slot_hook_spec(h.slot)
    if !@v6p.shader_stage_dependency_valid(
        stage_code(target.stage),
        stage_code(req_stage),
        0,
      ) {
      return Err(
        IllegalStageDependency(
          node_id=target.id,
          consumer_stage=req_stage,
          producer_stage=target.stage,
          reason=stage_name(req_stage) +
          " node cannot depend on " +
          stage_name(target.stage) +
          " expression",
        ),
      )
    }
    if target.declared_type != req_ty {
      return Err(
        HookTypeMismatch(
          node_id=target.id,
          slot=h.slot,
          expected=req_ty,
          actual=target.declared_type,
        ),
      )
    }
    if !allow_srgb {
      match find_reachable_linear_to_srgb(target.id, node_map, fn_map) {
        Some(offending_id) =>
          return Err(
            EarlySrgbInMaterialHook(node_id=offending_id, slot=h.slot),
          )
        None => ()
      }
    }
  }
  Ok({
    graph,
    topo_order,
    fn_topo_orders,
    hook_fragment_units: hook_frag_units,
    total_fragment_units: graph.base_fragment_texture_units + hook_frag_units,
    ir_digest_sha256: shader_node_graph_structural_digest(graph),
  })
}

///|
fn fmt_f32(v : Double) -> String {
  let s = v.to_string()
  if s.contains(".") || s.contains("e") || s.contains("E") {
    s
  } else {
    s + ".0"
  }
}

///|
fn var_name(id : Int) -> String {
  "n_" + id.to_string()
}

///|
fn emit_wgsl_node_stmt(
  sb : StringBuilder,
  n : ShaderIrNode,
  node_map : Map[Int, ShaderIrNode],
  options : NodeIrLoweringOptions,
) -> Unit {
  let vn = var_name(n.id)
  match n.op {
    TextureSampler(..) => ()
    SelectBranch(cond~, then_val~, else_val~) => {
      sb.write_string("  var " + vn + " : " + wgsl_type(n.declared_type) + ";\n")
      let cond_expr = if options.flip_branch_predicate {
        "!(" + var_name(cond) + ")"
      } else {
        var_name(cond)
      }
      sb.write_string("  if (" + cond_expr + ") {\n")
      sb.write_string("    " + vn + " = " + var_name(then_val) + ";\n")
      sb.write_string("  } else {\n")
      sb.write_string("    " + vn + " = " + var_name(else_val) + ";\n  }\n")
    }
    BoundedLoop(init_val~, step_fn_name~, iterations~, extra_arg~) => {
      let bound = if options.truncate_loop_final_iteration && iterations > 1 {
        iterations - 1
      } else {
        iterations
      }
      sb.write_string("  var " + vn + " : " + wgsl_type(n.declared_type) + " = " + var_name(init_val) + ";\n")
      sb.write_string("  for (var li_" + n.id.to_string() + " : i32 = 0; li_" + n.id.to_string() + " < " + bound.to_string() + "; li_" + n.id.to_string() + " = li_" + n.id.to_string() + " + 1) {\n")
      sb.write_string("    " + vn + " = fn_" + step_fn_name + "(" + vn + ", f32(li_" + n.id.to_string() + "), " + var_name(extra_arg) + ");\n  }\n")
    }
    _ => {
      sb.write_string("  let " + vn + " : " + wgsl_type(n.declared_type) + " = ")
      match n.op {
        ConstFloat(v) => sb.write_string(fmt_f32(v))
        ConstInt(v) => sb.write_string(v.to_string() + "i")
        ConstBool(v) => sb.write_string(if v { "true" } else { "false" })
        ConstVec2(x, y) =>
          sb.write_string("vec2<f32>(" + fmt_f32(x) + ", " + fmt_f32(y) + ")")
        ConstVec3(x, y, z) =>
          sb.write_string(
            "vec3<f32>(" + fmt_f32(x) + ", " + fmt_f32(y) + ", " + fmt_f32(z) + ")",
          )
        ConstVec4(x, y, z, w) =>
          sb.write_string(
            "vec4<f32>(" +
            fmt_f32(x) +
            ", " +
            fmt_f32(y) +
            ", " +
            fmt_f32(z) +
            ", " +
            fmt_f32(w) +
            ")",
          )
        ConstMat4(m) => {
          sb.write_string("mat4x4<f32>(")
          for col = 0; col < 4; col = col + 1 {
            if col > 0 {
              sb.write_string(", ")
            }
            let b = col * 4
            sb.write_string(
              "vec4<f32>(" +
              fmt_f32(m[b]) +
              ", " +
              fmt_f32(m[b + 1]) +
              ", " +
              fmt_f32(m[b + 2]) +
              ", " +
              fmt_f32(m[b + 3]) +
              ")",
            )
          }
          sb.write_string(")")
        }
        ParamRef(name~, ..) => sb.write_string("p_" + name)
        StageInput(name~, ..) => sb.write_string("in_" + name)
        UniformInput(name~, ..) => sb.write_string("u_ir." + name)
        Add(lhs~, rhs~) =>
          sb.write_string("(" + var_name(lhs) + " + " + var_name(rhs) + ")")
        Sub(lhs~, rhs~) =>
          sb.write_string("(" + var_name(lhs) + " - " + var_name(rhs) + ")")
        Mul(lhs~, rhs~) =>
          sb.write_string("(" + var_name(lhs) + " * " + var_name(rhs) + ")")
        Div(lhs~, rhs~) =>
          sb.write_string("(" + var_name(lhs) + " / " + var_name(rhs) + ")")
        Neg(src~) => sb.write_string("(-" + var_name(src) + ")")
        Dot(lhs~, rhs~) =>
          sb.write_string("dot(" + var_name(lhs) + ", " + var_name(rhs) + ")")
        Cross(lhs~, rhs~) =>
          sb.write_string("cross(" + var_name(lhs) + ", " + var_name(rhs) + ")")
        Normalize(src~) => sb.write_string("normalize(" + var_name(src) + ")")
        Length(src~) => sb.write_string("length(" + var_name(src) + ")")
        Min(lhs~, rhs~) =>
          sb.write_string("min(" + var_name(lhs) + ", " + var_name(rhs) + ")")
        Max(lhs~, rhs~) =>
          sb.write_string("max(" + var_name(lhs) + ", " + var_name(rhs) + ")")
        Clamp(val~, lo~, hi~) =>
          sb.write_string(
            "clamp(" +
            var_name(val) +
            ", " +
            var_name(lo) +
            ", " +
            var_name(hi) +
            ")",
          )
        Mix(a~, b~, t~) =>
          sb.write_string(
            "mix(" + var_name(a) + ", " + var_name(b) + ", " + var_name(t) + ")",
          )
        Sin(src~) => sb.write_string("sin(" + var_name(src) + ")")
        Cos(src~) => sb.write_string("cos(" + var_name(src) + ")")
        Sqrt(src~) => sb.write_string("sqrt(" + var_name(src) + ")")
        Abs(src~) => sb.write_string("abs(" + var_name(src) + ")")
        Pow(base~, exp~) =>
          sb.write_string("pow(" + var_name(base) + ", " + var_name(exp) + ")")
        ConstructVec2(x~, y~) =>
          sb.write_string(
            "vec2<f32>(" + var_name(x) + ", " + var_name(y) + ")",
          )
        ConstructVec3(x~, y~, z~) =>
          sb.write_string(
            "vec3<f32>(" +
            var_name(x) +
            ", " +
            var_name(y) +
            ", " +
            var_name(z) +
            ")",
          )
        ConstructVec4(x~, y~, z~, w~) =>
          sb.write_string(
            "vec4<f32>(" +
            var_name(x) +
            ", " +
            var_name(y) +
            ", " +
            var_name(z) +
            ", " +
            var_name(w) +
            ")",
          )
        Swizzle(src~, components~) =>
          sb.write_string(var_name(src) + "." + components)
        Sample2D(sampler_node~, uv_node~) => {
          let sn = match node_map.get(sampler_node).unwrap().op {
            TextureSampler(name~, ..) => name
            _ => "tex"
          }
          sb.write_string(
            "textureSample(t_ir_" + sn + ", s_ir_" + sn + ", " + var_name(uv_node) + ")",
          )
        }
        Sample2DLod(sampler_node~, uv_node~, lod_node~) => {
          let sn = match node_map.get(sampler_node).unwrap().op {
            TextureSampler(name~, ..) => name
            _ => "tex"
          }
          sb.write_string(
            "textureSampleLevel(t_ir_" +
            sn +
            ", s_ir_" +
            sn +
            ", " +
            var_name(uv_node) +
            ", " +
            var_name(lod_node) +
            ")",
          )
        }
        Dfdx(src~) => sb.write_string("dpdx(" + var_name(src) + ")")
        Dfdy(src~) => sb.write_string("dpdy(" + var_name(src) + ")")
        LinearToSrgb(src~) =>
          if n.declared_type == TyVec4 {
            sb.write_string(
              "vec4<f32>(ir_linear_to_srgb(" +
              var_name(src) +
              ".rgb), " +
              var_name(src) +
              ".a)",
            )
          } else {
            sb.write_string("ir_linear_to_srgb(" + var_name(src) + ")")
          }
        SrgbToLinear(src~) =>
          if n.declared_type == TyVec4 {
            sb.write_string(
              "vec4<f32>(ir_srgb_to_linear(" +
              var_name(src) +
              ".rgb), " +
              var_name(src) +
              ".a)",
            )
          } else {
            sb.write_string("ir_srgb_to_linear(" + var_name(src) + ")")
          }
        CompareLt(lhs~, rhs~) =>
          sb.write_string("(" + var_name(lhs) + " < " + var_name(rhs) + ")")
        CompareLe(lhs~, rhs~) =>
          sb.write_string("(" + var_name(lhs) + " <= " + var_name(rhs) + ")")
        CompareGt(lhs~, rhs~) =>
          sb.write_string("(" + var_name(lhs) + " > " + var_name(rhs) + ")")
        CompareGe(lhs~, rhs~) =>
          sb.write_string("(" + var_name(lhs) + " >= " + var_name(rhs) + ")")
        CompareEq(lhs~, rhs~) =>
          sb.write_string("(" + var_name(lhs) + " == " + var_name(rhs) + ")")
        CallFunction(fn_name~, args~) => {
          sb.write_string("fn_" + fn_name + "(")
          for a = 0; a < args.length(); a = a + 1 {
            if a > 0 {
              sb.write_string(", ")
            }
            sb.write_string(var_name(args[a]))
          }
          sb.write_string(")")
        }
        _ => ()
      }
      sb.write_string(";\n")
    }
  }
}

///|
fn emit_glsl_node_stmt(
  sb : StringBuilder,
  n : ShaderIrNode,
  node_map : Map[Int, ShaderIrNode],
  options : NodeIrLoweringOptions,
) -> Unit {
  let vn = var_name(n.id)
  match n.op {
    TextureSampler(..) => ()
    SelectBranch(cond~, then_val~, else_val~) => {
      sb.write_string("  " + glsl_type(n.declared_type) + " " + vn + ";\n")
      let cond_expr = if options.flip_branch_predicate {
        "!(" + var_name(cond) + ")"
      } else {
        var_name(cond)
      }
      sb.write_string("  if (" + cond_expr + ") {\n")
      sb.write_string("    " + vn + " = " + var_name(then_val) + ";\n")
      sb.write_string("  } else {\n")
      sb.write_string("    " + vn + " = " + var_name(else_val) + ";\n  }\n")
    }
    BoundedLoop(init_val~, step_fn_name~, iterations~, extra_arg~) => {
      let bound = if options.truncate_loop_final_iteration && iterations > 1 {
        iterations - 1
      } else {
        iterations
      }
      sb.write_string(
        "  " + glsl_type(n.declared_type) + " " + vn + " = " + var_name(init_val) + ";\n",
      )
      sb.write_string(
        "  for (int li_" +
        n.id.to_string() +
        " = 0; li_" +
        n.id.to_string() +
        " < " +
        bound.to_string() +
        "; li_" +
        n.id.to_string() +
        "++) {\n",
      )
      sb.write_string(
        "    " +
        vn +
        " = fn_" +
        step_fn_name +
        "(" +
        vn +
        ", float(li_" +
        n.id.to_string() +
        "), " +
        var_name(extra_arg) +
        ");\n  }\n",
      )
    }
    _ => {
      sb.write_string("  " + glsl_type(n.declared_type) + " " + vn + " = ")
      match n.op {
        ConstFloat(v) => sb.write_string(fmt_f32(v))
        ConstInt(v) => sb.write_string(v.to_string())
        ConstBool(v) => sb.write_string(if v { "true" } else { "false" })
        ConstVec2(x, y) =>
          sb.write_string("vec2(" + fmt_f32(x) + ", " + fmt_f32(y) + ")")
        ConstVec3(x, y, z) =>
          sb.write_string(
            "vec3(" + fmt_f32(x) + ", " + fmt_f32(y) + ", " + fmt_f32(z) + ")",
          )
        ConstVec4(x, y, z, w) =>
          sb.write_string(
            "vec4(" +
            fmt_f32(x) +
            ", " +
            fmt_f32(y) +
            ", " +
            fmt_f32(z) +
            ", " +
            fmt_f32(w) +
            ")",
          )
        ConstMat4(m) => {
          sb.write_string("mat4(")
          for col = 0; col < 4; col = col + 1 {
            if col > 0 {
              sb.write_string(", ")
            }
            if options.transpose_mat4_on_webgl2_only {
              // SWB6-039 negative control: transpose matrix on WebGL2 only
              sb.write_string(
                "vec4(" +
                fmt_f32(m[col]) +
                ", " +
                fmt_f32(m[4 + col]) +
                ", " +
                fmt_f32(m[8 + col]) +
                ", " +
                fmt_f32(m[12 + col]) +
                ")",
              )
            } else {
              let b = col * 4
              sb.write_string(
                "vec4(" +
                fmt_f32(m[b]) +
                ", " +
                fmt_f32(m[b + 1]) +
                ", " +
                fmt_f32(m[b + 2]) +
                ", " +
                fmt_f32(m[b + 3]) +
                ")",
              )
            }
          }
          sb.write_string(")")
        }
        ParamRef(name~, ..) => sb.write_string("p_" + name)
        StageInput(name~, ..) => sb.write_string("in_" + name)
        UniformInput(name~, ..) => sb.write_string("u_ir." + name)
        Add(lhs~, rhs~) =>
          sb.write_string("(" + var_name(lhs) + " + " + var_name(rhs) + ")")
        Sub(lhs~, rhs~) =>
          sb.write_string("(" + var_name(lhs) + " - " + var_name(rhs) + ")")
        Mul(lhs~, rhs~) =>
          sb.write_string("(" + var_name(lhs) + " * " + var_name(rhs) + ")")
        Div(lhs~, rhs~) =>
          sb.write_string("(" + var_name(lhs) + " / " + var_name(rhs) + ")")
        Neg(src~) => sb.write_string("(-" + var_name(src) + ")")
        Dot(lhs~, rhs~) =>
          sb.write_string("dot(" + var_name(lhs) + ", " + var_name(rhs) + ")")
        Cross(lhs~, rhs~) =>
          sb.write_string("cross(" + var_name(lhs) + ", " + var_name(rhs) + ")")
        Normalize(src~) => sb.write_string("normalize(" + var_name(src) + ")")
        Length(src~) => sb.write_string("length(" + var_name(src) + ")")
        Min(lhs~, rhs~) =>
          sb.write_string("min(" + var_name(lhs) + ", " + var_name(rhs) + ")")
        Max(lhs~, rhs~) =>
          sb.write_string("max(" + var_name(lhs) + ", " + var_name(rhs) + ")")
        Clamp(val~, lo~, hi~) =>
          sb.write_string(
            "clamp(" +
            var_name(val) +
            ", " +
            var_name(lo) +
            ", " +
            var_name(hi) +
            ")",
          )
        Mix(a~, b~, t~) =>
          sb.write_string(
            "mix(" + var_name(a) + ", " + var_name(b) + ", " + var_name(t) + ")",
          )
        Sin(src~) => sb.write_string("sin(" + var_name(src) + ")")
        Cos(src~) => sb.write_string("cos(" + var_name(src) + ")")
        Sqrt(src~) => sb.write_string("sqrt(" + var_name(src) + ")")
        Abs(src~) => sb.write_string("abs(" + var_name(src) + ")")
        Pow(base~, exp~) =>
          sb.write_string("pow(" + var_name(base) + ", " + var_name(exp) + ")")
        ConstructVec2(x~, y~) =>
          sb.write_string("vec2(" + var_name(x) + ", " + var_name(y) + ")")
        ConstructVec3(x~, y~, z~) =>
          sb.write_string(
            "vec3(" + var_name(x) + ", " + var_name(y) + ", " + var_name(z) + ")",
          )
        ConstructVec4(x~, y~, z~, w~) =>
          sb.write_string(
            "vec4(" +
            var_name(x) +
            ", " +
            var_name(y) +
            ", " +
            var_name(z) +
            ", " +
            var_name(w) +
            ")",
          )
        Swizzle(src~, components~) =>
          sb.write_string(var_name(src) + "." + components)
        Sample2D(sampler_node~, uv_node~) => {
          let sn = match node_map.get(sampler_node).unwrap().op {
            TextureSampler(name~, ..) => name
            _ => "tex"
          }
          sb.write_string("texture(u_ir_" + sn + ", " + var_name(uv_node) + ")")
        }
        Sample2DLod(sampler_node~, uv_node~, lod_node~) => {
          let sn = match node_map.get(sampler_node).unwrap().op {
            TextureSampler(name~, ..) => name
            _ => "tex"
          }
          sb.write_string(
            "textureLod(u_ir_" +
            sn +
            ", " +
            var_name(uv_node) +
            ", " +
            var_name(lod_node) +
            ")",
          )
        }
        Dfdx(src~) => sb.write_string("dFdx(" + var_name(src) + ")")
        Dfdy(src~) => sb.write_string("dFdy(" + var_name(src) + ")")
        LinearToSrgb(src~) =>
          if n.declared_type == TyVec4 {
            sb.write_string(
              "vec4(ir_linear_to_srgb(" +
              var_name(src) +
              ".rgb), " +
              var_name(src) +
              ".a)",
            )
          } else {
            sb.write_string("ir_linear_to_srgb(" + var_name(src) + ")")
          }
        SrgbToLinear(src~) =>
          if n.declared_type == TyVec4 {
            sb.write_string(
              "vec4(ir_srgb_to_linear(" +
              var_name(src) +
              ".rgb), " +
              var_name(src) +
              ".a)",
            )
          } else {
            sb.write_string("ir_srgb_to_linear(" + var_name(src) + ")")
          }
        CompareLt(lhs~, rhs~) =>
          sb.write_string("(" + var_name(lhs) + " < " + var_name(rhs) + ")")
        CompareLe(lhs~, rhs~) =>
          sb.write_string("(" + var_name(lhs) + " <= " + var_name(rhs) + ")")
        CompareGt(lhs~, rhs~) =>
          sb.write_string("(" + var_name(lhs) + " > " + var_name(rhs) + ")")
        CompareGe(lhs~, rhs~) =>
          sb.write_string("(" + var_name(lhs) + " >= " + var_name(rhs) + ")")
        CompareEq(lhs~, rhs~) =>
          sb.write_string("(" + var_name(lhs) + " == " + var_name(rhs) + ")")
        CallFunction(fn_name~, args~) => {
          sb.write_string("fn_" + fn_name + "(")
          for a = 0; a < args.length(); a = a + 1 {
            if a > 0 {
              sb.write_string(", ")
            }
            sb.write_string(var_name(args[a]))
          }
          sb.write_string(")")
        }
        _ => ()
      }
      sb.write_string(";\n")
    }
  }
}

///|
fn collect_reachable_topo(
  root_id : Int,
  topo_order : Array[Int],
  node_map : Map[Int, ShaderIrNode],
) -> Array[Int] {
  let needed : Map[Int, Bool] = Map([])
  let queue : Array[Int] = [root_id]
  while queue.length() > 0 {
    let curr = queue.pop().unwrap()
    if needed.contains(curr) {
      continue
    }
    needed[curr] = true
    match node_map.get(curr) {
      Some(n) => {
        let deps = node_dependencies(n.op)
        for j = 0; j < deps.length(); j = j + 1 {
          queue.push(deps[j])
        }
      }
      None => ()
    }
  }
  let ordered : Array[Int] = []
  for i = 0; i < topo_order.length(); i = i + 1 {
    if needed.contains(topo_order[i]) {
      ordered.push(topo_order[i])
    }
  }
  ordered
}

///|
/// Lowers a `ShaderNodeGraph` into matched portable WGSL and GLSL ES 3.00 source code
/// with identical column-major matrix/vector semantics, typed helper functions,
/// conditional branches, bounded loops, and spliced material/post slot hooks
/// (`SWB6-038..041`). Refuses invalid graphs BEFORE emitting any backend source.
pub fn lower_shader_node_graph(
  graph : ShaderNodeGraph,
  fragment_unit_limit? : Int = FRAGMENT_MAX_TEXTURES,
  options? : NodeIrLoweringOptions = default_node_ir_lowering_options(),
) -> Result[LoweredShaderNodeProgram, NodeIrError] {
  let validated = match
    validate_shader_node_graph(graph, fragment_unit_limit~) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let node_map : Map[Int, ShaderIrNode] = Map([])
  for i = 0; i < graph.nodes.length(); i = i + 1 {
    node_map[graph.nodes[i].id] = graph.nodes[i]
  }
  // Collect unique uniforms and samplers
  let uniforms : Array[(String, ShaderValueType)] = []
  let seen_uni : Map[String, Bool] = Map([])
  let samplers : Array[(String, Int)] = []
  let seen_samp : Map[String, Bool] = Map([])
  for i = 0; i < validated.topo_order.length(); i = i + 1 {
    let n = node_map.get(validated.topo_order[i]).unwrap()
    match n.op {
      UniformInput(name~, ty~) =>
        if !seen_uni.contains(name) {
          seen_uni[name] = true
          uniforms.push((name, ty))
        }
      TextureSampler(name~, unit_index~) =>
        if !seen_samp.contains(name) {
          seen_samp[name] = true
          samplers.push((name, unit_index))
        }
      _ => ()
    }
  }
  // === Emit WGSL ===
  let wg = StringBuilder()
  wg.write_string("// Jenevelle Node IR WGSL Lowering: " + graph.name + "\n")
  wg.write_string("// IR SHA-256: " + validated.ir_digest_sha256 + "\n")
  if uniforms.length() > 0 {
    wg.write_string("struct NodeIrUniforms {\n")
    for i = 0; i < uniforms.length(); i = i + 1 {
      let (un, ut) = uniforms[i]
      wg.write_string("  " + un + " : " + wgsl_type(ut) + ",\n")
    }
    wg.write_string("};\n@group(3) @binding(0) var<uniform> u_ir : NodeIrUniforms;\n\n")
  }
  for i = 0; i < samplers.length(); i = i + 1 {
    let (sn, unit) = samplers[i]
    let tb = 2 + unit * 2
    let sb_i = 3 + unit * 2
    wg.write_string(
      "@group(1) @binding(" + tb.to_string() + ") var t_ir_" + sn + " : texture_2d<f32>;\n",
    )
    wg.write_string(
      "@group(1) @binding(" + sb_i.to_string() + ") var s_ir_" + sn + " : sampler;\n",
    )
  }
  wg.write_string("\nfn ir_linear_to_srgb(c : vec3<f32>) -> vec3<f32> {\n")
  wg.write_string("  let cl = max(c, vec3<f32>(0.0));\n")
  wg.write_string("  let lo = cl * 12.92;\n")
  wg.write_string("  let hi = 1.055 * pow(cl, vec3<f32>(1.0 / 2.4)) - vec3<f32>(0.055);\n")
  wg.write_string("  return select(hi, lo, cl <= vec3<f32>(0.0031308));\n}\n\n")
  wg.write_string("fn ir_srgb_to_linear(c : vec3<f32>) -> vec3<f32> {\n")
  wg.write_string("  let cl = max(c, vec3<f32>(0.0));\n")
  wg.write_string("  let lo = cl / 12.92;\n")
  wg.write_string("  let hi = pow((cl + vec3<f32>(0.055)) / 1.055, vec3<f32>(2.4));\n")
  wg.write_string("  return select(hi, lo, cl <= vec3<f32>(0.04045));\n}\n\n")
  for fi = 0; fi < graph.functions.length(); fi = fi + 1 {
    let f = graph.functions[fi]
    let fnode_map : Map[Int, ShaderIrNode] = Map([])
    for k = 0; k < f.body_nodes.length(); k = k + 1 {
      fnode_map[f.body_nodes[k].id] = f.body_nodes[k]
    }
    wg.write_string("fn fn_" + f.name + "(")
    for p = 0; p < f.params.length(); p = p + 1 {
      if p > 0 {
        wg.write_string(", ")
      }
      wg.write_string("p_" + f.params[p].name + " : " + wgsl_type(f.params[p].ty))
    }
    wg.write_string(") -> " + wgsl_type(f.return_type) + " {\n")
    let ftopo = validated.fn_topo_orders.get(f.name).unwrap()
    for k = 0; k < ftopo.length(); k = k + 1 {
      emit_wgsl_node_stmt(wg, fnode_map.get(ftopo[k]).unwrap(), fnode_map, options)
    }
    wg.write_string("  return " + var_name(f.return_node_id) + ";\n}\n\n")
  }
  for hi = 0; hi < graph.hooks.length(); hi = hi + 1 {
    let h = graph.hooks[hi]
    let (hname, hstage, hty, _) = slot_hook_spec(h.slot)
    let sub_topo = collect_reachable_topo(
      h.node_id,
      validated.topo_order,
      node_map,
    )
    let stage_ins : Array[(String, ShaderValueType)] = []
    let seen_in : Map[String, Bool] = Map([])
    for k = 0; k < sub_topo.length(); k = k + 1 {
      match node_map.get(sub_topo[k]).unwrap().op {
        StageInput(name~, ty~, ..) =>
          if !seen_in.contains(name) {
            seen_in[name] = true
            stage_ins.push((name, ty))
          }
        _ => ()
      }
    }
    wg.write_string("// @slot_hook " + hname + " @stage " + stage_name(hstage) + "\n")
    wg.write_string("fn hook_" + hname + "(")
    for p = 0; p < stage_ins.length(); p = p + 1 {
      if p > 0 {
        wg.write_string(", ")
      }
      let (in_n, in_t) = stage_ins[p]
      wg.write_string("in_" + in_n + " : " + wgsl_type(in_t))
    }
    wg.write_string(") -> " + wgsl_type(hty) + " {\n")
    for k = 0; k < sub_topo.length(); k = k + 1 {
      emit_wgsl_node_stmt(wg, node_map.get(sub_topo[k]).unwrap(), node_map, options)
    }
    wg.write_string("  return " + var_name(h.node_id) + ";\n}\n\n")
  }
  // === Emit GLSL ES 3.00 ===
  let gl = StringBuilder()
  gl.write_string("#version 300 es\nprecision highp float;\nprecision highp int;\n")
  gl.write_string("// Jenevelle Node IR GLSL ES 3.00 Lowering: " + graph.name + "\n")
  gl.write_string("// IR SHA-256: " + validated.ir_digest_sha256 + "\n")
  if uniforms.length() > 0 {
    gl.write_string("// @glsl_ubo_point 8\nlayout(std140) uniform NodeIrUniforms {\n")
    for i = 0; i < uniforms.length(); i = i + 1 {
      let (un, ut) = uniforms[i]
      gl.write_string("  " + glsl_type(ut) + " " + un + ";\n")
    }
    gl.write_string("} u_ir;\n\n")
  }
  for i = 0; i < samplers.length(); i = i + 1 {
    let (sn, unit) = samplers[i]
    gl.write_string("// @glsl_unit " + unit.to_string() + "\n")
    gl.write_string("uniform sampler2D u_ir_" + sn + ";\n")
  }
  gl.write_string("\nvec3 ir_linear_to_srgb(vec3 c) {\n")
  gl.write_string("  vec3 cl = max(c, vec3(0.0));\n")
  gl.write_string("  vec3 lo = cl * 12.92;\n")
  gl.write_string("  vec3 hi = 1.055 * pow(cl, vec3(1.0 / 2.4)) - vec3(0.055);\n")
  gl.write_string("  return mix(hi, lo, step(cl, vec3(0.0031308)));\n}\n\n")
  gl.write_string("vec3 ir_srgb_to_linear(vec3 c) {\n")
  gl.write_string("  vec3 cl = max(c, vec3(0.0));\n")
  gl.write_string("  vec3 lo = cl / 12.92;\n")
  gl.write_string("  vec3 hi = pow((cl + vec3(0.055)) / 1.055, vec3(2.4));\n")
  gl.write_string("  return mix(hi, lo, step(cl, vec3(0.04045)));\n}\n\n")
  for fi = 0; fi < graph.functions.length(); fi = fi + 1 {
    let f = graph.functions[fi]
    let fnode_map : Map[Int, ShaderIrNode] = Map([])
    for k = 0; k < f.body_nodes.length(); k = k + 1 {
      fnode_map[f.body_nodes[k].id] = f.body_nodes[k]
    }
    gl.write_string(glsl_type(f.return_type) + " fn_" + f.name + "(")
    for p = 0; p < f.params.length(); p = p + 1 {
      if p > 0 {
        gl.write_string(", ")
      }
      gl.write_string(glsl_type(f.params[p].ty) + " p_" + f.params[p].name)
    }
    gl.write_string(") {\n")
    let ftopo = validated.fn_topo_orders.get(f.name).unwrap()
    for k = 0; k < ftopo.length(); k = k + 1 {
      emit_glsl_node_stmt(gl, fnode_map.get(ftopo[k]).unwrap(), fnode_map, options)
    }
    gl.write_string("  return " + var_name(f.return_node_id) + ";\n}\n\n")
  }
  for hi = 0; hi < graph.hooks.length(); hi = hi + 1 {
    let h = graph.hooks[hi]
    let (hname, hstage, hty, _) = slot_hook_spec(h.slot)
    let sub_topo = collect_reachable_topo(
      h.node_id,
      validated.topo_order,
      node_map,
    )
    let stage_ins : Array[(String, ShaderValueType)] = []
    let seen_in : Map[String, Bool] = Map([])
    for k = 0; k < sub_topo.length(); k = k + 1 {
      match node_map.get(sub_topo[k]).unwrap().op {
        StageInput(name~, ty~, ..) =>
          if !seen_in.contains(name) {
            seen_in[name] = true
            stage_ins.push((name, ty))
          }
        _ => ()
      }
    }
    gl.write_string("// @slot_hook " + hname + " @stage " + stage_name(hstage) + "\n")
    gl.write_string(glsl_type(hty) + " hook_" + hname + "(")
    for p = 0; p < stage_ins.length(); p = p + 1 {
      if p > 0 {
        gl.write_string(", ")
      }
      let (in_n, in_t) = stage_ins[p]
      gl.write_string(glsl_type(in_t) + " in_" + in_n)
    }
    gl.write_string(") {\n")
    for k = 0; k < sub_topo.length(); k = k + 1 {
      emit_glsl_node_stmt(gl, node_map.get(sub_topo[k]).unwrap(), node_map, options)
    }
    gl.write_string("  return " + var_name(h.node_id) + ";\n}\n\n")
  }
  let wgsl_source = wg.to_string()
  let glsl_source = gl.to_string()
  Ok({
    graph_name: graph.name,
    ir_digest_sha256: validated.ir_digest_sha256,
    wgsl_source,
    glsl_source,
    wgsl_sha256: sha256_string_hex(wgsl_source),
    glsl_sha256: sha256_string_hex(glsl_source),
    hook_fragment_units: validated.hook_fragment_units,
    total_fragment_units: validated.total_fragment_units,
  })
}

///|
fn cpu_linear_to_srgb_ch(c : Double) -> Double {
  let cl = if c < 0.0 { 0.0 } else { c }
  if cl <= 0.0031308 {
    cl * 12.92
  } else {
    1.055 * @math.pow(cl, 1.0 / 2.4) - 0.055
  }
}

///|
fn cpu_srgb_to_linear_ch(c : Double) -> Double {
  let cl = if c < 0.0 { 0.0 } else { c }
  if cl <= 0.04045 {
    cl / 12.92
  } else {
    @math.pow((cl + 0.055) / 1.055, 2.4)
  }
}

///|
fn cpu_eval_dag(
  topo : Array[Int],
  node_map : Map[Int, ShaderIrNode],
  fn_map : Map[String, ShaderIrFunction],
  fn_topos : Map[String, Array[Int]],
  inputs : Map[String, ShaderCpuValue],
  options : NodeIrLoweringOptions,
  apply_transpose_mutant : Bool,
) -> Map[Int, ShaderCpuValue] {
  let vals : Map[Int, ShaderCpuValue] = Map([])
  for i = 0; i < topo.length(); i = i + 1 {
    let n = node_map.get(topo[i]).unwrap()
    let v : ShaderCpuValue = match n.op {
      ConstFloat(x) => CpuFloat(x)
      ConstInt(x) => CpuInt(x)
      ConstBool(x) => CpuBool(x)
      ConstVec2(x, y) => CpuVec2(x, y)
      ConstVec3(x, y, z) => CpuVec3(x, y, z)
      ConstVec4(x, y, z, w) => CpuVec4(x, y, z, w)
      ConstMat4(m) =>
        if apply_transpose_mutant {
          let t : Array[Double] = Array::make(16, 0.0)
          for c = 0; c < 4; c = c + 1 {
            for r = 0; r < 4; r = r + 1 {
              t[c * 4 + r] = m[r * 4 + c]
            }
          }
          CpuMat4(t)
        } else {
          CpuMat4(m.copy())
        }
      ParamRef(name~, ..) | StageInput(name~, ..) | UniformInput(name~, ..) =>
        match inputs.get(name) {
          Some(iv) => iv
          None => CpuFloat(0.0)
        }
      TextureSampler(..) => CpuFloat(0.0)
      Add(lhs~, rhs~) =>
        match (vals.get(lhs).unwrap(), vals.get(rhs).unwrap()) {
          (CpuFloat(a), CpuFloat(b)) => CpuFloat(a + b)
          (CpuInt(a), CpuInt(b)) => CpuInt(a + b)
          (CpuVec2(ax, ay), CpuVec2(bx, by)) => CpuVec2(ax + bx, ay + by)
          (CpuVec3(ax, ay, az), CpuVec3(bx, by, bz)) =>
            CpuVec3(ax + bx, ay + by, az + bz)
          (CpuVec4(ax, ay, az, aw), CpuVec4(bx, by, bz, bw)) =>
            CpuVec4(ax + bx, ay + by, az + bz, aw + bw)
          _ => CpuFloat(0.0)
        }
      Sub(lhs~, rhs~) =>
        match (vals.get(lhs).unwrap(), vals.get(rhs).unwrap()) {
          (CpuFloat(a), CpuFloat(b)) => CpuFloat(a - b)
          (CpuInt(a), CpuInt(b)) => CpuInt(a - b)
          (CpuVec2(ax, ay), CpuVec2(bx, by)) => CpuVec2(ax - bx, ay - by)
          (CpuVec3(ax, ay, az), CpuVec3(bx, by, bz)) =>
            CpuVec3(ax - bx, ay - by, az - bz)
          (CpuVec4(ax, ay, az, aw), CpuVec4(bx, by, bz, bw)) =>
            CpuVec4(ax - bx, ay - by, az - bz, aw - bw)
          _ => CpuFloat(0.0)
        }
      Mul(lhs~, rhs~) =>
        match (vals.get(lhs).unwrap(), vals.get(rhs).unwrap()) {
          (CpuFloat(a), CpuFloat(b)) => CpuFloat(a * b)
          (CpuInt(a), CpuInt(b)) => CpuInt(a * b)
          (CpuFloat(s), CpuVec2(x, y)) | (CpuVec2(x, y), CpuFloat(s)) =>
            CpuVec2(x * s, y * s)
          (CpuFloat(s), CpuVec3(x, y, z)) | (CpuVec3(x, y, z), CpuFloat(s)) =>
            CpuVec3(x * s, y * s, z * s)
          (CpuFloat(s), CpuVec4(x, y, z, w))
          | (CpuVec4(x, y, z, w), CpuFloat(s)) =>
            CpuVec4(x * s, y * s, z * s, w * s)
          (CpuVec2(ax, ay), CpuVec2(bx, by)) => CpuVec2(ax * bx, ay * by)
          (CpuVec3(ax, ay, az), CpuVec3(bx, by, bz)) =>
            CpuVec3(ax * bx, ay * by, az * bz)
          (CpuVec4(ax, ay, az, aw), CpuVec4(bx, by, bz, bw)) =>
            CpuVec4(ax * bx, ay * by, az * bz, aw * bw)
          (CpuMat4(m), CpuVec4(x, y, z, w)) =>
            CpuVec4(
              m[0] * x + m[4] * y + m[8] * z + m[12] * w,
              m[1] * x + m[5] * y + m[9] * z + m[13] * w,
              m[2] * x + m[6] * y + m[10] * z + m[14] * w,
              m[3] * x + m[7] * y + m[11] * z + m[15] * w,
            )
          (CpuMat4(a), CpuMat4(b)) => {
            let out = Array::make(16, 0.0)
            for c = 0; c < 4; c = c + 1 {
              for r = 0; r < 4; r = r + 1 {
                out[c * 4 + r] = a[0 * 4 + r] * b[c * 4 + 0] +
                  a[1 * 4 + r] * b[c * 4 + 1] +
                  a[2 * 4 + r] * b[c * 4 + 2] +
                  a[3 * 4 + r] * b[c * 4 + 3]
              }
            }
            CpuMat4(out)
          }
          _ => CpuFloat(0.0)
        }
      Div(lhs~, rhs~) =>
        match (vals.get(lhs).unwrap(), vals.get(rhs).unwrap()) {
          (CpuFloat(a), CpuFloat(b)) => CpuFloat(a / b)
          (CpuVec3(ax, ay, az), CpuVec3(bx, by, bz)) =>
            CpuVec3(ax / bx, ay / by, az / bz)
          _ => CpuFloat(0.0)
        }
      Neg(src~) =>
        match vals.get(src).unwrap() {
          CpuFloat(x) => CpuFloat(-x)
          CpuInt(x) => CpuInt(-x)
          CpuVec2(x, y) => CpuVec2(-x, -y)
          CpuVec3(x, y, z) => CpuVec3(-x, -y, -z)
          CpuVec4(x, y, z, w) => CpuVec4(-x, -y, -z, -w)
          other => other
        }
      Dot(lhs~, rhs~) =>
        match (vals.get(lhs).unwrap(), vals.get(rhs).unwrap()) {
          (CpuVec2(ax, ay), CpuVec2(bx, by)) => CpuFloat(ax * bx + ay * by)
          (CpuVec3(ax, ay, az), CpuVec3(bx, by, bz)) =>
            CpuFloat(ax * bx + ay * by + az * bz)
          (CpuVec4(ax, ay, az, aw), CpuVec4(bx, by, bz, bw)) =>
            CpuFloat(ax * bx + ay * by + az * bz + aw * bw)
          _ => CpuFloat(0.0)
        }
      Cross(lhs~, rhs~) =>
        match (vals.get(lhs).unwrap(), vals.get(rhs).unwrap()) {
          (CpuVec3(ax, ay, az), CpuVec3(bx, by, bz)) =>
            CpuVec3(ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx)
          _ => CpuVec3(0.0, 0.0, 0.0)
        }
      Normalize(src~) =>
        match vals.get(src).unwrap() {
          CpuVec3(x, y, z) => {
            let l = (x * x + y * y + z * z).sqrt()
            if l > 0.0 {
              CpuVec3(x / l, y / l, z / l)
            } else {
              CpuVec3(0.0, 0.0, 0.0)
            }
          }
          other => other
        }
      Length(src~) =>
        match vals.get(src).unwrap() {
          CpuVec2(x, y) => CpuFloat((x * x + y * y).sqrt())
          CpuVec3(x, y, z) => CpuFloat((x * x + y * y + z * z).sqrt())
          CpuVec4(x, y, z, w) =>
            CpuFloat((x * x + y * y + z * z + w * w).sqrt())
          _ => CpuFloat(0.0)
        }
      Min(lhs~, rhs~) =>
        match (vals.get(lhs).unwrap(), vals.get(rhs).unwrap()) {
          (CpuFloat(a), CpuFloat(b)) => CpuFloat(if a < b { a } else { b })
          (CpuVec3(ax, ay, az), CpuVec3(bx, by, bz)) =>
            CpuVec3(
              if ax < bx { ax } else { bx },
              if ay < by { ay } else { by },
              if az < bz { az } else { bz },
            )
          _ => CpuFloat(0.0)
        }
      Max(lhs~, rhs~) =>
        match (vals.get(lhs).unwrap(), vals.get(rhs).unwrap()) {
          (CpuFloat(a), CpuFloat(b)) => CpuFloat(if a > b { a } else { b })
          (CpuVec3(ax, ay, az), CpuVec3(bx, by, bz)) =>
            CpuVec3(
              if ax > bx { ax } else { bx },
              if ay > by { ay } else { by },
              if az > bz { az } else { bz },
            )
          _ => CpuFloat(0.0)
        }
      Clamp(val~, lo~, hi~) =>
        match (vals.get(val).unwrap(), vals.get(lo).unwrap(), vals.get(hi).unwrap()) {
          (CpuFloat(x), CpuFloat(a), CpuFloat(b)) =>
            CpuFloat(if x < a { a } else if x > b { b } else { x })
          _ => CpuFloat(0.0)
        }
      Mix(a~, b~, t~) =>
        match (vals.get(a).unwrap(), vals.get(b).unwrap(), vals.get(t).unwrap()) {
          (CpuFloat(x), CpuFloat(y), CpuFloat(f)) => CpuFloat(x + (y - x) * f)
          (CpuVec3(ax, ay, az), CpuVec3(bx, by, bz), CpuFloat(f)) =>
            CpuVec3(ax + (bx - ax) * f, ay + (by - ay) * f, az + (bz - az) * f)
          (CpuVec4(ax, ay, az, aw), CpuVec4(bx, by, bz, bw), CpuFloat(f)) =>
            CpuVec4(
              ax + (bx - ax) * f,
              ay + (by - ay) * f,
              az + (bz - az) * f,
              aw + (bw - aw) * f,
            )
          _ => CpuFloat(0.0)
        }
      Sin(src~) =>
        match vals.get(src).unwrap() {
          CpuFloat(x) => CpuFloat(@math.sin(x))
          _ => CpuFloat(0.0)
        }
      Cos(src~) =>
        match vals.get(src).unwrap() {
          CpuFloat(x) => CpuFloat(@math.cos(x))
          _ => CpuFloat(0.0)
        }
      Sqrt(src~) =>
        match vals.get(src).unwrap() {
          CpuFloat(x) => CpuFloat(x.sqrt())
          _ => CpuFloat(0.0)
        }
      Abs(src~) =>
        match vals.get(src).unwrap() {
          CpuFloat(x) => CpuFloat(x.abs())
          _ => CpuFloat(0.0)
        }
      Pow(base~, exp~) =>
        match (vals.get(base).unwrap(), vals.get(exp).unwrap()) {
          (CpuFloat(a), CpuFloat(b)) => CpuFloat(@math.pow(a, b))
          _ => CpuFloat(0.0)
        }
      Swizzle(src~, components~) => {
        let lanes : Array[Double] = match vals.get(src).unwrap() {
          CpuVec2(x, y) => [x, y]
          CpuVec3(x, y, z) => [x, y, z]
          CpuVec4(x, y, z, w) => [x, y, z, w]
          _ => [0.0, 0.0, 0.0, 0.0]
        }
        let picked : Array[Double] = []
        for k = 0; k < components.length(); k = k + 1 {
          let c = components[k].to_int()
          let idx = if c == 120 || c == 114 {
            0
          } else if c == 121 || c == 103 {
            1
          } else if c == 122 || c == 98 {
            2
          } else {
            3
          }
          picked.push(lanes[idx])
        }
        match picked.length() {
          1 => CpuFloat(picked[0])
          2 => CpuVec2(picked[0], picked[1])
          3 => CpuVec3(picked[0], picked[1], picked[2])
          4 => CpuVec4(picked[0], picked[1], picked[2], picked[3])
          _ => CpuFloat(0.0)
        }
      }
      ConstructVec2(x~, y~) =>
        match (vals.get(x).unwrap(), vals.get(y).unwrap()) {
          (CpuFloat(vx), CpuFloat(vy)) => CpuVec2(vx, vy)
          _ => CpuVec2(0.0, 0.0)
        }
      ConstructVec3(x~, y~, z~) =>
        match (vals.get(x).unwrap(), vals.get(y).unwrap(), vals.get(z).unwrap()) {
          (CpuFloat(vx), CpuFloat(vy), CpuFloat(vz)) => CpuVec3(vx, vy, vz)
          _ => CpuVec3(0.0, 0.0, 0.0)
        }
      ConstructVec4(x~, y~, z~, w~) =>
        match
          (
            vals.get(x).unwrap(),
            vals.get(y).unwrap(),
            vals.get(z).unwrap(),
            vals.get(w).unwrap(),
          ) {
          (CpuFloat(vx), CpuFloat(vy), CpuFloat(vz), CpuFloat(vw)) =>
            CpuVec4(vx, vy, vz, vw)
          _ => CpuVec4(0.0, 0.0, 0.0, 0.0)
        }
      LinearToSrgb(src~) =>
        match vals.get(src).unwrap() {
          CpuVec3(r, g, b) =>
            CpuVec3(
              cpu_linear_to_srgb_ch(r),
              cpu_linear_to_srgb_ch(g),
              cpu_linear_to_srgb_ch(b),
            )
          CpuVec4(r, g, b, a) =>
            CpuVec4(
              cpu_linear_to_srgb_ch(r),
              cpu_linear_to_srgb_ch(g),
              cpu_linear_to_srgb_ch(b),
              a,
            )
          other => other
        }
      SrgbToLinear(src~) =>
        match vals.get(src).unwrap() {
          CpuVec3(r, g, b) =>
            CpuVec3(
              cpu_srgb_to_linear_ch(r),
              cpu_srgb_to_linear_ch(g),
              cpu_srgb_to_linear_ch(b),
            )
          CpuVec4(r, g, b, a) =>
            CpuVec4(
              cpu_srgb_to_linear_ch(r),
              cpu_srgb_to_linear_ch(g),
              cpu_srgb_to_linear_ch(b),
              a,
            )
          other => other
        }
      CompareLt(lhs~, rhs~) =>
        match (vals.get(lhs).unwrap(), vals.get(rhs).unwrap()) {
          (CpuFloat(a), CpuFloat(b)) => CpuBool(a < b)
          (CpuInt(a), CpuInt(b)) => CpuBool(a < b)
          _ => CpuBool(false)
        }
      CompareLe(lhs~, rhs~) =>
        match (vals.get(lhs).unwrap(), vals.get(rhs).unwrap()) {
          (CpuFloat(a), CpuFloat(b)) => CpuBool(a <= b)
          (CpuInt(a), CpuInt(b)) => CpuBool(a <= b)
          _ => CpuBool(false)
        }
      CompareGt(lhs~, rhs~) =>
        match (vals.get(lhs).unwrap(), vals.get(rhs).unwrap()) {
          (CpuFloat(a), CpuFloat(b)) => CpuBool(a > b)
          (CpuInt(a), CpuInt(b)) => CpuBool(a > b)
          _ => CpuBool(false)
        }
      CompareGe(lhs~, rhs~) =>
        match (vals.get(lhs).unwrap(), vals.get(rhs).unwrap()) {
          (CpuFloat(a), CpuFloat(b)) => CpuBool(a >= b)
          (CpuInt(a), CpuInt(b)) => CpuBool(a >= b)
          _ => CpuBool(false)
        }
      CompareEq(lhs~, rhs~) =>
        CpuBool(vals.get(lhs).unwrap() == vals.get(rhs).unwrap())
      SelectBranch(cond~, then_val~, else_val~) => {
        let raw_c = match vals.get(cond).unwrap() {
          CpuBool(b) => b
          _ => false
        }
        let eff_c = if options.flip_branch_predicate { !raw_c } else { raw_c }
        if eff_c {
          vals.get(then_val).unwrap()
        } else {
          vals.get(else_val).unwrap()
        }
      }
      CallFunction(fn_name~, args~) => {
        let f = fn_map.get(fn_name).unwrap()
        let fnodes : Map[Int, ShaderIrNode] = Map([])
        for k = 0; k < f.body_nodes.length(); k = k + 1 {
          fnodes[f.body_nodes[k].id] = f.body_nodes[k]
        }
        let finputs : Map[String, ShaderCpuValue] = Map([])
        for a = 0; a < f.params.length(); a = a + 1 {
          finputs[f.params[a].name] = vals.get(args[a]).unwrap()
        }
        let fvals = cpu_eval_dag(
          fn_topos.get(fn_name).unwrap(),
          fnodes,
          fn_map,
          fn_topos,
          finputs,
          options,
          apply_transpose_mutant,
        )
        fvals.get(f.return_node_id).unwrap()
      }
      BoundedLoop(init_val~, step_fn_name~, iterations~, extra_arg~) => {
        let f = fn_map.get(step_fn_name).unwrap()
        let fnodes : Map[Int, ShaderIrNode] = Map([])
        for k = 0; k < f.body_nodes.length(); k = k + 1 {
          fnodes[f.body_nodes[k].id] = f.body_nodes[k]
        }
        let ftopo = fn_topos.get(step_fn_name).unwrap()
        let extra = vals.get(extra_arg).unwrap()
        let mut acc = vals.get(init_val).unwrap()
        let bound = if options.truncate_loop_final_iteration && iterations > 1 {
          iterations - 1
        } else {
          iterations
        }
        for step = 0; step < bound; step = step + 1 {
          let finputs : Map[String, ShaderCpuValue] = Map([])
          finputs[f.params[0].name] = acc
          finputs[f.params[1].name] = CpuFloat(step.to_double())
          finputs[f.params[2].name] = extra
          let fvals = cpu_eval_dag(
            ftopo,
            fnodes,
            fn_map,
            fn_topos,
            finputs,
            options,
            apply_transpose_mutant,
          )
          acc = fvals.get(f.return_node_id).unwrap()
        }
        acc
      }
      _ => CpuFloat(0.0)
    }
    vals[n.id] = v
  }
  vals
}

///|
/// Pure CPU reference evaluator for any validated `ShaderNodeGraph` (`SWB6-039`, `SWB6-041`).
/// Returns evaluated slot hook outputs keyed by canonical slot name (`position`, `baseColor`,
/// `roughness`, `normal`, `passOutput`).
pub fn evaluate_shader_node_graph_cpu(
  graph : ShaderNodeGraph,
  inputs : Map[String, ShaderCpuValue],
  backend? : BackendApi = WebGpu,
  options? : NodeIrLoweringOptions = default_node_ir_lowering_options(),
) -> Result[Map[String, ShaderCpuValue], NodeIrError] {
  let validated = match validate_shader_node_graph(graph) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let node_map : Map[Int, ShaderIrNode] = Map([])
  for i = 0; i < graph.nodes.length(); i = i + 1 {
    node_map[graph.nodes[i].id] = graph.nodes[i]
  }
  let fn_map : Map[String, ShaderIrFunction] = Map([])
  for i = 0; i < graph.functions.length(); i = i + 1 {
    fn_map[graph.functions[i].name] = graph.functions[i]
  }
  let apply_transpose = options.transpose_mat4_on_webgl2_only &&
    (match backend {
      WebGl2 => true
      WebGpu => false
    })
  let vals = cpu_eval_dag(
    validated.topo_order,
    node_map,
    fn_map,
    validated.fn_topo_orders,
    inputs,
    options,
    apply_transpose,
  )
  let out : Map[String, ShaderCpuValue] = Map([])
  for i = 0; i < graph.hooks.length(); i = i + 1 {
    let h = graph.hooks[i]
    let (sname, _, _, _) = slot_hook_spec(h.slot)
    out[sname] = vals.get(h.node_id).unwrap()
  }
  Ok(out)
}
