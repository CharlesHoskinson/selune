///|
/// Chunk and world dimensions (`GAME-CONTRACT.md`).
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
/// Block IDs (`0..12`).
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
pub fn block_is_solid(id : Int) -> Bool {
  id > 0 && id != BLOCK_WATER
}

///|
pub fn block_is_opaque(id : Int) -> Bool {
  id > 0 && id != BLOCK_WATER && id != BLOCK_LEAVES && id != BLOCK_GLASS
}

///|
pub fn block_is_transparent(id : Int) -> Bool {
  id == BLOCK_WATER || id == BLOCK_LEAVES || id == BLOCK_GLASS
}

///|
pub fn block_is_emissive(id : Int) -> Bool {
  id == BLOCK_LANTERN || id == BLOCK_TEARS_CRYSTAL
}

///|
/// Emissive block light level (`0..15`): Lantern = 15, Tears Crystal = 13.
pub fn block_emission(id : Int) -> Int {
  match id {
    10 => 15
    11 => 13
    _ => 0
  }
}

///|
/// Whether BFS block light can propagate through block `id` (air, water, glass, leaves).
pub fn block_transmits_light(id : Int) -> Bool {
  !block_is_opaque(id)
}

///|
pub fn block_is_breakable(id : Int) -> Bool {
  id > 0 && id != BLOCK_BEDROCK && id != BLOCK_WATER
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
    _ => "Unknown"
  }
}
