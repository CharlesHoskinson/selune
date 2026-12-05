///|
const GEAR_TORCH : Int32 = 17

///|
const GEAR_MOONBERRY : Int32 = 18

///|
const GEAR_GLOVE : Int32 = 19

///|
fn gear_id(item : @survival.ItemId) -> Int32 {
  match item {
    Torch => GEAR_TORCH
    Moonberry => GEAR_MOONBERRY
    _ =>
      if item.is_tool() {
        (item.tool_tier() - 1) * 4 + item.tool_kind()
      } else {
        0
      }
  }
}

///|
fn gear_tool_kind(id : Int32) -> Int32 {
  if id >= 1 && id <= 16 {
    (id - 1) % 4 + 1
  } else {
    0
  }
}

///|
#export_name("mc_held_gear_id")
pub fn mc_held_gear_id() -> Int32 {
  let st = get_or_init_state()
  if st.vitals.dead {
    return 0
  }
  match st.inv.slots[normalize_slot(st.player.selected_slot)] {
    Stack(item, count, _) if count > 0 => gear_id(item)
    _ => 0
  }
}

///|
/// RGB colors use sRGB bytes. Each box is centered on (x, y, z).
#export_name("mc_gear_mesh")
pub fn mc_gear_mesh(id : Int32) -> Float32Buf {
  let vertices : Array[Float] = []
  let faces = cube_face_specs()
  let box = fn(
    x : Double,
    y : Double,
    z : Double,
    width : Double,
    height : Double,
    depth : Double,
    color : Int32,
  ) {
    let r = ((color >> 16) & 255).to_double() / 255.0
    let g = ((color >> 8) & 255).to_double() / 255.0
    let b = (color & 255).to_double() / 255.0
    for face in faces {
      let (_, shade, _, v) = face
      for point in [v[0], v[1], v[2], v[0], v[2], v[3]] {
        vertices.push(Float::from_double(x + point.0 * width))
        vertices.push(Float::from_double(y + point.1 * height))
        vertices.push(Float::from_double(z + point.2 * depth))
        vertices.push(Float::from_double(r * shade))
        vertices.push(Float::from_double(g * shade))
        vertices.push(Float::from_double(b * shade))
      }
    }
  }

  let kind = gear_tool_kind(id)
  if kind != 0 {
    let (body, edge, accent) = match (id - 1) / 4 {
      0 => (0x9B593D, 0xE2A96C, 0x63423D)
      1 => (0x798797, 0xCDD8E4, 0x524D65)
      2 => (0x688CC7, 0xBBEFFF, 0x49447A)
      _ => (0xCE853D, 0xFFF2B0, 0x9A4C63)
    }
    let haft = 0x74463D
    let wrap = 0xBF8558
    if kind == @survival.ITEM_TOOL_SWORD {
      // Fuller, stepped cutting edges, crossguard, grip and pommel.
      box(0.0, -0.27, 0.0, 0.13, 0.36, 0.15, haft)
      box(0.0, -0.45, 0.0, 0.20, 0.10, 0.21, accent)
      box(0.0, -0.055, 0.0, 0.52, 0.10, 0.18, accent)
      for x in [-0.22, 0.22] {
        box(x, -0.025, 0.0, 0.11, 0.13, 0.20, edge)
      }
      box(0.0, 0.33, 0.0, 0.24, 0.67, 0.10, body)
      for x in [-0.117, 0.117] {
        box(x, 0.31, 0.0, 0.055, 0.63, 0.083, edge)
      }
      box(0.0, 0.704, 0.0, 0.175, 0.08, 0.088, edge)
      box(0.0, 0.776, 0.0, 0.088, 0.064, 0.066, edge)
      box(0.0, 0.25, 0.055, 0.055, 0.43, 0.012, accent)
      box(0.0, 0.038, 0.06, 0.10, 0.10, 0.026, edge)
    } else {
      box(0.0, -0.09, 0.0, 0.108, 0.82, 0.13, haft)
      for y in [-0.40, -0.29, 0.20] {
        box(0.0, y, 0.0, 0.136, 0.066, 0.154, wrap)
      }
      match kind {
        @world.TOOL_KIND_PICKAXE => {
          // Wide arched head with stepped tips and a through-eye binding.
          box(0.0, 0.41, 0.0, 0.65, 0.14, 0.17, body)
          box(0.0, 0.48, 0.0, 0.38, 0.075, 0.18, edge)
          for side in [-1.0, 1.0] {
            box(side * 0.35, 0.362, 0.0, 0.14, 0.16, 0.14, body)
            box(side * 0.435, 0.275, 0.0, 0.11, 0.16, 0.11, edge)
            box(side * 0.482, 0.16, 0.0, 0.059, 0.092, 0.07, edge)
          }
          box(0.0, 0.39, 0.0, 0.155, 0.27, 0.21, accent)
        }
        @world.TOOL_KIND_AXE => {
          // Offset cheek, broad cutting edge and narrow poll.
          box(0.045, 0.365, 0.0, 0.34, 0.22, 0.18, body)
          box(-0.11, 0.388, 0.0, 0.17, 0.14, 0.21, accent)
          box(0.23, 0.353, 0.0, 0.21, 0.34, 0.16, body)
          box(0.352, 0.347, 0.0, 0.09, 0.42, 0.13, edge)
          box(0.42, 0.339, 0.0, 0.05, 0.30, 0.095, edge)
        }
        _ => {
          // Broad spade with a socket, shoulder and stepped tip.
          box(0.0, 0.33, 0.0, 0.16, 0.19, 0.19, accent)
          box(0.0, 0.55, 0.0, 0.38, 0.28, 0.12, body)
          for x in [-0.18, 0.18] {
            box(x, 0.566, 0.0, 0.052, 0.28, 0.102, edge)
          }
          box(0.0, 0.719, 0.0, 0.29, 0.072, 0.104, edge)
          box(0.0, 0.778, 0.0, 0.16, 0.046, 0.085, edge)
          box(0.0, 0.557, 0.068, 0.055, 0.23, 0.022, accent)
        }
      }
    }
  } else if id == GEAR_TORCH {
    box(0.0, -0.102, 0.0, 0.14, 0.77, 0.15, 0x895139)
    box(0.0, 0.21, 0.0, 0.20, 0.17, 0.20, 0x553F43)
    box(0.0, 0.35, 0.0, 0.28, 0.16, 0.26, 0xEE793B)
    box(0.012, 0.48, 0.0, 0.23, 0.19, 0.20, 0xFFB64B)
    box(-0.024, 0.58, 0.0, 0.16, 0.12, 0.15, 0xFFF2AD)
    box(0.025, 0.664, 0.01, 0.08, 0.08, 0.09, 0xFFD27D)
  } else if id == GEAR_MOONBERRY {
    box(0.0, 0.05, 0.0, 0.50, 0.45, 0.36, 0x7752B0)
    box(0.0, -0.19, 0.0, 0.34, 0.12, 0.27, 0x483373)
    box(-0.205, 0.09, 0.01, 0.15, 0.26, 0.28, 0xAA69D1)
    box(0.17, 0.10, 0.12, 0.13, 0.19, 0.15, 0x9C74CE)
    box(-0.069, 0.145, 0.173, 0.16, 0.108, 0.033, 0xC69AE1)
    box(0.0, 0.278, 0.0, 0.14, 0.12, 0.13, 0x396856)
    box(0.133, 0.354, 0.004, 0.26, 0.068, 0.108, 0x73C7A1)
  } else if id == GEAR_GLOVE {
    box(0.11, -0.39, -0.068, 0.28, 0.31, 0.23, 0x353755)
    box(0.14, -1.42, -0.12, 0.32, 1.84, 0.26, 0x353755)
    box(0.17, -1.42, -0.006, 0.19, 1.71, 0.06, 0x423858)
    box(0.14, -0.915, -0.115, 0.34, 0.10, 0.28, 0x27223D)
    box(0.13, -0.516, -0.085, 0.31, 0.075, 0.26, 0x766791)
    box(0.053, -0.322, 0.076, 0.21, 0.16, 0.095, 0x5A4C74)
    box(-0.099, -0.268, 0.023, 0.105, 0.14, 0.13, 0x413857)
  }

  array_to_f32buf(vertices)
}

///|
/// Attack sweeps across the view. Mining drives the tool forward and down.
/// A use action brings the item up. All three return to the resting grip.
/// Action IDs are 0 for idle, 1 for attack, 2 for mining and 3 for use.
#export_name("mc_gear_mvp_mat4")
pub fn mc_gear_mvp_mat4(
  id : Int32,
  aspect : Double,
  bob_x : Double,
  bob_y : Double,
  progress : Double,
  slot_pop : Double,
  time_sec : Double,
  action : Int32,
) -> Float32Buf {
  let aspect = if aspect >= 0.2 && aspect <= 8.0 { aspect } else { 1.0 }
  let p = clamp_d(safe_finite(progress), 0.0, 1.0)
  let arc = @math.sin(p * 3.141592653589793)
  let idle = @math.sin(safe_finite(time_sec * 1.9))
  let view_width = clamp_d(aspect / 1.4, 0.0, 1.0)
  let pop = clamp_d(safe_finite(slot_pop), 0.0, 1.0)
  let (dx, dy, dz, rx, ry, rz) = match action {
    1 =>
      (
        -0.42 * arc,
        0.11 * arc,
        -0.095 * arc,
        arc * 0.47,
        arc * 0.72,
        arc * 1.30,
      )
    2 =>
      (
        -0.12 * arc,
        -0.13 * arc,
        -0.21 * arc,
        arc * 0.97,
        -0.12 * arc,
        0.18 * arc,
      )
    3 =>
      (-0.28 * arc, 0.22 * arc, 0.13 * arc, -0.32 * arc, 0.22 * arc, 0.39 * arc)
    _ => (0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
  }
  let base_size = if id == GEAR_MOONBERRY { 0.47 } else { 0.55 }
  let size = base_size * (0.68 + 0.32 * view_width)
  let roll = if gear_tool_kind(id) == @survival.ITEM_TOOL_SWORD {
    0.27
  } else {
    0.34
  }
  mat4_write_perspective(
    gear_proj_scratch,
    @render_math.deg_to_rad(48.0),
    aspect,
    0.05,
    10.0,
  )
  mat4_write_trs(
    gear_model_scratch,
    aspect * 0.27 +
    clamp_d(safe_finite(bob_x), -0.15, 0.15) * 1.32 +
    dx * view_width,
    -0.378 +
    clamp_d(safe_finite(bob_y), -0.15, 0.15) * 1.24 -
    pop * 0.16 +
    idle * 0.008 +
    dy,
    -1.39 + dz,
    0.15 + rx,
    -0.32 + ry,
    roll + idle * 0.025 + rz,
    size,
    size,
    size,
  )
  let idx = gear_mvp_ring_idx.val
  gear_mvp_ring_idx.val = (idx + 1) & 7
  mat4_mul_into_f32buf(gear_mvp_ring[idx], gear_proj_scratch, gear_model_scratch)
}

///|
let gear_proj_scratch : FixedArray[Double] = FixedArray::make(16, 0.0)

///|
let gear_model_scratch : FixedArray[Double] = FixedArray::make(16, 0.0)

///|
let gear_mvp_ring : FixedArray[Float32Buf] = FixedArray::makei(8, fn(_) {
  float32_buf_alloc_static(16)
})

///|
let gear_mvp_ring_idx : Ref[Int] = { val: 0, }

///|
const GEAR_INST_FLOATS : Int = 5

///|
const GEAR_INST_MAX_FLOATS : Int = 256 * GEAR_INST_FLOATS

///|
/// Preallocated fixed-capacity static upload buffers per gear ID (`SC3-B-009`).
/// Eliminates pool cache misses when dropped-item counts change during warmed frames.
let gear_inst_static : FixedArray[Float32Buf] = FixedArray::makei(
  GEAR_MOONBERRY + 1,
  fn(id) {
    if id == 0 {
      float32_buf_empty()
    } else {
      float32_buf_alloc_static(GEAR_INST_MAX_FLOATS)
    }
  },
)

///|
let gear_inst_lens : FixedArray[Int32] = FixedArray::make(
  GEAR_MOONBERRY + 1,
  0,
)

///|
/// Legacy exact-length cache for backwards-compatible `mc_gear_instances(id)` callers.
let gear_inst_pool : Map[(Int, Int), Float32Buf] = Map([])

///|
/// Preallocated per-gear-id scratch arrays reused across frames (zero `Array::make`).
let gear_batch_scratch : FixedArray[Array[Float]] = FixedArray::makei(
  GEAR_MOONBERRY + 1,
  fn(_) { Array(capacity=20) },
)

///|
let gear_instances_nonempty : Ref[Bool] = { val: false, }

///|
fn pack_item_models(
  items : FixedArray[@entities.ItemEntity?],
  item_count : Int32,
  time_sec : Double,
  cube_items : Array[Float],
) -> Int32 {
  if item_count <= 0 {
    if gear_instances_nonempty.val {
      for id in 1..<=GEAR_MOONBERRY {
        gear_inst_lens[id] = 0
      }
      gear_instances_nonempty.val = false
    }
    return 0
  }
  for id in 1..<=GEAR_MOONBERRY {
    gear_batch_scratch[id].clear()
  }
  let time = safe_finite(time_sec)
  let mut item_n = 0
  let mut any_gear = false
  for slot in items {
    guard slot is Some(item) else { continue }
    let age = item.age_ms.to_double() * 0.001
    let bob = @math.sin(time * 3.4 + age * 2.1 + item.x + item.z) * 0.08
    let yaw = time * 1.9 + age
    let id = gear_id(item.item)
    if id == 0 {
      if item_n < 384 {
        item_n = item_n + 1
        cube_items.push(Float::from_double(item.x))
        cube_items.push(Float::from_double(item.y + 0.22 + bob))
        cube_items.push(Float::from_double(item.z))
        cube_items.push(0.28F)
        cube_items.push(Float::from_double(yaw))
        cube_items.push(Float::from_double(item.item.tile_id().to_double()))
      }
    } else {
      any_gear = true
      let instances = gear_batch_scratch[id]
      if instances.length() + GEAR_INST_FLOATS <= GEAR_INST_MAX_FLOATS {
        instances.push(Float::from_double(item.x))
        instances.push(Float::from_double(item.y + 0.38 + bob))
        instances.push(Float::from_double(item.z))
        instances.push(0.50F)
        instances.push(Float::from_double(yaw))
      }
    }
  }
  if any_gear || gear_instances_nonempty.val {
    for id in 1..<=GEAR_MOONBERRY {
      let data = gear_batch_scratch[id]
      gear_inst_lens[id] = if data.length() > 0 {
        float32_buf_copy_floats_into(gear_inst_static[id], data)
      } else {
        0
      }
    }
    gear_instances_nonempty.val = any_gear
  }
  item_n
}

///|
/// Preallocated fixed-capacity instance buffer for gear model `id` (`SC3-B-009`).
/// Pair with `mc_gear_instances_len(id)` for zero-allocation `gl.bufferSubData`.
#export_name("mc_gear_instances_static")
pub fn mc_gear_instances_static(id : Int32) -> Float32Buf {
  if id >= 1 && id <= GEAR_MOONBERRY {
    gear_inst_static[id]
  } else {
    gear_inst_static[0]
  }
}

///|
/// Active float count written into `mc_gear_instances_static(id)` (`SC3-B-009`).
#export_name("mc_gear_instances_len")
pub fn mc_gear_instances_len(id : Int32) -> Int32 {
  if id >= 1 && id <= GEAR_MOONBERRY {
    gear_inst_lens[id]
  } else {
    0
  }
}

///|
/// Packed instances for one model, as x, y, z, scale, yaw.
#export_name("mc_gear_instances")
pub fn mc_gear_instances(id : Int32) -> Float32Buf {
  if id < 1 || id > GEAR_MOONBERRY {
    return gear_inst_static[0]
  }
  let n = gear_inst_lens[id]
  if n <= 0 {
    return gear_inst_static[0]
  }
  let src = gear_inst_static[id]
  let scratch = gear_batch_scratch[id]
  scratch.clear()
  for i in 0..<n {
    scratch.push(src.get(i))
  }
  float32_buf_copy_floats_keyed_pool(gear_inst_pool, id, scratch)
}

///|
#export_name("mc_gear_model_count")
pub fn mc_gear_model_count() -> Int32 {
  GEAR_MOONBERRY
}

///|
#export_name("mc_gear_glove_id")
pub fn mc_gear_glove_id() -> Int32 {
  GEAR_GLOVE
}

///|
const GEAR_VS : String =
  #|#version 300 es
  #|precision highp float;
  #|layout(location = 0) in vec3 a_pos;
  #|layout(location = 1) in vec3 a_color;
  #|layout(location = 2) in vec3 i_pos;
  #|layout(location = 3) in float i_scale;
  #|layout(location = 4) in float i_yaw;
  #|uniform mat4 u_viewProj;
  #|uniform vec3 u_camPos;
  #|uniform bool u_held;
  #|out vec3 v_color;
  #|out float v_dist;
  #|void main() {
  #|  v_color = a_color;
  #|  v_dist = 0.0;
  #|  vec3 p = a_pos;
  #|  if (!u_held) {
  #|    float c = cos(i_yaw), s = sin(i_yaw);
  #|    vec3 leaned = vec3(0.94 * p.x - 0.34 * p.y, 0.34 * p.x + 0.94 * p.y, p.z);
  #|    p = vec3(c * leaned.x + s * leaned.z, leaned.y, -s * leaned.x + c * leaned.z) * i_scale + i_pos;
  #|    v_dist = length(p - u_camPos);
  #|  }
  #|  gl_Position = u_viewProj * vec4(p, 1.0);
  #|}
  #|

///|
const GEAR_FS : String =
  #|#version 300 es
  #|precision highp float;
  #|in vec3 v_color;
  #|in float v_dist;
  #|uniform bool u_held;
  #|uniform float u_daylight;
  #|uniform vec3 u_fogColor;
  #|uniform vec2 u_fogRange;
  #|out vec4 fragColor;
  #|void main() {
  #|  float lighting = max(u_held ? 0.62 : 0.45, u_daylight);
  #|  float fog = u_held ? 0.0 : smoothstep(u_fogRange.x, u_fogRange.y, v_dist);
  #|  fragColor = vec4(mix(v_color * lighting, u_fogColor, fog), 1.0);
  #|}
  #|

///|
#export_name("mc_gear_shader")
pub fn mc_gear_shader(name : String) -> String {
  if name == "gear_vs" {
    GEAR_VS
  } else {
    GEAR_FS
  }
}
