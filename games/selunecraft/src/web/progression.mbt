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
  }
}

///|
fn EngineState::observe_prospector_craft(self : EngineState) -> Unit {
  if self.prospector_journey is Some(journey) &&
    journey.stage != Complete &&
    self.inv.total_count(MoonsteelPickaxe) > 0 {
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
    journey.stage == Mine &&
    block == @world.BLOCK_MOONSTEEL_ORE &&
    !drops.is_empty() {
    journey.stage = Complete
    self.set_hud_message(
      "Prospector's Camp complete. You can now mine Moonsteel and Tears Crystal.",
    )
  }
}

///|
fn write_prospector_hud(buf : StringBuilder, st : EngineState) -> Unit {
  buf.write_string(",\"progression\":")
  guard st.prospector_journey is Some(journey) else {
    buf.write_string("null")
    return
  }
  let y = journey.floor_y + 1
  let (stage, hint, location) : (String, String, @survival.BlockPos?) = match
    journey.stage {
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
  buf.write_string("{\"title\":\"Prospector's Camp\",\"stage\":")
  write_json_str(buf, stage)
  buf.write_string(",\"hint\":")
  write_json_str(buf, hint)
  buf.write_string(",\"complete\":")
  buf.write_string(if journey.stage == Complete { "true" } else { "false" })
  match location {
    Some(pos) => {
      let x = pos.x.to_double() + 0.5
      let z = pos.z.to_double() + 0.5
      let dx = x - st.player.x
      let dz = z - st.player.z
      buf.write_string(",\"x\":")
      write_json_num3(buf, x)
      buf.write_string(",\"y\":")
      write_json_num3(buf, pos.y.to_double() + 0.5)
      buf.write_string(",\"z\":")
      write_json_num3(buf, z)
      buf.write_string(",\"distance\":")
      write_json_num3(buf, (dx * dx + dz * dz).sqrt())
    }
    None =>
      buf.write_string(",\"x\":null,\"y\":null,\"z\":null,\"distance\":null")
  }
  buf.write_char('}')
}
