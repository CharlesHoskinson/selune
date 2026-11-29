///|
/// Chunk and world dimensions (`GAME-CONTRACT.md` & SelûneCraft v2 spec).
pub const CHUNK_W : Int = 16

///|
pub const CHUNK_H : Int = 48

///|
pub const CHUNK_D : Int = 16

///|
pub const WORLD_CHUNKS_X : Int = 7

///|
pub const WORLD_CHUNKS_Z : Int = 7

///|
pub const WORLD_W : Int = 112

///|
pub const WORLD_H : Int = 48

///|
pub const WORLD_D : Int = 112

///|
pub const WATER_LEVEL : Int = 14

///|
/// Total number of registered v2 block IDs (`0..31`).
pub const BLOCK_COUNT : Int = 32

///|
pub const MAX_BLOCK_ID : Int = 31

///|
/// Block IDs (`0..31`): 0..12 preserved from v1, 13..31 added in v2 (SC2-010, SC2-011).
pub const BLOCK_AIR : Int = 0

///|
pub const BLOCK_GRASS : Int = 1

///|
pub const BLOCK_DIRT : Int = 2

///|
pub const BLOCK_STONE : Int = 3

///|
pub const BLOCK_SAND : Int = 4

///|
pub const BLOCK_WATER : Int = 5

///|
pub const BLOCK_WOOD : Int = 6

///|
pub const BLOCK_LEAVES : Int = 7

///|
pub const BLOCK_MARBLE : Int = 8

///|
pub const BLOCK_GLASS : Int = 9

///|
pub const BLOCK_LANTERN : Int = 10

///|
pub const BLOCK_TEARS_CRYSTAL : Int = 11

///|
pub const BLOCK_BEDROCK : Int = 12

///|
pub const BLOCK_COBBLESTONE : Int = 13

///|
pub const BLOCK_PLANKS : Int = 14

///|
pub const BLOCK_COAL_ORE : Int = 15

///|
pub const BLOCK_IRON_ORE : Int = 16

///|
pub const BLOCK_MOONSTEEL_ORE : Int = 17

///|
pub const BLOCK_CRAFTING_TABLE : Int = 18

///|
pub const BLOCK_FURNACE : Int = 19

///|
pub const BLOCK_CHEST : Int = 20

///|
pub const BLOCK_TORCH : Int = 21

///|
pub const BLOCK_DOOR : Int = 22

///|
pub const BLOCK_SNOW : Int = 23

///|
pub const BLOCK_SILVERPINE_LOG : Int = 24

///|
pub const BLOCK_SILVERPINE_LEAVES : Int = 25

///|
pub const BLOCK_CANYON_SANDSTONE : Int = 26

///|
pub const BLOCK_STARLIGHT_SAND : Int = 27

///|
pub const BLOCK_GLOW_CACTUS : Int = 28

///|
pub const BLOCK_MOONFLOWER : Int = 29

///|
pub const BLOCK_STARROOT : Int = 30

///|
pub const BLOCK_GLOW_WOOL : Int = 31

///|
/// Preferred tool category for mining speedups (`0=none, 1=pickaxe, 2=axe, 3=shovel`).
pub const TOOL_KIND_NONE : Int = 0

///|
pub const TOOL_KIND_PICKAXE : Int = 1

///|
pub const TOOL_KIND_AXE : Int = 2

///|
pub const TOOL_KIND_SHOVEL : Int = 3

///|
/// Whether block `id` is solid by default (ignoring open-door metadata).
pub fn block_is_solid(id : Int) -> Bool {
  id > 0 &&
  id <= MAX_BLOCK_ID &&
  id != BLOCK_WATER &&
  id != BLOCK_TORCH &&
  id != BLOCK_MOONFLOWER &&
  id != BLOCK_STARROOT
}

///|
/// Whether block `(id, meta)` collides with AABBs: open doors (`meta & 1 != 0`) are non-solid.
pub fn block_is_solid_with_meta(id : Int, meta : Int) -> Bool {
  if id == BLOCK_DOOR {
    (meta & 1) == 0
  } else {
    block_is_solid(id)
  }
}

///|
/// Whether block `id` fully occludes neighbor faces and blocks light propagation.
pub fn block_is_opaque(id : Int) -> Bool {
  id > 0 &&
  id <= MAX_BLOCK_ID &&
  id != BLOCK_WATER &&
  id != BLOCK_LEAVES &&
  id != BLOCK_SILVERPINE_LEAVES &&
  id != BLOCK_GLASS &&
  id != BLOCK_TORCH &&
  id != BLOCK_DOOR &&
  id != BLOCK_MOONFLOWER &&
  id != BLOCK_STARROOT
}

///|
pub fn block_is_transparent(id : Int) -> Bool {
  id == BLOCK_WATER ||
  id == BLOCK_LEAVES ||
  id == BLOCK_SILVERPINE_LEAVES ||
  id == BLOCK_GLASS ||
  id == BLOCK_TORCH ||
  id == BLOCK_DOOR ||
  id == BLOCK_MOONFLOWER ||
  id == BLOCK_STARROOT
}

///|
/// Whether block `id` renders in the alpha-tested cutout mesh pass.
pub fn block_is_cutout(id : Int) -> Bool {
  id == BLOCK_LEAVES ||
  id == BLOCK_SILVERPINE_LEAVES ||
  id == BLOCK_TORCH ||
  id == BLOCK_DOOR ||
  id == BLOCK_MOONFLOWER ||
  id == BLOCK_STARROOT
}

///|
/// Whether block `id` uses cross-quad billboard geometry (torches, flowers, crops).
pub fn block_is_cross_quad(id : Int) -> Bool {
  id == BLOCK_TORCH || id == BLOCK_MOONFLOWER || id == BLOCK_STARROOT
}

///|
pub fn block_is_emissive(id : Int) -> Bool {
  id == BLOCK_LANTERN ||
  id == BLOCK_TEARS_CRYSTAL ||
  id == BLOCK_TORCH ||
  id == BLOCK_GLOW_CACTUS
}

///|
/// Emissive block light level (`0..15`): Lantern=15, Torch=14, Tears Crystal=13, Glow Cactus=6.
pub fn block_emission(id : Int) -> Int {
  match id {
    10 => 15 // BLOCK_LANTERN
    21 => 14 // BLOCK_TORCH
    11 => 13 // BLOCK_TEARS_CRYSTAL
    28 => 6 // BLOCK_GLOW_CACTUS
    _ => 0
  }
}

///|
/// Metadata-aware light emission (lit Silverfire Furnace emits level 13).
pub fn block_emission_with_meta(id : Int, meta : Int) -> Int {
  if id == BLOCK_FURNACE && (meta & 1) != 0 {
    13
  } else {
    block_emission(id)
  }
}

///|
/// Whether BFS block/sky light can propagate through block `id`.
pub fn block_transmits_light(id : Int) -> Bool {
  !block_is_opaque(id)
}

///|
/// Vertical sky-light attenuation through a non-opaque block (`0` for air/glass/cross-quad/door, `1` for water/leaves).
pub fn block_sky_attenuation(id : Int) -> Int {
  if id == BLOCK_WATER ||
    id == BLOCK_LEAVES ||
    id == BLOCK_SILVERPINE_LEAVES {
    1
  } else {
    0
  }
}

///|
pub fn block_is_breakable(id : Int) -> Bool {
  id > 0 && id <= MAX_BLOCK_ID && id != BLOCK_BEDROCK && id != BLOCK_WATER
}

///|
pub fn block_is_gravity(id : Int) -> Bool {
  id == BLOCK_SAND || id == BLOCK_STARLIGHT_SAND
}

///|
pub fn block_is_interactive(id : Int) -> Bool {
  id == BLOCK_DOOR ||
  id == BLOCK_CRAFTING_TABLE ||
  id == BLOCK_FURNACE ||
  id == BLOCK_CHEST
}

///|
/// Base mining hardness in milliseconds (at tool speed 1).
pub fn block_hardness_ms(id : Int) -> Int {
  match id {
    0 => 0
    1 => 750 // Grass
    2 => 650 // Dirt
    3 => 3000 // Stone
    4 => 600 // Sand
    5 => 0 // Water
    6 => 2000 // Wood
    7 => 350 // Leaves
    8 => 3200 // Marble
    9 => 450 // Glass
    10 => 1200 // Lantern
    11 => 6000 // Tears Crystal
    12 => 0 // Bedrock
    13 => 3000 // Cobblestone
    14 => 1600 // Planks
    15 => 3200 // Coal Ore
    16 => 4000 // Iron Ore
    17 => 5000 // Moonsteel Ore
    18 => 1800 // Crafting Table
    19 => 3200 // Furnace
    20 => 1800 // Chest
    21 => 200 // Torch
    22 => 1800 // Door
    23 => 500 // Snow
    24 => 2000 // Silverpine Log
    25 => 350 // Silverpine Leaves
    26 => 2400 // Canyon Sandstone
    27 => 600 // Starlight Sand
    28 => 500 // Glow Cactus
    29 => 150 // Moonflower
    30 => 200 // Starroot
    31 => 800 // Glow Wool
    _ => 1000
  }
}

///|
/// Minimum tool tier required to receive drops and normal mining speed (SC2-007, SC2-009):
/// `0 = hand`, `1 = Wood`, `2 = Stone`, `3 = Moonsteel`.
pub fn block_min_tier(id : Int) -> Int {
  match id {
    3 | 8 | 13 | 15 | 19 | 26 => 1 // Stone, Marble, Cobble, Coal Ore, Furnace, Sandstone
    16 => 2 // Iron Ore
    11 | 17 => 3 // Tears Crystal, Moonsteel Ore
    _ => 0
  }
}

///|
/// Preferred tool category for speed scaling (`TOOL_KIND_*`).
pub fn block_preferred_tool_kind(id : Int) -> Int {
  match id {
    3 | 8 | 10 | 11 | 13 | 15 | 16 | 17 | 19 | 26 => TOOL_KIND_PICKAXE
    6 | 14 | 18 | 20 | 22 | 24 => TOOL_KIND_AXE
    1 | 2 | 4 | 23 | 27 => TOOL_KIND_SHOVEL
    _ => TOOL_KIND_NONE
  }
}

///|
pub fn block_name(id : Int) -> String {
  match id {
    0 => "Air"
    1 => "Grass"
    2 => "Dirt"
    3 => "Stone"
    4 => "Sand"
    5 => "Water"
    6 => "Wood"
    7 => "Leaves"
    8 => "Marble"
    9 => "Glass"
    10 => "Lantern"
    11 => "Tears Crystal"
    12 => "Bedrock"
    13 => "Cobblestone"
    14 => "Moonwood Planks"
    15 => "Coal Ore"
    16 => "Iron Ore"
    17 => "Moonsteel Ore"
    18 => "Moonstone Crafting Table"
    19 => "Silverfire Furnace"
    20 => "Moonstone Chest"
    21 => "Torch"
    22 => "Moonwood Door"
    23 => "Snow"
    24 => "Silverpine Log"
    25 => "Silverpine Leaves"
    26 => "Starlight Sandstone"
    27 => "Starlight Sand"
    28 => "Glow Cactus"
    29 => "Moonflower"
    30 => "Starroot"
    31 => "Glow Wool"
    _ => "Unknown"
  }
}
