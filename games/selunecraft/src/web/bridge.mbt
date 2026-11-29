///| SelûneCraft JS & Wasm-GC browser bridge (`hoskinson/selunecraft/src/web`).
/// Exports 12 `#export_name` functions for the zero-dependency WebGL2 host (`web/main.js`):
///   mc_init, mc_step, mc_set_slot, mc_set_time, mc_break, mc_place,
///   mc_dirty_count, mc_pop_chunk_mesh, mc_bench_tick,
///   mc_bench_raycast, mc_bench_step, mc_bench_mesh

///|
const EYE_HEIGHT : Double = 1.52

///|
const RAY_MAX_DIST : Double = 7.0

///|
const MAX_DT : Double = 0.1

///|
const MAX_PITCH : Double = 1.55

///|
const DEFAULT_TOD : Double = 0.28

///|
const TOTAL_WORLD_VOXELS : Int = 602112

///|
priv struct EngineState {
  world : @world.World
  player : @physics.Player
  mut tod : Double
}

///|
let engine_state : Ref[EngineState?] = { val: None }

///| Guard against NaN / Infinity so emitted JSON is always strictly RFC 8259 valid.
fn safe_finite(v : Double) -> Double {
  if v.is_nan() || v.is_inf() {
    0.0
  } else {
    v
  }
}

///| Clamp `v` into `[lo, hi]`.
fn clamp_d(v : Double, lo : Double, hi : Double) -> Double {
  let x = safe_finite(v)
  if x < lo {
    lo
  } else if x > hi {
    hi
  } else {
    x
  }
}

///| Wrap time-of-day cleanly into `[0.0, 1.0)`.
fn wrap_tod(t : Double) -> Double {
  let x = safe_finite(t)
  let frac = x - @math.floor(x)
  if frac < 0.0 {
    frac + 1.0
  } else if frac >= 1.0 {
    0.0
  } else {
    frac
  }
}

///| Normalize hotbar slot into `0..8`.
fn normalize_slot(slot : Int) -> Int {
  let r = slot % 9
  if r < 0 {
    r + 9
  } else {
    r
  }
}

///| Fast, valid JSON number writer rounded to at most 3 decimal places.
/// Exact integer values (common for voxel coords, UVs, tiles, emissive) emit no decimal point.
fn write_json_num3(buf : StringBuilder, raw : Double) -> Unit {
  let v = safe_finite(raw)
  let scaled_d = @math.round(v * 1000.0)
  // Guard Int64 overflow for extreme numbers
  if scaled_d > 9.0e15 || scaled_d < -9.0e15 {
    buf.write_string("0")
    return
  }
  let scaled = scaled_d.to_int64()
  if scaled == 0L {
    buf.write_char('0')
    return
  }
  let neg = scaled < 0L
  let abs_val = if neg { -scaled } else { scaled }
  let int_part = abs_val / 1000L
  let frac_part = (abs_val % 1000L).to_int()
  if neg {
    buf.write_char('-')
  }
  buf.write_string(int_part.to_string())
  if frac_part == 0 {
    return
  }
  buf.write_char('.')
  let d1 = frac_part / 100
  let d2 = (frac_part / 10) % 10
  let d3 = frac_part % 10
  buf.write_char((48 + d1).unsafe_to_char())
  if d2 != 0 || d3 != 0 {
    buf.write_char((48 + d2).unsafe_to_char())
  }
  if d3 != 0 {
    buf.write_char((48 + d3).unsafe_to_char())
  }
}

///| Write a JSON-escaped string literal.
fn write_json_str(buf : StringBuilder, s : String) -> Unit {
  buf.write_char('"')
  for i = 0; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    match c {
      34 => buf.write_string("\\\"")
      92 => buf.write_string("\\\\")
      10 => buf.write_string("\\n")
      13 => buf.write_string("\\r")
      9 => buf.write_string("\\t")
      _ => buf.write_string(s[i:i + 1].to_owned())
    }
  }
  buf.write_char('"')
}

///| Write a compact JSON array of numbers (`write_json_num3`).
fn write_num_array(buf : StringBuilder, arr : Array[Double]) -> Unit {
  buf.write_char('[')
  for i = 0; i < arr.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    write_json_num3(buf, arr[i])
  }
  buf.write_char(']')
}

///| Ensure engine state exists (auto-initializes seed 42 if called before `mc_init`).
fn get_or_init_state() -> EngineState {
  match engine_state.val {
    Some(st) => st
    None => {
      let w = @world.World::generate(42UL)
      let p = @physics.Player::spawn(w)
      let st : EngineState = { world: w, player: p, tod: DEFAULT_TOD }
      engine_state.val = Some(st)
      st
    }
  }
}

///| Compute camera look direction `(dx, dy, dz)` from `(yaw, pitch)` matching `physics`.
fn look_dir(yaw : Double, pitch : Double) -> (Double, Double, Double) {
  let cp = @math.cos(pitch)
  let dx = @math.sin(yaw) * cp
  let dy = @math.sin(pitch)
  let dz = @math.cos(yaw) * cp
  (dx, dy, dz)
}

///| Count non-air voxels in chunk `idx` for exact face-culling ratio telemetry.
fn count_chunk_solid_blocks(w : @world.World, idx : Int) -> Int {
  if idx < 0 || idx >= w.chunks.length() {
    return 0
  }
  let blocks = w.chunks[idx].blocks
  let mut count = 0
  for i = 0; i < blocks.length(); i = i + 1 {
    if blocks[i] != b'\x00' {
      count = count + 1
    }
  }
  count
}

///| Build HUD + camera + raycast highlight JSON string per `GAME-CONTRACT.md`.
fn serialize_hud(st : EngineState) -> String {
  let p = st.player
  let w = st.world
  let eye_y = p.y + EYE_HEIGHT
  let (dx, dy, dz) = look_dir(p.yaw, p.pitch)
  let ray = @physics.raycast_voxel(w, p.x, eye_y, p.z, dx, dy, dz, RAY_MAX_DIST)
  let slot = normalize_slot(p.selected_slot)
  let block_id = @physics.hotbar_block(slot)
  let block_name = @world.block_name(block_id)
  let buf = StringBuilder(capacity=256)
  buf.write_string("{\"x\":")
  write_json_num3(buf, p.x)
  buf.write_string(",\"y\":")
  write_json_num3(buf, p.y)
  buf.write_string(",\"z\":")
  write_json_num3(buf, p.z)
  buf.write_string(",\"eyeY\":")
  write_json_num3(buf, eye_y)
  buf.write_string(",\"yaw\":")
  write_json_num3(buf, p.yaw)
  buf.write_string(",\"pitch\":")
  write_json_num3(buf, p.pitch)
  buf.write_string(",\"onGround\":")
  buf.write_string(if p.on_ground { "true" } else { "false" })
  buf.write_string(",\"inWater\":")
  buf.write_string(if p.in_water { "true" } else { "false" })
  buf.write_string(",\"eye_in_water\":")
  buf.write_string(if p.eye_in_water { "true" } else { "false" })
  buf.write_string(",\"flying\":")
  buf.write_string(if p.flying { "true" } else { "false" })
  buf.write_string(",\"sprinting\":")
  buf.write_string(if p.sprinting { "true" } else { "false" })
  buf.write_string(",\"sneaking\":")
  buf.write_string(if p.sneaking { "true" } else { "false" })
  buf.write_string(",\"slot\":")
  buf.write_string(slot.to_string())
  buf.write_string(",\"blockId\":")
  buf.write_string(block_id.to_string())
  buf.write_string(",\"blockName\":")
  write_json_str(buf, block_name)
  buf.write_string(",\"broken\":")
  buf.write_string(p.blocks_broken.to_string())
  buf.write_string(",\"placed\":")
  buf.write_string(p.blocks_placed.to_string())
  buf.write_string(",\"dirty\":")
  buf.write_string(w.dirty_count().to_string())
  buf.write_string(",\"tod\":")
  write_json_num3(buf, st.tod)
  buf.write_string(",\"hit\":")
  buf.write_string(if ray.hit { "true" } else { "false" })
  buf.write_string(",\"bx\":")
  buf.write_string(ray.bx.to_string())
  buf.write_string(",\"by\":")
  buf.write_string(ray.by.to_string())
  buf.write_string(",\"bz\":")
  buf.write_string(ray.bz.to_string())
  buf.write_string(",\"px\":")
  buf.write_string(ray.px.to_string())
  buf.write_string(",\"py\":")
  buf.write_string(ray.py.to_string())
  buf.write_string(",\"pz\":")
  buf.write_string(ray.pz.to_string())
  buf.write_string(",\"hitBlock\":")
  buf.write_string(ray.block_id.to_string())
  buf.write_char('}')
  buf.to_string()
}

///| Generate world for `seed`, spawn player, and return initial HUD JSON.
#export_name("mc_init")
pub fn mc_init(seed : Int) -> String {
  let s64 = seed.to_int64().reinterpret_as_uint64()
  let w = @world.World::generate(s64)
  let p = @physics.Player::spawn(w)
  let st : EngineState = { world: w, player: p, tod: DEFAULT_TOD }
  engine_state.val = Some(st)
  serialize_hud(st)
}

///| Advance physics, time of day, and raycast highlight by one frame; return HUD JSON.
/// `input_mask` supports bit 6 (`64`) = sprint (`1.3x`) and bit 7 (`128`) = sneak (`0.45x` + edge guard).
#export_name("mc_step")
pub fn mc_step(
  dt : Double,
  fwd : Double,
  strafe : Double,
  vert : Double,
  yaw : Double,
  pitch : Double,
  jump : Bool,
  toggle_fly : Bool,
  time_speed : Double,
  input_mask : Int,
) -> String {
  let st = get_or_init_state()
  let p = st.player
  let w = st.world
  let clamped_dt = clamp_d(dt, 0.0, MAX_DT)
  let mask = input_mask & 255
  p.yaw = safe_finite(yaw)
  p.pitch = clamp_d(pitch, -MAX_PITCH, MAX_PITCH)
  if toggle_fly {
    p.flying = !p.flying
    if p.flying {
      p.vy = 0.0
    }
  }
  @physics.step_player(
    w,
    p,
    clamped_dt,
    clamp_d(fwd, -1.0, 1.0),
    clamp_d(strafe, -1.0, 1.0),
    clamp_d(vert, -1.0, 1.0),
    jump,
    input_mask=mask,
  )
  st.tod = wrap_tod(st.tod + clamped_dt * safe_finite(time_speed))
  serialize_hud(st)
}

///| Select hotbar slot `0..8` (wrapped modulo 9) and return selected block ID.
#export_name("mc_set_slot")
pub fn mc_set_slot(slot : Int) -> Int {
  let st = get_or_init_state()
  let s = normalize_slot(slot)
  st.player.selected_slot = s
  @physics.hotbar_block(s)
}

///| Set time-of-day in `[0.0, 1.0)` (`0.25=Noon`, `0.75=Astral Midnight`).
#export_name("mc_set_time")
pub fn mc_set_time(tod : Double) -> Unit {
  let st = get_or_init_state()
  st.tod = wrap_tod(tod)
}

///| Break the currently raycasted block; returns broken block ID or `0`.
#export_name("mc_break")
pub fn mc_break() -> Int {
  let st = get_or_init_state()
  @physics.break_target(st.world, st.player)
}

///| Place the selected hotbar block adjacent to the raycasted face; returns placed block ID or `0`.
#export_name("mc_place")
pub fn mc_place() -> Int {
  let st = get_or_init_state()
  @physics.place_target(st.world, st.player)
}

///| Return current count of dirty chunks awaiting remeshing.
#export_name("mc_dirty_count")
pub fn mc_dirty_count() -> Int {
  let st = get_or_init_state()
  st.world.dirty_count()
}

///| Pop the next dirty chunk, mesh it in pure MoonBit (stride 10), and return compact JSON (or `""` if none).
#export_name("mc_pop_chunk_mesh")
pub fn mc_pop_chunk_mesh() -> String {
  let st = get_or_init_state()
  let w = st.world
  let idx = w.pop_dirty_chunk()
  if idx < 0 {
    return ""
  }
  let mesh = @mesher.mesh_chunk(w, idx)
  let solid_blocks = count_chunk_solid_blocks(w, idx)
  let est_bytes = 160 + (mesh.solid.length() + mesh.water.length() + mesh.glass.length()) * 6
  let buf = StringBuilder(capacity=est_bytes)
  buf.write_string("{\"idx\":")
  buf.write_string(idx.to_string())
  buf.write_string(",\"cx\":")
  buf.write_string(mesh.cx.to_string())
  buf.write_string(",\"cz\":")
  buf.write_string(mesh.cz.to_string())
  buf.write_string(",\"quads\":")
  buf.write_string(mesh.quad_count.to_string())
  buf.write_string(",\"glass_quads\":")
  buf.write_string(mesh.glass_quads.to_string())
  buf.write_string(",\"solidBlocks\":")
  buf.write_string(solid_blocks.to_string())
  buf.write_string(",\"worldVoxels\":")
  buf.write_string(TOTAL_WORLD_VOXELS.to_string())
  buf.write_string(",\"solid\":")
  write_num_array(buf, mesh.solid)
  buf.write_string(",\"water\":")
  write_num_array(buf, mesh.water)
  buf.write_string(",\"glass\":")
  write_num_array(buf, mesh.glass)
  buf.write_char('}')
  buf.to_string()
}

///| Clamp micro-bench iteration count to `[1, 100000]`.
fn clamp_bench_n(iterations : Int) -> Int {
  if iterations < 1 {
    1
  } else if iterations > 100000 {
    100000
  } else {
    iterations
  }
}

///| Independent micro-bench phase 1: run `n` deterministic DDA raycasts and return hit count.
#export_name("mc_bench_raycast")
pub fn mc_bench_raycast(n : Int) -> Int {
  let st = get_or_init_state()
  let w = st.world
  let count = clamp_bench_n(n)
  let eye_x = st.player.x
  let eye_y = st.player.y + EYE_HEIGHT
  let eye_z = st.player.z
  let mut hits = 0
  for i = 0; i < count; i = i + 1 {
    let angle = i.to_double() * 0.017453292519943295
    let pitch = -0.35 + (i % 7).to_double() * 0.1
    let (dx, dy, dz) = look_dir(angle, pitch)
    let r = @physics.raycast_voxel(w, eye_x, eye_y, eye_z, dx, dy, dz, RAY_MAX_DIST)
    if r.hit {
      hits = hits + 1
    }
  }
  hits
}

///| Independent micro-bench phase 2: run `n` swept-AABB physics steps on a cloned player; returns steps executed.
#export_name("mc_bench_step")
pub fn mc_bench_step(n : Int) -> Int {
  let st = get_or_init_state()
  let w = st.world
  let count = clamp_bench_n(n)
  let sim_p : @physics.Player = {
    x: st.player.x,
    y: st.player.y,
    z: st.player.z,
    vx: 0.0,
    vy: 0.0,
    vz: 0.0,
    yaw: st.player.yaw,
    pitch: 0.0,
    on_ground: st.player.on_ground,
    in_water: st.player.in_water,
    eye_in_water: st.player.eye_in_water,
    flying: false,
    sprinting: false,
    sneaking: false,
    selected_slot: st.player.selected_slot,
    blocks_broken: 0,
    blocks_placed: 0,
  }
  let mut acc = 0.0
  for i = 0; i < count; i = i + 1 {
    let fwd = if (i / 32) % 2 == 0 { 0.5 } else { -0.5 }
    @physics.step_player(w, sim_p, 0.016, fwd, 0.0, 0.0, i % 60 == 0)
    acc = acc + sim_p.x
  }
  if acc.is_nan() {
    0
  } else {
    count
  }
}

///| Independent micro-bench phase 3: pure MoonBit chunk meshing for chunk `(cx, cz)`; returns quad count.
#export_name("mc_bench_mesh")
pub fn mc_bench_mesh(cx : Int, cz : Int) -> Int {
  let st = get_or_init_state()
  if cx < 0 || cx >= @world.WORLD_CHUNKS_X || cz < 0 || cz >= @world.WORLD_CHUNKS_Z {
    return 0
  }
  let idx = @world.World::chunk_index(cx, cz)
  let mesh = @mesher.mesh_chunk(st.world, idx)
  mesh.quad_count
}

///| Deterministic in-browser MoonBit micro-benchmark:
/// Runs `iterations` DDA raycasts + `iterations` swept-AABB physics steps on a cloned player
/// + 1 full chunk re-mesh of spawn chunk `(3, 3)` without mutating live player state.
#export_name("mc_bench_tick")
pub fn mc_bench_tick(iterations : Int) -> String {
  let st = get_or_init_state()
  let w = st.world
  let n = clamp_bench_n(iterations)

  let hits = mc_bench_raycast(n)
  let steps_done = mc_bench_step(n)

  // 3. Full spawn chunk (3, 3) re-mesh + exact face-culling ratio
  let spawn_idx = @world.World::chunk_index(3, 3)
  let mesh = @mesher.mesh_chunk(w, spawn_idx)
  let solid_blocks = count_chunk_solid_blocks(w, spawn_idx)
  let naive_faces = (solid_blocks * 6).to_double()
  let cull_ratio = if naive_faces > 0.0 {
    clamp_d(1.0 - mesh.quad_count.to_double() / naive_faces, 0.0, 1.0)
  } else {
    0.0
  }

  let buf = StringBuilder(capacity=176)
  buf.write_string("{\"raycasts\":")
  buf.write_string(n.to_string())
  buf.write_string(",\"steps\":")
  buf.write_string(steps_done.to_string())
  buf.write_string(",\"quads\":")
  buf.write_string(mesh.quad_count.to_string())
  buf.write_string(",\"glass_quads\":")
  buf.write_string(mesh.glass_quads.to_string())
  buf.write_string(",\"cullRatio\":")
  write_json_num3(buf, cull_ratio)
  buf.write_string(",\"worldVoxels\":")
  buf.write_string(TOTAL_WORLD_VOXELS.to_string())
  buf.write_string(",\"solidBlocks\":")
  buf.write_string(solid_blocks.to_string())
  buf.write_string(",\"hits\":")
  buf.write_string(hits.to_string())
  buf.write_char('}')
  buf.to_string()
}
