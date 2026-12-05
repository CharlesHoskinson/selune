///|
/// Pure MoonBit Placement Preview & Unified Placement Validator (`SCG-010`, `SCG-017`, `SCG-018`, `SCG-019`).
/// Single source of truth shared between HUD preview JSON and `mc_place()` so the previewed
/// target cell, face, torch mount, half-block shape, and validity ALWAYS match the real placement.

///|
pub(all) struct PlacementPreview {
  active : Bool
  item_key : String
  item_name : String
  block_id : Int32
  target_x : Int32
  target_y : Int32
  target_z : Int32
  target_x64 : Int64
  target_z64 : Int64
  hit_x : Int32
  hit_y : Int32
  hit_z : Int32
  hit_x64 : Int64
  hit_z64 : Int64
  face_name : String
  torch_mount : Int32 // -1 if not torch, 0..4 matching torch_support_index
  half_block_meta : Int32 // 0 = full block, 1 = lower half, 2 = upper half
  shape : String // "full", "lower_half", "upper_half", "wall_torch", "floor_torch", "door", "none"
  valid : Bool
  reason : String // "ok", "obstructed", "unsupported_door", "unsupported_torch", "occupied", "out_of_bounds", "not_placeable", "no_target"
}

///|
fn face_name_from_delta(dx : Int32, dy : Int32, dz : Int32) -> String {
  if dy > 0 {
    "top"
  } else if dy < 0 {
    "bottom"
  } else if dx > 0 {
    "east"
  } else if dx < 0 {
    "west"
  } else if dz > 0 {
    "south"
  } else if dz < 0 {
    "north"
  } else {
    "none"
  }
}

///|
fn empty_preview(reason : String) -> PlacementPreview {
  {
    active: false,
    item_key: "",
    item_name: "",
    block_id: 0,
    target_x: 0,
    target_y: 0,
    target_z: 0,
    target_x64: 0L,
    target_z64: 0L,
    hit_x: 0,
    hit_y: 0,
    hit_z: 0,
    hit_x64: 0L,
    hit_z64: 0L,
    face_name: "none",
    torch_mount: -1,
    half_block_meta: 0,
    shape: "none",
    valid: false,
    reason,
  }
}

///|
/// Computes the exact placement preview for the player's currently selected item and raycast hit.
fn compute_placement_preview(st : EngineState) -> PlacementPreview {
  if st.vitals.dead {
    return empty_preview("dead")
  }
  let (v3_hit, ray) = raycast_active_world_v3(st, RAY_MAX_DIST)
  compute_placement_preview_with_ray(st, ray, v3_hit=Some(v3_hit))
}

///|
/// Computes placement preview reusing a precomputed player raycast hit (avoids duplicate DDA raycasts per frame).
fn compute_placement_preview_with_ray(
  st : EngineState,
  ray : @physics.RayHit,
  v3_hit? : V3RayHit? = None,
) -> PlacementPreview {
  if st.vitals.dead {
    return empty_preview("dead")
  }
  let p = st.player
  let w = st.world
  let slot = normalize_slot(p.selected_slot)
  let (item_key, item_name, bid, is_slab, is_cutting) : (
    String,
    String,
    Int32,
    Bool,
    Bool,
  ) = match st.inv.slots[slot] {
    Stack(it, c, _) if c > 0 =>
      (
        it.to_key(),
        it.display_name(),
        it.placeable_block(),
        it == @survival.MoonwoodSlab,
        it == @survival.StarrootCutting,
      )
    _ =>
      if !@survival.mode_consumes_placed(st.mode) {
        let hb = @physics.hotbar_block(slot)
        (@world.block_name(hb), @world.block_name(hb), hb, false, false)
      } else {
        ("", "", 0, false, false)
      }
  }
  if bid <= 0 {
    return empty_preview("not_placeable")
  }
  if !ray.hit {
    return empty_preview("no_target")
  }
  let (tx64, tz64, hx64, hz64) = match v3_hit {
    Some(vh) if vh.hit => (vh.px, vh.pz, vh.bx, vh.bz)
    _ =>
      (
        ray.px.to_int64(),
        ray.pz.to_int64(),
        ray.bx.to_int64(),
        ray.bz.to_int64(),
      )
  }
  let dx = (tx64 - hx64).to_int()
  let dy = ray.py - ray.by
  let dz = (tz64 - hz64).to_int()
  let face_name = face_name_from_delta(dx, dy, dz)
  let half_block_meta = if is_slab { if dy < 0 { 2 } else { 1 } } else { 0 }
  let torch_mount = if bid == @world.BLOCK_TORCH {
    @formal_kernels.torch_support_index(
      ray.bx - ray.px,
      ray.by - ray.py,
      ray.bz - ray.pz,
    )
  } else {
    -1
  }
  let shape = if is_slab {
    if half_block_meta == 2 {
      "upper_half"
    } else {
      "lower_half"
    }
  } else if is_cutting {
    "starroot_cutting"
  } else if bid == @world.BLOCK_TORCH {
    if torch_mount == 0 {
      "floor_torch"
    } else {
      "wall_torch"
    }
  } else if bid == @world.BLOCK_DOOR {
    "door"
  } else {
    "full"
  }
  let base : PlacementPreview = {
    active: true,
    item_key,
    item_name,
    block_id: bid,
    target_x: ray.px,
    target_y: ray.py,
    target_z: ray.pz,
    target_x64: tx64,
    target_z64: tz64,
    hit_x: ray.bx,
    hit_y: ray.by,
    hit_z: ray.bz,
    hit_x64: hx64,
    hit_z64: hz64,
    face_name,
    torch_mount,
    half_block_meta,
    shape,
    valid: false,
    reason: "ok",
  }
  if tx64 == hx64 && ray.py == ray.by && tz64 == hz64 {
    return { ..base, valid: false, reason: "occupied", }
  }
  if st.v3_mode_enabled {
    if ray.py < 1 || ray.py >= @world.CHUNK_H {
      return { ..base, valid: false, reason: "out_of_bounds", }
    }
    let existing_v3 = match v3_block_at(st, tx64, ray.py, tz64) {
      Some(b) => b
      None => return { ..base, valid: false, reason: "out_of_bounds", }
    }
    if existing_v3 != @world.BLOCK_AIR && existing_v3 != @world.BLOCK_WATER {
      return { ..base, valid: false, reason: "occupied", }
    }
    let bx_min = tx64.to_double()
    let bz_min = tz64.to_double()
    let by_min = ray.py.to_double()
    let overlaps = p.x + 0.3 > bx_min &&
      p.x - 0.3 < bx_min + 1.0 &&
      p.z + 0.3 > bz_min &&
      p.z - 0.3 < bz_min + 1.0 &&
      p.y + 1.8 > by_min &&
      p.y < by_min + 1.0
    if overlaps {
      return { ..base, valid: false, reason: "player_overlap", }
    }
    return { ..base, valid: true, reason: "ok", }
  }
  if ray.px < 0 ||
    ray.px >= @world.WORLD_W ||
    ray.py < 1 ||
    ray.py >= @world.WORLD_H ||
    ray.pz < 0 ||
    ray.pz >= @world.WORLD_D {
    return { ..base, valid: false, reason: "out_of_bounds", }
  }
  let existing = w.get_block(ray.px, ray.py, ray.pz)
  if existing != @world.BLOCK_AIR && existing != @world.BLOCK_WATER {
    return { ..base, valid: false, reason: "occupied", }
  }
  if bid == @world.BLOCK_TORCH {
    let support_id = w.get_block(ray.bx, ray.by, ray.bz)
    if existing != @world.BLOCK_AIR ||
      !@world.block_is_solid(support_id) ||
      @world.block_is_cutout(support_id) ||
      torch_mount < 0 {
      return { ..base, valid: false, reason: "unsupported_torch", }
    }
    return { ..base, valid: true, reason: "ok", }
  }
  if bid == @world.BLOCK_DOOR {
    if ray.py + 1 >= @world.WORLD_H {
      return { ..base, valid: false, reason: "out_of_bounds", }
    }
    let floor_id = w.get_block(ray.px, ray.py - 1, ray.pz)
    let floor_meta = w.get_meta(ray.px, ray.py - 1, ray.pz)
    let floor_solid = if @world.block_supports_door(floor_id, floor_meta) {
      1
    } else {
      0
    }
    let upper_cur = w.get_block(ray.px, ray.py + 1, ray.pz)
    let upper_open = if upper_cur == @world.BLOCK_AIR ||
      upper_cur == @world.BLOCK_WATER {
      1
    } else {
      0
    }
    if @formal_kernels.door_placement_valid(
        floor_solid,
        1,
        upper_open,
        ray.py,
        @world.WORLD_H,
      ) ==
      0 {
      return { ..base, valid: false, reason: "unsupported_door", }
    }
    if @physics.voxel_overlaps_player(p, ray.px, ray.py, ray.pz) ||
      @physics.voxel_overlaps_player(p, ray.px, ray.py + 1, ray.pz) {
      return { ..base, valid: false, reason: "obstructed", }
    }
    return { ..base, valid: true, reason: "ok", }
  }
  if is_cutting {
    let soil = w.get_block(ray.px, ray.py - 1, ray.pz)
    if existing != @world.BLOCK_AIR ||
      (soil != @world.BLOCK_DIRT && soil != @world.BLOCK_GRASS) {
      return { ..base, valid: false, reason: "needs_soil" }
    }
    return { ..base, valid: true, reason: "ok" }
  }
  if is_slab {
    if @physics.voxel_half_overlaps_player(
        p,
        ray.px,
        ray.py,
        ray.pz,
        half_block_meta == 2,
      ) {
      return { ..base, valid: false, reason: "obstructed", }
    }
    return { ..base, valid: true, reason: "ok", }
  }
  if @world.block_is_solid(bid) &&
    @physics.voxel_overlaps_player(p, ray.px, ray.py, ray.pz) {
    return { ..base, valid: false, reason: "obstructed", }
  }
  { ..base, valid: true, reason: "ok", }
}

///|
fn write_placement_preview_json(
  buf : StringBuilder,
  pv : PlacementPreview,
) -> Unit {
  buf.write_string("{\"active\":")
  buf.write_string(if pv.active { "true" } else { "false" })
  buf.write_string(",\"item\":")
  write_json_str(buf, pv.item_key)
  buf.write_string(",\"name\":")
  write_json_str(buf, pv.item_name)
  buf.write_string(",\"blockId\":")
  write_int(buf, pv.block_id)
  buf.write_string(",\"x\":")
  buf.write_string(pv.target_x64.to_string())
  buf.write_string(",\"y\":")
  write_int(buf, pv.target_y)
  buf.write_string(",\"z\":")
  buf.write_string(pv.target_z64.to_string())
  buf.write_string(",\"hitX\":")
  buf.write_string(pv.hit_x64.to_string())
  buf.write_string(",\"hitY\":")
  write_int(buf, pv.hit_y)
  buf.write_string(",\"hitZ\":")
  buf.write_string(pv.hit_z64.to_string())
  buf.write_string(",\"face\":")
  write_json_str(buf, pv.face_name)
  buf.write_string(",\"torchMount\":")
  write_int(buf, pv.torch_mount)
  buf.write_string(",\"halfMeta\":")
  write_int(buf, pv.half_block_meta)
  buf.write_string(",\"shape\":")
  write_json_str(buf, pv.shape)
  buf.write_string(",\"valid\":")
  buf.write_string(if pv.valid { "true" } else { "false" })
  buf.write_string(",\"reason\":")
  write_json_str(buf, pv.reason)
  buf.write_char('}')
}
