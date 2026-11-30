///|
/// Chunk and world dimensions (`GAME-CONTRACT.md` & SelûneCraft v2 spec).
pub const CHUNK_W : Int32 = 16

///|
pub const CHUNK_H : Int32 = 48

///|
pub const CHUNK_D : Int32 = 16

///|
pub const WORLD_CHUNKS_X : Int32 = 7

///|
pub const WORLD_CHUNKS_Z : Int32 = 7

///|
pub const WORLD_W : Int32 = 112

///|
pub const WORLD_H : Int32 = 48

///|
pub const WORLD_D : Int32 = 112

///|
pub const WATER_LEVEL : Int32 = 14

///|
/// Total number of registered v2 block IDs (`0..31`).
pub const BLOCK_COUNT : Int32 = 32

///|
pub const MAX_BLOCK_ID : Int32 = 31

///|
/// Block IDs (`0..31`): 0..12 preserved from v1, 13..31 added in v2 (SC2-010, SC2-011).
pub const BLOCK_AIR : Int32 = 0

///|
pub const BLOCK_GRASS : Int32 = 1

///|
pub const BLOCK_DIRT : Int32 = 2

///|
pub const BLOCK_STONE : Int32 = 3

///|
pub const BLOCK_SAND : Int32 = 4

///|
pub const BLOCK_WATER : Int32 = 5

///|
pub const BLOCK_WOOD : Int32 = 6

///|
pub const BLOCK_LEAVES : Int32 = 7

///|
pub const BLOCK_MARBLE : Int32 = 8

///|
pub const BLOCK_GLASS : Int32 = 9

///|
pub const BLOCK_LANTERN : Int32 = 10

///|
pub const BLOCK_TEARS_CRYSTAL : Int32 = 11

///|
pub const BLOCK_BEDROCK : Int32 = 12

///|
pub const BLOCK_COBBLESTONE : Int32 = 13

///|
pub const BLOCK_PLANKS : Int32 = 14

///|
pub const BLOCK_COAL_ORE : Int32 = 15

///|
pub const BLOCK_IRON_ORE : Int32 = 16

///|
pub const BLOCK_MOONSTEEL_ORE : Int32 = 17

///|
pub const BLOCK_CRAFTING_TABLE : Int32 = 18

///|
pub const BLOCK_FURNACE : Int32 = 19

///|
pub const BLOCK_CHEST : Int32 = 20

///|
pub const BLOCK_TORCH : Int32 = 21

///|
pub const BLOCK_DOOR : Int32 = 22

///|
pub const BLOCK_SNOW : Int32 = 23

///|
pub const BLOCK_SILVERPINE_LOG : Int32 = 24

///|
pub const BLOCK_SILVERPINE_LEAVES : Int32 = 25

///|
pub const BLOCK_CANYON_SANDSTONE : Int32 = 26

///|
pub const BLOCK_STARLIGHT_SAND : Int32 = 27

///|
pub const BLOCK_GLOW_CACTUS : Int32 = 28

///|
pub const BLOCK_MOONFLOWER : Int32 = 29

///|
pub const BLOCK_STARROOT : Int32 = 30

///|
pub const BLOCK_GLOW_WOOL : Int32 = 31

///|
/// Preferred tool category for mining speedups (`0=none, 1=pickaxe, 2=axe, 3=shovel`).
pub const TOOL_KIND_NONE : Int32 = 0

///|
pub const TOOL_KIND_PICKAXE : Int32 = 1

///|
pub const TOOL_KIND_AXE : Int32 = 2

///|
pub const TOOL_KIND_SHOVEL : Int32 = 3

///|
const NON_SOLID_MASK : UInt32 = (1U << 0) |
  (1U << 5) |
  (1U << 21) |
  (1U << 29) |
  (1U << 30)

///|
const SOLID_MASK : UInt32 = 0xFFFFFFFFU ^ NON_SOLID_MASK

///|
const TRANSPARENT_MASK : UInt32 = (1U << 5) |
  (1U << 7) |
  (1U << 9) |
  (1U << 21) |
  (1U << 22) |
  (1U << 25) |
  (1U << 29) |
  (1U << 30)

///|
const OPAQUE_MASK : UInt32 = 0xFFFFFFFFU ^ (1U << 0) ^ TRANSPARENT_MASK

///|
const CUTOUT_MASK : UInt32 = (1U << 7) |
  (1U << 21) |
  (1U << 22) |
  (1U << 25) |
  (1U << 29) |
  (1U << 30)

///|
const CROSS_QUAD_MASK : UInt32 = (1U << 21) | (1U << 29) | (1U << 30)

///|
const EMISSIVE_MASK : UInt32 = (1U << 10) |
  (1U << 11) |
  (1U << 21) |
  (1U << 28)

///|
/// Whether block `id` is solid by default (ignoring open-door metadata).
pub fn block_is_solid(id : Int32) -> Bool {
  id > 0 && id <= MAX_BLOCK_ID && ((SOLID_MASK >> id) & 1U) != 0U
}

///|
/// Whether block `(id, meta)` collides with AABBs: open doors (`meta & 1 != 0`) are non-solid.
pub fn block_is_solid_with_meta(id : Int32, meta : Int32) -> Bool {
  if id == BLOCK_DOOR {
    (meta & 1) == 0
  } else {
    block_is_solid(id)
  }
}

///|
/// Whether block `id` fully occludes neighbor faces and blocks light propagation.
pub fn block_is_opaque(id : Int32) -> Bool {
  id > 0 && id <= MAX_BLOCK_ID && ((OPAQUE_MASK >> id) & 1U) != 0U
}

///|
pub fn block_is_transparent(id : Int32) -> Bool {
  id >= 0 && id <= MAX_BLOCK_ID && ((TRANSPARENT_MASK >> id) & 1U) != 0U
}

///|
/// Whether block `id` renders in the alpha-tested cutout mesh pass.
pub fn block_is_cutout(id : Int32) -> Bool {
  id >= 0 && id <= MAX_BLOCK_ID && ((CUTOUT_MASK >> id) & 1U) != 0U
}

///|
/// Whether block `id` uses cross-quad billboard geometry (torches, flowers, crops).
pub fn block_is_cross_quad(id : Int32) -> Bool {
  id >= 0 && id <= MAX_BLOCK_ID && ((CROSS_QUAD_MASK >> id) & 1U) != 0U
}

///|
pub fn block_is_emissive(id : Int32) -> Bool {
  id >= 0 && id <= MAX_BLOCK_ID && ((EMISSIVE_MASK >> id) & 1U) != 0U
}

///|
/// Emissive block light level (`0..15`): Lantern=15, Torch=14, Tears Crystal=13, Glow Cactus=6.
pub fn block_emission(id : Int32) -> Int32 {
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
pub fn block_emission_with_meta(id : Int32, meta : Int32) -> Int32 {
  if id == BLOCK_FURNACE && (meta & 1) != 0 {
    13
  } else {
    block_emission(id)
  }
}

///|
/// Whether BFS block/sky light can propagate through block `id`.
pub fn block_transmits_light(id : Int32) -> Bool {
  !block_is_opaque(id)
}

///|
/// Vertical sky-light attenuation through a non-opaque block (`0` for air/glass/cross-quad/door, `1` for water/leaves).
pub fn block_sky_attenuation(id : Int32) -> Int32 {
  if id == BLOCK_WATER || id == BLOCK_LEAVES || id == BLOCK_SILVERPINE_LEAVES {
    1
  } else {
    0
  }
}

///|
pub fn block_is_breakable(id : Int32) -> Bool {
  id > 0 && id <= MAX_BLOCK_ID && id != BLOCK_BEDROCK && id != BLOCK_WATER
}

///|
pub fn block_is_gravity(id : Int32) -> Bool {
  id == BLOCK_SAND || id == BLOCK_STARLIGHT_SAND
}

///|
pub fn block_is_interactive(id : Int32) -> Bool {
  id == BLOCK_DOOR ||
  id == BLOCK_CRAFTING_TABLE ||
  id == BLOCK_FURNACE ||
  id == BLOCK_CHEST
}

///|
/// Base mining hardness in milliseconds (at tool speed 1).
pub fn block_hardness_ms(id : Int32) -> Int32 {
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
/// True if block `(id, meta)` provides a solid top floor able to support a door (`SCG-017`).
/// Rejects air, fluids, cutouts (doors, torches, leaves, plants), and lower half slabs.
pub fn block_supports_door(id : Int32, meta : Int32) -> Bool {
  block_is_solid_with_meta(id, meta) &&
  !block_is_cutout(id) &&
  id != BLOCK_DOOR &&
  !(id == BLOCK_PLANKS && (meta & 3) == 1)
}

///|
/// True if `(id, meta)` represents a Moonwood half block (`SCG-019`).
/// `meta & 3 == 1` is lower half `[y, y+0.5]`, `meta & 3 == 2` is upper half `[y+0.5, y+1.0]`.
pub fn is_half_block(id : Int32, meta : Int32) -> Bool {
  id == BLOCK_PLANKS && ((meta & 3) == 1 || (meta & 3) == 2)
}

///|
/// Minimum tool tier required to receive drops and normal mining speed (SC2-007, SC2-009):
/// `0 = hand`, `1 = Wood`, `2 = Stone`, `3 = Moonsteel`.
pub fn block_min_tier(id : Int32) -> Int32 {
  match id {
    3 | 8 | 13 | 15 | 19 | 26 => 1 // Stone, Marble, Cobble, Coal Ore, Furnace, Sandstone
    16 => 2 // Iron Ore
    11 | 17 => 3 // Tears Crystal, Moonsteel Ore
    _ => 0
  }
}

///|
/// Preferred tool category for speed scaling (`TOOL_KIND_*`).
pub fn block_preferred_tool_kind(id : Int32) -> Int32 {
  match id {
    3 | 8 | 10 | 11 | 13 | 15 | 16 | 17 | 19 | 26 => TOOL_KIND_PICKAXE
    6 | 14 | 18 | 20 | 22 | 24 => TOOL_KIND_AXE
    1 | 2 | 4 | 23 | 27 => TOOL_KIND_SHOVEL
    _ => TOOL_KIND_NONE
  }
}

///|
pub fn block_name(id : Int32) -> String {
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
