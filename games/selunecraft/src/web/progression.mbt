///|
#derive(Eq)
priv enum ProspectorStage {
  Supplies
  Smelt
  Craft
  Mine
  Complete
}

///|
priv struct ProspectorJourney {
  floor_y : Int32
  mut stage : ProspectorStage
}

///|
fn ProspectorStage::save_id(self : ProspectorStage) -> Int32 {
  match self {
    Supplies => 0
    Smelt => 1
    Craft => 2
    Mine => 3
    Complete => 4
  }
}

///|
fn decode_prospector_journey(value : Json) -> ProspectorJourney? {
  match value {
    Array(fields) if fields.length() == 2 =>
      match (json_exact_int(fields[0]), json_exact_int(fields[1])) {
        (Some(floor_y), Some(stage_id)) if floor_y >= @world.WATER_LEVEL &&
          floor_y < @world.WORLD_H - 4 => {
          let stage = match stage_id {
            0 => Supplies
            1 => Smelt
            2 => Craft
            3 => Mine
            4 => Complete
            _ => return None
          }
          Some({ floor_y, stage, })
        }
        _ => None
      }
    _ => None
  }
}

///|
fn ProspectorJourney::cache(self : ProspectorJourney) -> @survival.BlockPos {
  { x: 59, y: self.floor_y + 1, z: 60, }
}

///|
fn write_camp_voxel(
  w : @world.World,
  x : Int32,
  y : Int32,
  z : Int32,
  id : Int32,
) -> Unit {
  if w.get_block(x, y, z) != id {
    let _ = w.apply_saved_voxel(@world.world_voxel_index(x, y, z), id, 0)
  }
}

///|
/// The camp borders the east side of the shrine path. Keep the original world
/// generator as the save baseline so a missing camp flag preserves older terrain.
fn EngineState::place_prospector_camp(self : EngineState) -> Unit {
  let w = self.world
  let floor_y = (w.spawn_height(56, 59) - 1)
    .max(@world.WATER_LEVEL)
    .min(@world.WORLD_H - 5)
  let journey : ProspectorJourney = { floor_y, stage: Supplies, }
  let cache = journey.cache()
  let y = cache.y

  for z in 58..<=62 {
    for x in 57..<=63 {
      write_camp_voxel(w, x, floor_y, z, @world.BLOCK_COBBLESTONE)
      for dy in 0..<3 {
        write_camp_voxel(w, x, y + dy, z, @world.BLOCK_AIR)
      }
    }
  }
  write_camp_voxel(w, cache.x, y, cache.z, @world.BLOCK_CHEST)
  write_camp_voxel(w, 60, y, 60, @world.BLOCK_FURNACE)
  write_camp_voxel(w, 61, y, 60, @world.BLOCK_CRAFTING_TABLE)
  write_camp_voxel(w, 58, y, 61, @world.BLOCK_WOOD)
  write_camp_voxel(w, 58, y + 1, 61, @world.BLOCK_LANTERN)
  for z in 60..<=62 {
    write_camp_voxel(w, 63, y, z, @world.BLOCK_MOONSTEEL_ORE)
    write_camp_voxel(w, 63, y + 1, z, @world.BLOCK_MOONSTEEL_ORE)
    write_camp_voxel(w, 64, y, z, @world.BLOCK_STONE)
    write_camp_voxel(w, 64, y + 1, z, @world.BLOCK_STONE)
  }
  w.recompute_all_light()

  let chest = self.chests.get_or_create(cache)
  chest.slots[0] = Stack(RawMoonsteel, 6, 0)
  chest.slots[1] = Stack(Coal, 2, 0)
  chest.slots[2] = Stack(Stick, 4, 0)
  chest.slots[3] = Stack(GlowMutton, 2, 0)
  self.prospector_journey = Some(journey)
}

///|
fn is_moonsteel_capable_pickaxe(item : @survival.ItemId) -> Bool {
  match item {
    IronPickaxe | MoonsteelPickaxe | SilverfirePickaxe => true
    _ => false
  }
}

///|
fn slot_item_count(slot : @survival.Slot, item : @survival.ItemId) -> Int32 {
  match slot {
    Stack(it, c, _) if it == item => c
    _ => 0
  }
}

///|
///|
fn is_walkable_stand_pos(
  w : @world.World,
  x : Int32,
  y : Int32,
  z : Int32,
) -> Bool {
  if x < 1 ||
    x >= @world.WORLD_W - 1 ||
    y < 1 ||
    y >= @world.WORLD_H - 2 ||
    z < 1 ||
    z >= @world.WORLD_D - 1 {
    return false
  }
  w.is_solid_at(x, y - 1, z) &&
  !w.is_solid_at(x, y, z) &&
  !w.is_solid_at(x, y + 1, z) &&
  w.get_block(x, y, z) != @world.BLOCK_WATER
}

///|
/// True iff `(x, y, z)` has at least one exposed non-solid face AND a nearby walkable standing cell
/// (rejecting blocks sealed inside solid terrain or isolated pockets) (`SCG-007`).
fn is_block_exposed_and_accessible(
  w : @world.World,
  x : Int32,
  y : Int32,
  z : Int32,
) -> Bool {
  if x < 1 ||
    x >= @world.WORLD_W - 1 ||
    y < 1 ||
    y >= @world.WORLD_H - 1 ||
    z < 1 ||
    z >= @world.WORLD_D - 1 {
    return false
  }
  let has_open_face = !w.is_solid_at(x + 1, y, z) ||
    !w.is_solid_at(x - 1, y, z) ||
    !w.is_solid_at(x, y + 1, z) ||
    !w.is_solid_at(x, y - 1, z) ||
    !w.is_solid_at(x, y, z + 1) ||
    !w.is_solid_at(x, y, z - 1)
  if !has_open_face {
    return false
  }
  for dz in -2..<=2 {
    for dx in -2..<=2 {
      for dy in -2..<=2 {
        if is_walkable_stand_pos(w, x + dx, y + dy, z + dz) {
          return true
        }
      }
    }
  }
  false
}

///|
/// Finds the nearest exposed, accessible block matching `id1` or `id2` within `radius` around `(cx, cy, cz)`.
fn find_nearest_exposed_block(
  w : @world.World,
  cx : Int32,
  cy : Int32,
  cz : Int32,
  id1 : Int32,
  id2 : Int32,
  radius : Int32,
) -> @survival.BlockPos? {
  let min_x = (cx - radius).max(1)
  let max_x = (cx + radius).min(@world.WORLD_W - 2)
  let min_z = (cz - radius).max(1)
  let max_z = (cz + radius).min(@world.WORLD_D - 2)
  let mut best : @survival.BlockPos? = None
  let mut best_d2 = 1_000_000_000
  for z in min_z..<=max_z {
    for x in min_x..<=max_x {
      for y in 1..<(@world.WORLD_H - 1) {
        let b = w.get_block(x, y, z)
        if b == id1 || b == id2 {
          let dx = x - cx
          let dy = y - cy
          let dz = z - cz
          let d2 = dx * dx + dy * dy + dz * dz
          if d2 < best_d2 && is_block_exposed_and_accessible(w, x, y, z) {
            best_d2 = d2
            best = Some({ x, y, z, })
          }
        }
      }
    }
  }
  best
}

///|
/// True iff a dropped or pending item at `(x, y, z)` lies in finite open air,
/// within reachable distance of the player, and adjacent to a walkable standing cell
/// (rejecting items buried in solid stone, sealed underground, or far away) (`SCG-007`).
fn EngineState::is_drop_accessible(
  self : EngineState,
  x : Double,
  y : Double,
  z : Double,
) -> Bool {
  if x.is_nan() ||
    x.is_inf() ||
    y.is_nan() ||
    y.is_inf() ||
    z.is_nan() ||
    z.is_inf() {
    return false
  }
  let dx = x - self.player.x
  let dy = y - self.player.y
  let dz = z - self.player.z
  if dx * dx + dz * dz > 24.0 * 24.0 || dy.abs() > 16.0 {
    return false
  }
  let ix = @math.floor(x).to_int()
  let iy = @math.floor(y).to_int()
  let iz = @math.floor(z).to_int()
  !self.world.is_solid_at(ix, iy, iz) &&
  is_block_exposed_and_accessible(self.world, ix, iy, iz)
}

///|
/// Counts only ACTUALLY accessible items (`SCG-007`): player inventory/cursor/craft grid,
/// intact exposed chests and furnaces, nearby non-buried world drops, and reachable drainable pending loot.
fn EngineState::total_accessible_count(
  self : EngineState,
  item : @survival.ItemId,
) -> Int32 {
  let mut total = self.inv.total_count(item)
  total = total + slot_item_count(self.inv.cursor, item)
  for i in 0..<@survival.CRAFT_GRID_SLOTS {
    total = total + slot_item_count(self.inv.craft_grid[i], item)
  }
  for entry in self.chests.chests {
    let (pos, cont) = entry
    if self.world.get_block(pos.x, pos.y, pos.z) == @world.BLOCK_CHEST &&
      is_block_exposed_and_accessible(self.world, pos.x, pos.y, pos.z) {
      total = total + cont.total_count(item)
    }
  }
  for entry in self.furnaces.furnaces {
    let (pos, furn) = entry
    if self.world.get_block(pos.x, pos.y, pos.z) == @world.BLOCK_FURNACE &&
      is_block_exposed_and_accessible(self.world, pos.x, pos.y, pos.z) {
      total = total + slot_item_count(furn.input, item)
      total = total + slot_item_count(furn.output, item)
    }
  }
  // Only count world item drops that are in open air and reachable from the player
  for i in 0..<@entities.MAX_ITEMS {
    match self.entities.items[i] {
      Some(ent) if ent.item == item && ent.count > 0 =>
        if self.is_drop_accessible(ent.x, ent.y, ent.z) {
          total = total + ent.count
        }
      _ => ()
    }
  }
  // Pending loot is only accessible if the world item pool has free space to drain it
  // AND each pending drop's position is actually in open air and reachable (not buried)
  if self.entities.item_count < @entities.MAX_ITEMS {
    for d in self.entities.pending_loot {
      if d.item == item &&
        d.count > 0 &&
        self.is_drop_accessible(d.x, d.y, d.z) {
        total = total + d.count
      }
    }
  }
  total
}

///|
/// Computes total usable furnace burn duration (ms) from accessible fuels and active/loaded
/// intact furnaces, reserving 2 sticks needed to craft the recovery pickaxe (`SCG-007`).
fn EngineState::accessible_fuel_ms(self : EngineState) -> Int32 {
  let mut ms = self.total_accessible_count(Coal) * 80000
  ms = ms +
    (
      self.total_accessible_count(Wood) +
      self.total_accessible_count(SilverpineLog) +
      self.total_accessible_count(Planks)
    ) *
    15000
  let spare_sticks = (self.total_accessible_count(Stick) - 2).max(0)
  ms = ms + spare_sticks * 5000
  for entry in self.furnaces.furnaces {
    let (pos, furn) = entry
    if self.world.get_block(pos.x, pos.y, pos.z) == @world.BLOCK_FURNACE &&
      is_block_exposed_and_accessible(self.world, pos.x, pos.y, pos.z) {
      ms = ms + furn.burn_left_ms
      match furn.fuel {
        Stack(it, c, _) if c > 0 => ms = ms + it.fuel_burn_ms() * c
        _ => ()
      }
    }
  }
  ms
}

///|
fn find_reachable_fixture(
  st : EngineState,
  preferred : @survival.BlockPos,
  block_id : Int32,
) -> @survival.BlockPos? {
  if st.world.get_block(preferred.x, preferred.y, preferred.z) == block_id &&
    is_block_exposed_and_accessible(
      st.world,
      preferred.x,
      preferred.y,
      preferred.z,
    ) {
    return Some(preferred)
  }
  let px = @math.floor(st.player.x).to_int()
  let py = @math.floor(st.player.y).to_int()
  let pz = @math.floor(st.player.z).to_int()
  find_nearest_exposed_block(st.world, px, py, pz, block_id, block_id, 24)
}

///|
fn find_reachable_iron_ore(st : EngineState) -> @survival.BlockPos? {
  let px = @math.floor(st.player.x).to_int()
  let py = @math.floor(st.player.y).to_int()
  let pz = @math.floor(st.player.z).to_int()
  match
    find_nearest_exposed_block(
      st.world,
      px,
      py,
      pz,
      @world.BLOCK_IRON_ORE,
      @world.BLOCK_IRON_ORE,
      24,
    ) {
    Some(pos) => return Some(pos)
    None => ()
  }
  // Check the guaranteed walkable Marked Prospect Cave iron deposit before wide scan
  if st.expeditions is Some(ex) {
    let dep_x = ex.prospect_cave.deposit_x
    let dep_y = ex.prospect_cave.deposit_y
    let dep_z = ex.prospect_cave.deposit_z - 1
    for ox in -1..<=1 {
      for oy in 0..<=1 {
        let ix = dep_x + ox
        let iy = dep_y + oy
        if st.world.get_block(ix, iy, dep_z) == @world.BLOCK_IRON_ORE &&
          is_block_exposed_and_accessible(st.world, ix, iy, dep_z) {
          return Some({ x: ix, y: iy, z: dep_z, })
        }
      }
    }
  }
  find_nearest_exposed_block(
    st.world,
    px,
    py,
    pz,
    @world.BLOCK_IRON_ORE,
    @world.BLOCK_IRON_ORE,
    48,
  )
}

///|
fn recover_table_prereq(
  st : EngineState,
  px : Int32,
  py : Int32,
  pz : Int32,
  has_table_item : Bool,
  planks_equiv : Int32,
  purpose : String,
) -> (String, String, @survival.BlockPos?) {
  if has_table_item {
    return (
      "recover_place_table",
      "Iron recovery: Place your Crafting Table to " + purpose,
      None,
    )
  }
  if planks_equiv >= 4 {
    return (
      "recover_craft_table",
      "Iron recovery: Craft and place a Crafting Table (4 Planks) to " +
      purpose,
      None,
    )
  }
  let wood_target = find_nearest_exposed_block(
    st.world,
    px,
    py,
    pz,
    @world.BLOCK_WOOD,
    @world.BLOCK_SILVERPINE_LOG,
    32,
  )
  (
    "recover_gather_wood",
    "Iron recovery: Gather Wood to craft a Crafting Table and " + purpose,
    wood_target,
  )
}

///|
fn recover_wood_pickaxe_prereq(
  st : EngineState,
  px : Int32,
  py : Int32,
  pz : Int32,
  table_pos : @survival.BlockPos?,
  has_table_item : Bool,
  planks_equiv : Int32,
  sticks : Int32,
) -> (String, String, @survival.BlockPos?) {
  match table_pos {
    None =>
      recover_table_prereq(
        st,
        px,
        py,
        pz,
        has_table_item,
        planks_equiv,
        "craft a Wood Pickaxe.",
      )
    Some(tp) => {
      let need_stick_planks = if sticks >= 2 { 0 } else { 2 }
      if planks_equiv >= 3 + need_stick_planks {
        (
          "recover_craft_wood_pickaxe",
          "Iron recovery: Craft a Wood Pickaxe (3 Planks + 2 Sticks) at the crafting table to mine Cobblestone.",
          Some(tp),
        )
      } else {
        let wood_target = find_nearest_exposed_block(
          st.world,
          px,
          py,
          pz,
          @world.BLOCK_WOOD,
          @world.BLOCK_SILVERPINE_LOG,
          32,
        )
        (
          "recover_gather_wood",
          "Iron recovery: Gather Wood (bare hands) to craft Planks, Sticks, and a Wood Pickaxe.",
          wood_target,
        )
      }
    }
  }
}

///|
fn EngineState::has_eligible_moonsteel_pickaxe_in_inv(
  self : EngineState,
) -> Bool {
  self.inv.total_count(MoonsteelPickaxe) > 0 ||
  self.inv.total_count(IronPickaxe) > 0 ||
  self.inv.total_count(SilverfirePickaxe) > 0 ||
  (match self.inv.cursor {
    Stack(it, c, _) if c > 0 && is_moonsteel_capable_pickaxe(it) => true
    _ => false
  })
}

///|
fn EngineState::has_eligible_moonsteel_pickaxe_anywhere(
  self : EngineState,
) -> Bool {
  self.total_accessible_count(MoonsteelPickaxe) > 0 ||
  self.total_accessible_count(IronPickaxe) > 0 ||
  self.total_accessible_count(SilverfirePickaxe) > 0
}

///|
fn EngineState::observe_prospector_inventory(self : EngineState) -> Unit {
  if self.prospector_journey is Some(journey) {
    match journey.stage {
      Supplies | Smelt if self.inv.total_count(MoonsteelIngot) >= 3 =>
        journey.stage = Craft
      Supplies if self.inv.total_count(RawMoonsteel) >= 3 &&
        self.inv.total_count(Coal) >= 1 &&
        self.inv.total_count(Stick) >= 2 => journey.stage = Smelt
      _ => ()
    }
    if journey.stage != Complete && self.has_eligible_moonsteel_pickaxe_in_inv() {
      journey.stage = Mine
    }
  }
}

///|
fn EngineState::observe_prospector_craft(self : EngineState) -> Unit {
  if self.prospector_journey is Some(journey) &&
    journey.stage != Complete &&
    self.has_eligible_moonsteel_pickaxe_in_inv() {
    journey.stage = Mine
  }
}

///|
fn EngineState::observe_prospector_mining(
  self : EngineState,
  block : Int32,
  drops : Array[@survival.ItemDrop],
) -> Unit {
  if self.prospector_journey is Some(journey) &&
    journey.stage != Complete &&
    block == @world.BLOCK_MOONSTEEL_ORE &&
    !drops.is_empty() {
    journey.stage = Complete
    self.set_hud_message(
      "Prospector's Camp complete. You can now mine Moonsteel and Tears Crystal.",
    )
  }
}

///|
/// Computes the live objective stage, hint, and waypoint, automatically substituting
/// an obtainable iron recovery step whenever a tracked objective loses its Moonsteel
/// pickaxe or camp prerequisites (`SCG-002`, `SCG-007`).
fn compute_prospector_display(
  st : EngineState,
  journey : ProspectorJourney,
) -> (String, String, @survival.BlockPos?) {
  let y = journey.floor_y + 1
  if journey.stage == Complete {
    return (
      "complete",
      "Your pickaxe can mine Moonsteel ore and Tears Crystal.",
      None,
    )
  }
  let has_pick_inv = st.has_eligible_moonsteel_pickaxe_in_inv()
  let has_pick_any = st.has_eligible_moonsteel_pickaxe_anywhere()
  if has_pick_inv {
    return (
      "mine",
      "Equip your Iron or Moonsteel Pickaxe. Mine the exposed Moonsteel vein.",
      Some({ x: 63, y, z: 61, }),
    )
  }
  let moonsteel_ingots = st.total_accessible_count(MoonsteelIngot)
  let raw_moonsteel = st.total_accessible_count(RawMoonsteel)
  let moonsteel_path_available = has_pick_any ||
    moonsteel_ingots >= 3 ||
    moonsteel_ingots + raw_moonsteel >= 3
  if !moonsteel_path_available {
    // Tracked objective lost its Moonsteel prerequisites -> walk the full obtainable
    // prerequisite chain (wood/table -> wood pickaxe -> cobble -> stone pickaxe ->
    // exposed iron ore -> fuel + reachable furnace -> iron pickaxe) (`SCG-007`).
    let px = @math.floor(st.player.x).to_int()
    let py = @math.floor(st.player.y).to_int()
    let pz = @math.floor(st.player.z).to_int()
    let iron_ingots_any = st.total_accessible_count(IronIngot)
    let raw_iron_any = st.total_accessible_count(RawIron)
    let sticks = st.total_accessible_count(Stick)
    let logs = st.total_accessible_count(Wood) +
      st.total_accessible_count(SilverpineLog)
    let planks_equiv = st.total_accessible_count(Planks) + logs * 4
    let cobble = st.total_accessible_count(Cobblestone)
    let has_table_item = st.total_accessible_count(CraftingTable) > 0
    let has_furnace_item = st.total_accessible_count(Furnace) > 0
    let table_pos = find_reachable_fixture(
      st,
      { x: 61, y, z: 60, },
      @world.BLOCK_CRAFTING_TABLE,
    )
    let furnace_pos = find_reachable_fixture(
      st,
      { x: 60, y, z: 60, },
      @world.BLOCK_FURNACE,
    )
    let has_stone_pick = st.total_accessible_count(StonePickaxe) > 0 ||
      has_pick_any
    let has_wood_pick = st.total_accessible_count(WoodPickaxe) > 0 ||
      has_stone_pick

    if iron_ingots_any >= 3 {
      if sticks < 2 && planks_equiv < 2 {
        let wood_target = find_nearest_exposed_block(
          st.world,
          px,
          py,
          pz,
          @world.BLOCK_WOOD,
          @world.BLOCK_SILVERPINE_LOG,
          32,
        )
        return (
          "recover_gather_wood",
          "Iron recovery: Gather Wood to craft 2 Sticks for an Iron Pickaxe.",
          wood_target,
        )
      }
      match table_pos {
        None =>
          return recover_table_prereq(
            st,
            px,
            py,
            pz,
            has_table_item,
            planks_equiv,
            "craft an Iron Pickaxe.",
          )
        Some(tp) =>
          return (
            "recover_craft_iron",
            "Iron recovery: Craft an Iron Pickaxe (3 Iron Ingots + 2 Sticks) at the crafting table to mine Moonsteel.",
            Some(tp),
          )
      }
    } else if iron_ingots_any + raw_iron_any >= 3 {
      let needed_smelts = (3 - iron_ingots_any).max(1)
      match furnace_pos {
        None =>
          if has_furnace_item {
            return (
              "recover_place_furnace",
              "Iron recovery: Place your Furnace to smelt Raw Iron into Iron Ingots.",
              None,
            )
          } else if cobble >= 8 {
            match table_pos {
              Some(tp) =>
                return (
                  "recover_craft_furnace",
                  "Iron recovery: Craft a Furnace (8 Cobblestone) at the crafting table to smelt Raw Iron.",
                  Some(tp),
                )
              None =>
                return recover_table_prereq(
                  st,
                  px,
                  py,
                  pz,
                  has_table_item,
                  planks_equiv,
                  "craft a Furnace.",
                )
            }
          } else if has_wood_pick {
            let stone_target = find_nearest_exposed_block(
              st.world,
              px,
              py,
              pz,
              @world.BLOCK_STONE,
              @world.BLOCK_COBBLESTONE,
              32,
            )
            return (
              "recover_mine_cobble",
              "Iron recovery: Mine 8 Cobblestone to craft a Furnace for smelting Raw Iron.",
              stone_target,
            )
          } else {
            return recover_wood_pickaxe_prereq(
              st, px, py, pz, table_pos, has_table_item, planks_equiv, sticks,
            )
          }
        Some(fp) => {
          if st.accessible_fuel_ms() < needed_smelts * 10000 {
            let wood_target = find_nearest_exposed_block(
              st.world,
              px,
              py,
              pz,
              @world.BLOCK_WOOD,
              @world.BLOCK_SILVERPINE_LOG,
              32,
            )
            let fuel_target = if has_wood_pick {
              match
                find_nearest_exposed_block(
                  st.world,
                  px,
                  py,
                  pz,
                  @world.BLOCK_COAL_ORE,
                  @world.BLOCK_COAL_ORE,
                  24,
                ) {
                Some(cp) => Some(cp)
                None => wood_target
              }
            } else {
              wood_target
            }
            return (
              "recover_gather_fuel",
              "Iron recovery: Gather Wood or mine Coal for furnace fuel before smelting Raw Iron.",
              fuel_target,
            )
          }
          return (
            "recover_smelt_iron",
            "Iron recovery: Smelt 3 Raw Iron in the furnace to make Iron Ingots for an Iron Pickaxe.",
            Some(fp),
          )
        }
      }
    } else {
      if !has_stone_pick {
        if cobble >= 3 {
          if sticks < 2 && planks_equiv < 2 {
            let wood_target = find_nearest_exposed_block(
              st.world,
              px,
              py,
              pz,
              @world.BLOCK_WOOD,
              @world.BLOCK_SILVERPINE_LOG,
              32,
            )
            return (
              "recover_gather_wood",
              "Iron recovery: Gather Wood to craft 2 Sticks for a Stone Pickaxe.",
              wood_target,
            )
          }
          match table_pos {
            None =>
              return recover_table_prereq(
                st,
                px,
                py,
                pz,
                has_table_item,
                planks_equiv,
                "craft a Stone Pickaxe.",
              )
            Some(tp) =>
              return (
                "recover_craft_stone_pickaxe",
                "Iron recovery: Craft a Stone Pickaxe (3 Cobblestone + 2 Sticks) at the crafting table before mining Iron Ore.",
                Some(tp),
              )
          }
        } else if has_wood_pick {
          let stone_target = find_nearest_exposed_block(
            st.world,
            px,
            py,
            pz,
            @world.BLOCK_STONE,
            @world.BLOCK_COBBLESTONE,
            32,
          )
          return (
            "recover_mine_cobble",
            "Iron recovery: Mine 3 Cobblestone with your Wood Pickaxe to craft a Stone Pickaxe.",
            stone_target,
          )
        } else {
          return recover_wood_pickaxe_prereq(
            st, px, py, pz, table_pos, has_table_item, planks_equiv, sticks,
          )
        }
      }
      match find_reachable_iron_ore(st) {
        Some(iron_target) =>
          return (
            "recover_mine_iron",
            "Iron recovery: Mine 3 Iron Ore with a Stone Pickaxe, smelt Iron Ingots, and craft an Iron Pickaxe to mine Moonsteel.",
            Some(iron_target),
          )
        None => {
          let dig_target = find_nearest_exposed_block(
            st.world,
            px,
            py,
            pz,
            @world.BLOCK_STONE,
            @world.BLOCK_COBBLESTONE,
            24,
          )
          return (
            "recover_expose_iron",
            "Iron recovery: Explore or dig down with your Stone Pickaxe to expose an Iron Ore vein.",
            dig_target,
          )
        }
      }
    }
  }
  match journey.stage {
    Supplies =>
      (
        "supplies",
        "Right-click the camp chest. Take raw Moonsteel, coal and sticks.",
        Some(journey.cache()),
      )
    Smelt =>
      (
        "smelt",
        "Put 3 raw Moonsteel and coal in the furnace. Take 3 ingots from the output.",
        Some({ x: 60, y, z: 60, }),
      )
    Craft =>
      (
        "craft",
        "At the crafting table, fill the top row with ingots and stack two sticks down the center.",
        Some({ x: 61, y, z: 60, }),
      )
    Mine =>
      (
        "mine",
        "Equip your Moonsteel Pickaxe. Hold left-click to mine the exposed Moonsteel vein.",
        Some({ x: 63, y, z: 61, }),
      )
    Complete =>
      (
        "complete",
        "Your Moonsteel Pickaxe can mine Moonsteel ore and Tears Crystal.",
        None,
      )
  }
}

///|
fn compute_return_bearing_rad(
  st : EngineState,
  target_x : Double,
  target_z : Double,
) -> Double {
  @math.atan2(st.player.x - target_x, target_z - st.player.z) + st.player.yaw
}

///|
fn resolve_return_beacon(
  st : EngineState,
) -> (String, String, String, Double, Double, Double)? {
  if !st.shrine_bearing_enabled {
    return None
  }
  if st.active_beacon_target != "" && st.active_beacon_target != "shrine" {
    for out in st.outposts {
      if out.name == st.active_beacon_target {
        let rep = @world.validate_shelter_room(st.world, out.x, out.y, out.z)
        return Some(
          (
            out.name,
            "return_outpost",
            "Outpost (" + rep.status + ") · Return marker (V to hide/show)",
            out.x.to_double() + 0.5,
            out.y.to_double() + 0.5,
            out.z.to_double() + 0.5,
          ),
        )
      }
    }
  }
  let sy = st.world.spawn_height(56, 56).to_double() + 1.0
  Some(
    (
      "Moonstone Shrine", "return_shrine", "Return bearing to Moonstone Shrine (V to hide/show)",
      56.5, sy, 56.5,
    ),
  )
}

///|
///|
/// Serializes the active shrine/outpost return bearing target object (`SCG-008`, `SCG-009`),
/// or `null` when the shrine bearing is disabled. Exposed unconditionally whenever enabled.
fn write_shrine_target_json(buf : StringBuilder, st : EngineState) -> Unit {
  match resolve_return_beacon(st) {
    Some((title, stage, hint, tx, ty, tz)) => {
      let dx = tx - st.player.x
      let dz = tz - st.player.z
      let br = compute_return_bearing_rad(st, tx, tz)
      buf.write_string("{\"enabled\":true,\"title\":")
      write_json_str(buf, title)
      buf.write_string(",\"stage\":")
      write_json_str(buf, stage)
      buf.write_string(",\"hint\":")
      write_json_str(buf, hint)
      buf.write_string(",\"x\":")
      write_json_num3(buf, tx)
      buf.write_string(",\"y\":")
      write_json_num3(buf, ty)
      buf.write_string(",\"z\":")
      write_json_num3(buf, tz)
      buf.write_string(",\"distance\":")
      write_json_num3(buf, (dx * dx + dz * dz).sqrt())
      buf.write_string(",\"bearingRad\":")
      write_json_num3(buf, br)
      buf.write_char('}')
    }
    None => buf.write_string("null")
  }
}

///|
fn write_objective_target_json(
  buf : StringBuilder,
  st : EngineState,
  location : @survival.BlockPos?,
) -> Unit {
  match location {
    Some(pos) => {
      let x = pos.x.to_double() + 0.5
      let z = pos.z.to_double() + 0.5
      let dx = x - st.player.x
      let dz = z - st.player.z
      let br = compute_return_bearing_rad(st, x, z)
      buf.write_string("{\"x\":")
      write_json_num3(buf, x)
      buf.write_string(",\"y\":")
      write_json_num3(buf, pos.y.to_double() + 0.5)
      buf.write_string(",\"z\":")
      write_json_num3(buf, z)
      buf.write_string(",\"distance\":")
      write_json_num3(buf, (dx * dx + dz * dz).sqrt())
      buf.write_string(",\"bearingRad\":")
      write_json_num3(buf, br)
      buf.write_char('}')
    }
    None => buf.write_string("null")
  }
}

///|
fn write_prospector_hud(buf : StringBuilder, st : EngineState) -> Unit {
  buf.write_string(",\"progression\":")
  match st.prospector_journey {
    Some(journey) if journey.stage != Complete => {
      let (stage, hint, location) = compute_prospector_display(st, journey)
      let beacon_opt = resolve_return_beacon(st)
      buf.write_string("{\"title\":\"Prospector's Camp\",\"stage\":")
      write_json_str(buf, stage)
      match beacon_opt {
        Some((_, b_stage, _, _, _, _)) => {
          buf.write_string(",\"beaconStage\":")
          write_json_str(buf, b_stage)
        }
        None => ()
      }
      buf.write_string(",\"hint\":")
      write_json_str(buf, hint)
      buf.write_string(",\"complete\":false")
      match location {
        Some(pos) => {
          let x = pos.x.to_double() + 0.5
          let z = pos.z.to_double() + 0.5
          let dx = x - st.player.x
          let dz = z - st.player.z
          let br = compute_return_bearing_rad(st, x, z)
          buf.write_string(",\"x\":")
          write_json_num3(buf, x)
          buf.write_string(",\"y\":")
          write_json_num3(buf, pos.y.to_double() + 0.5)
          buf.write_string(",\"z\":")
          write_json_num3(buf, z)
          buf.write_string(",\"distance\":")
          write_json_num3(buf, (dx * dx + dz * dz).sqrt())
          buf.write_string(",\"bearingRad\":")
          write_json_num3(buf, br)
        }
        None =>
          buf.write_string(
            ",\"x\":null,\"y\":null,\"z\":null,\"distance\":null,\"bearingRad\":null",
          )
      }
      buf.write_string(",\"shrineTarget\":")
      write_shrine_target_json(buf, st)
      buf.write_string(",\"objectiveTarget\":")
      write_objective_target_json(buf, st, location)
      buf.write_char('}')
    }
    Some(_) =>
      // Camp complete: preserve `stage: "complete"` while exposing persistent return bearing (`SCG-008`, `SCG-009`)
      match resolve_return_beacon(st) {
        Some((title, beacon_stage, hint, tx, ty, tz)) => {
          let dx = tx - st.player.x
          let dz = tz - st.player.z
          let br = compute_return_bearing_rad(st, tx, tz)
          buf.write_string("{\"title\":")
          write_json_str(buf, title)
          buf.write_string(",\"stage\":\"complete\",\"beaconStage\":")
          write_json_str(buf, beacon_stage)
          buf.write_string(",\"hint\":")
          write_json_str(buf, hint)
          buf.write_string(",\"complete\":true,\"x\":")
          write_json_num3(buf, tx)
          buf.write_string(",\"y\":")
          write_json_num3(buf, ty)
          buf.write_string(",\"z\":")
          write_json_num3(buf, tz)
          buf.write_string(",\"distance\":")
          write_json_num3(buf, (dx * dx + dz * dz).sqrt())
          buf.write_string(",\"bearingRad\":")
          write_json_num3(buf, br)
          buf.write_string(",\"shrineTarget\":")
          write_shrine_target_json(buf, st)
          buf.write_char('}')
        }
        None =>
          buf.write_string(
            "{\"title\":\"Prospector's Camp\",\"stage\":\"complete\",\"hint\":\"Your pickaxe can mine Moonsteel ore and Tears Crystal.\",\"complete\":true,\"x\":null,\"y\":null,\"z\":null,\"distance\":null,\"bearingRad\":null,\"shrineTarget\":null}",
          )
      }
    None =>
      // Survival world without camp journey: still provide shrine/outpost return bearing (`SCG-008`, `SCG-009`)
      if st.mode == Survival {
        match resolve_return_beacon(st) {
          Some((title, stage, hint, tx, ty, tz)) => {
            let dx = tx - st.player.x
            let dz = tz - st.player.z
            let br = compute_return_bearing_rad(st, tx, tz)
            buf.write_string("{\"title\":")
            write_json_str(buf, title)
            buf.write_string(",\"stage\":")
            write_json_str(buf, stage)
            buf.write_string(",\"hint\":")
            write_json_str(buf, hint)
            buf.write_string(",\"complete\":false,\"x\":")
            write_json_num3(buf, tx)
            buf.write_string(",\"y\":")
            write_json_num3(buf, ty)
            buf.write_string(",\"z\":")
            write_json_num3(buf, tz)
            buf.write_string(",\"distance\":")
            write_json_num3(buf, (dx * dx + dz * dz).sqrt())
            buf.write_string(",\"bearingRad\":")
            write_json_num3(buf, br)
            buf.write_string(",\"shrineTarget\":")
            write_shrine_target_json(buf, st)
            buf.write_char('}')
          }
          None => buf.write_string("null")
        }
      } else {
        buf.write_string("null")
      }
  }
}
