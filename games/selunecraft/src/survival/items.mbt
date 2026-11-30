///|
/// SelûneCraft v2 item table (`SC2-002`, `SC2-005`, `SC2-007`, `SC2-008`, `SC2-009`, `SC2-012`).

///|
#derive(Eq, Debug)
pub(all) enum ItemId {
  // Placeable blocks
  Grass
  Dirt
  Stone
  Sand
  Wood
  Leaves
  Marble
  Glass
  Lantern
  TearsCrystal
  Cobblestone
  Planks
  MoonwoodSlab
  CoalOre
  IronOre
  MoonsteelOre
  CraftingTable
  Furnace
  Chest
  Torch
  Door
  Snow
  SilverpineLog
  SilverpineLeaves
  CanyonSandstone
  StarlightSand
  GlowCactus
  Moonflower
  StarrootBlock
  GlowWool
  // Materials & mob loot
  Stick
  Coal
  RawIron
  IronIngot
  RawMoonsteel
  MoonsteelIngot
  TearsShard
  SilverfireIngot
  WispDust
  UmbraGel
  ShadeBone
  // Foods
  RawGlowMutton
  GlowMutton
  Moonberry
  Starroot
  StarrootCutting
  BakedStarroot
  // 4 tiers x 4 tool kinds = 16 tools
  WoodPickaxe
  WoodAxe
  WoodShovel
  WoodSword
  StonePickaxe
  StoneAxe
  StoneShovel
  StoneSword
  IronPickaxe
  MoonsteelPickaxe
  MoonsteelAxe
  MoonsteelShovel
  MoonsteelSword
  SilverfirePickaxe
  SilverfireAxe
  SilverfireShovel
  SilverfireSword
}

///|
pub const ITEM_TOOL_SWORD : Int32 = 4

///|
pub fn ItemId::to_key(self : ItemId) -> String {
  match self {
    Grass => "grass"
    Dirt => "dirt"
    Stone => "stone"
    Sand => "sand"
    Wood => "wood"
    Leaves => "leaves"
    Marble => "marble"
    Glass => "glass"
    Lantern => "lantern"
    TearsCrystal => "tears_crystal"
    Cobblestone => "cobblestone"
    Planks => "planks"
    MoonwoodSlab => "moonwood_slab"
    CoalOre => "coal_ore"
    IronOre => "iron_ore"
    MoonsteelOre => "moonsteel_ore"
    CraftingTable => "crafting_table"
    Furnace => "furnace"
    Chest => "chest"
    Torch => "torch"
    Door => "door"
    Snow => "snow"
    SilverpineLog => "silverpine_log"
    SilverpineLeaves => "silverpine_leaves"
    CanyonSandstone => "canyon_sandstone"
    StarlightSand => "starlight_sand"
    GlowCactus => "glow_cactus"
    Moonflower => "moonflower"
    StarrootBlock => "starroot_block"
    GlowWool => "glow_wool"
    Stick => "stick"
    Coal => "coal"
    RawIron => "raw_iron"
    IronIngot => "iron_ingot"
    RawMoonsteel => "raw_moonsteel"
    MoonsteelIngot => "moonsteel_ingot"
    TearsShard => "tears_shard"
    SilverfireIngot => "silverfire_ingot"
    WispDust => "wisp_dust"
    UmbraGel => "umbra_gel"
    ShadeBone => "shade_bone"
    RawGlowMutton => "raw_glow_mutton"
    GlowMutton => "glow_mutton"
    Moonberry => "moonberry"
    Starroot => "starroot"
    StarrootCutting => "starroot_cutting"
    BakedStarroot => "baked_starroot"
    WoodPickaxe => "wood_pickaxe"
    WoodAxe => "wood_axe"
    WoodShovel => "wood_shovel"
    WoodSword => "wood_sword"
    StonePickaxe => "stone_pickaxe"
    StoneAxe => "stone_axe"
    StoneShovel => "stone_shovel"
    StoneSword => "stone_sword"
    IronPickaxe => "iron_pickaxe"
    MoonsteelPickaxe => "moonsteel_pickaxe"
    MoonsteelAxe => "moonsteel_axe"
    MoonsteelShovel => "moonsteel_shovel"
    MoonsteelSword => "moonsteel_sword"
    SilverfirePickaxe => "silverfire_pickaxe"
    SilverfireAxe => "silverfire_axe"
    SilverfireShovel => "silverfire_shovel"
    SilverfireSword => "silverfire_sword"
  }
}

///|
pub fn ItemId::from_key(s : String) -> ItemId? {
  match s {
    "grass" => Some(Grass)
    "dirt" => Some(Dirt)
    "stone" => Some(Stone)
    "sand" => Some(Sand)
    "wood" | "log" | "wood_log" => Some(Wood)
    "leaves" => Some(Leaves)
    "marble" => Some(Marble)
    "glass" => Some(Glass)
    "lantern" => Some(Lantern)
    "tears_crystal" => Some(TearsCrystal)
    "cobblestone" => Some(Cobblestone)
    "planks" => Some(Planks)
    "moonwood_slab" => Some(MoonwoodSlab)
    "coal_ore" => Some(CoalOre)
    "iron_ore" => Some(IronOre)
    "moonsteel_ore" => Some(MoonsteelOre)
    "crafting_table" => Some(CraftingTable)
    "furnace" => Some(Furnace)
    "chest" => Some(Chest)
    "torch" => Some(Torch)
    "door" => Some(Door)
    "snow" => Some(Snow)
    "silverpine_log" => Some(SilverpineLog)
    "silverpine_leaves" => Some(SilverpineLeaves)
    "canyon_sandstone" => Some(CanyonSandstone)
    "starlight_sand" => Some(StarlightSand)
    "glow_cactus" => Some(GlowCactus)
    "moonflower" => Some(Moonflower)
    "starroot_block" => Some(StarrootBlock)
    "glow_wool" => Some(GlowWool)
    "stick" => Some(Stick)
    "coal" => Some(Coal)
    "raw_iron" => Some(RawIron)
    "iron_ingot" => Some(IronIngot)
    "raw_moonsteel" => Some(RawMoonsteel)
    "moonsteel_ingot" => Some(MoonsteelIngot)
    "tears_shard" => Some(TearsShard)
    "silverfire_ingot" => Some(SilverfireIngot)
    "wisp_dust" => Some(WispDust)
    "umbra_gel" => Some(UmbraGel)
    "shade_bone" => Some(ShadeBone)
    "raw_glow_mutton" => Some(RawGlowMutton)
    "glow_mutton" => Some(GlowMutton)
    "moonberry" => Some(Moonberry)
    "starroot" => Some(Starroot)
    "starroot_cutting" => Some(StarrootCutting)
    "baked_starroot" => Some(BakedStarroot)
    "wood_pickaxe" => Some(WoodPickaxe)
    "wood_axe" => Some(WoodAxe)
    "wood_shovel" => Some(WoodShovel)
    "wood_sword" => Some(WoodSword)
    "stone_pickaxe" => Some(StonePickaxe)
    "stone_axe" => Some(StoneAxe)
    "stone_shovel" => Some(StoneShovel)
    "stone_sword" => Some(StoneSword)
    "iron_pickaxe" => Some(IronPickaxe)
    "moonsteel_pickaxe" => Some(MoonsteelPickaxe)
    "moonsteel_axe" => Some(MoonsteelAxe)
    "moonsteel_shovel" => Some(MoonsteelShovel)
    "moonsteel_sword" => Some(MoonsteelSword)
    "silverfire_pickaxe" => Some(SilverfirePickaxe)
    "silverfire_axe" => Some(SilverfireAxe)
    "silverfire_shovel" => Some(SilverfireShovel)
    "silverfire_sword" => Some(SilverfireSword)
    _ => None
  }
}

///|
pub fn ItemId::display_name(self : ItemId) -> String {
  match self {
    Grass => "Grass"
    Dirt => "Dirt"
    Stone => "Stone"
    Sand => "Sand"
    Wood => "Moonbirch Log"
    Leaves => "Leaves"
    Marble => "Moon Marble"
    Glass => "Starlight Glass"
    Lantern => "Silverfire Lantern"
    TearsCrystal => "Tears Crystal"
    Cobblestone => "Cobblestone"
    Planks => "Moonwood Planks"
    MoonwoodSlab => "Moonwood Half Block"
    CoalOre => "Coal Ore"
    IronOre => "Iron Ore"
    MoonsteelOre => "Moonsteel Ore"
    CraftingTable => "Moonstone Crafting Table"
    Furnace => "Silverfire Furnace"
    Chest => "Moonstone Chest"
    Torch => "Torch"
    Door => "Moonwood Door"
    Snow => "Snow"
    SilverpineLog => "Silverpine Log"
    SilverpineLeaves => "Silverpine Leaves"
    CanyonSandstone => "Starlight Sandstone"
    StarlightSand => "Starlight Sand"
    GlowCactus => "Glow Cactus"
    Moonflower => "Moonflower"
    StarrootBlock => "Starroot Plant"
    GlowWool => "Glow Wool"
    Stick => "Stick"
    Coal => "Coal"
    RawIron => "Raw Iron"
    IronIngot => "Iron Ingot"
    RawMoonsteel => "Raw Moonsteel"
    MoonsteelIngot => "Moonsteel Ingot"
    TearsShard => "Tears Shard"
    SilverfireIngot => "Silverfire Ingot"
    WispDust => "Wisp Dust"
    UmbraGel => "Umbra Gel"
    ShadeBone => "Shade Bone"
    RawGlowMutton => "Raw Glow-Mutton"
    GlowMutton => "Glow-Mutton"
    Moonberry => "Moonberry"
    Starroot => "Starroot"
    StarrootCutting => "Starroot Cutting"
    BakedStarroot => "Baked Starroot"
    WoodPickaxe => "Wood Pickaxe"
    WoodAxe => "Wood Axe"
    WoodShovel => "Wood Shovel"
    WoodSword => "Wood Sword"
    StonePickaxe => "Stone Pickaxe"
    StoneAxe => "Stone Axe"
    StoneShovel => "Stone Shovel"
    StoneSword => "Stone Sword"
    IronPickaxe => "Iron Pickaxe"
    MoonsteelPickaxe => "Moonsteel Pickaxe"
    MoonsteelAxe => "Moonsteel Axe"
    MoonsteelShovel => "Moonsteel Shovel"
    MoonsteelSword => "Moonsteel Sword"
    SilverfirePickaxe => "Silverfire Pickaxe"
    SilverfireAxe => "Silverfire Axe"
    SilverfireShovel => "Silverfire Shovel"
    SilverfireSword => "Silverfire Sword"
  }
}

///|
pub fn ItemId::tool_tier(self : ItemId) -> Int32 {
  match self {
    WoodPickaxe | WoodAxe | WoodShovel | WoodSword => 1
    StonePickaxe | StoneAxe | StoneShovel | StoneSword => 2
    IronPickaxe => 3
    MoonsteelPickaxe | MoonsteelAxe | MoonsteelShovel | MoonsteelSword => 3
    SilverfirePickaxe | SilverfireAxe | SilverfireShovel | SilverfireSword => 4
    _ => 0
  }
}

///|
pub fn ItemId::is_tool(self : ItemId) -> Bool {
  self.tool_tier() > 0
}

///|
/// Stack cap: 1 for tools, 64 for blocks, materials and food (`SC2-005`).
pub fn ItemId::max_stack(self : ItemId) -> Int32 {
  if self.is_tool() {
    1
  } else {
    64
  }
}

///|
/// Tool mining speed by tier (`SC2-007`, `SCG-002`): Wood=2, Stone=4, Iron=5, Moonsteel=6, Silverfire=9.
pub fn ItemId::tool_speed(self : ItemId) -> Int32 {
  match self {
    IronPickaxe => 5
    _ =>
      match self.tool_tier() {
        1 => 2
        2 => 4
        3 => 6
        4 => 9
        _ => 1
      }
  }
}

///|
/// Tool durability by tier (`SC2-007`, `SCG-002`): Wood=60, Stone=132, Iron=190, Moonsteel=251, Silverfire=1562.
pub fn ItemId::max_durability(self : ItemId) -> Int32 {
  match self {
    IronPickaxe => 190
    _ =>
      match self.tool_tier() {
        1 => 60
        2 => 132
        3 => 251
        4 => 1562
        _ => 0
      }
  }
}

///|
/// Tool kind matching `@world.TOOL_KIND_*` plus `ITEM_TOOL_SWORD = 4`.
pub fn ItemId::tool_kind(self : ItemId) -> Int32 {
  match self {
    WoodPickaxe
    | StonePickaxe
    | IronPickaxe
    | MoonsteelPickaxe
    | SilverfirePickaxe => @world.TOOL_KIND_PICKAXE
    WoodAxe | StoneAxe | MoonsteelAxe | SilverfireAxe => @world.TOOL_KIND_AXE
    WoodShovel | StoneShovel | MoonsteelShovel | SilverfireShovel =>
      @world.TOOL_KIND_SHOVEL
    WoodSword | StoneSword | MoonsteelSword | SilverfireSword => ITEM_TOOL_SWORD
    _ => @world.TOOL_KIND_NONE
  }
}

///|
/// Melee damage (`SC2-012`): hand/non-sword = 1, plus 2 per sword tier (3, 5, 7, 9).
pub fn ItemId::melee_damage(self : ItemId) -> Int32 {
  if self.tool_kind() == ITEM_TOOL_SWORD {
    1 + 2 * self.tool_tier()
  } else {
    1
  }
}

///|
/// Food hunger restoration (`SC2-002`): Glow-Mutton 6, Moonberry 2, Baked Starroot 5.
pub fn ItemId::food_value(self : ItemId) -> Int32 {
  match self {
    GlowMutton => 6
    Moonberry => 2
    BakedStarroot => 5
    RawGlowMutton => 2
    Starroot => 1
    _ => 0
  }
}

///|
/// Furnace fuel burn duration in milliseconds (`SC2-008`):
/// Wood/Silverpine log 15 s, Planks 15 s, Stick 5 s, Coal 80 s.
pub fn ItemId::fuel_burn_ms(self : ItemId) -> Int32 {
  match self {
    Wood | SilverpineLog => 15000
    Planks => 15000
    Stick => 5000
    Coal => 80000
    _ => 0
  }
}

///|
/// Placeable block ID (`1..31`) or `0` if not placeable.
pub fn ItemId::placeable_block(self : ItemId) -> Int32 {
  match self {
    Grass => @world.BLOCK_GRASS
    Dirt => @world.BLOCK_DIRT
    Stone => @world.BLOCK_STONE
    Sand => @world.BLOCK_SAND
    Wood => @world.BLOCK_WOOD
    Leaves => @world.BLOCK_LEAVES
    Marble => @world.BLOCK_MARBLE
    Glass => @world.BLOCK_GLASS
    Lantern => @world.BLOCK_LANTERN
    TearsCrystal => @world.BLOCK_TEARS_CRYSTAL
    Cobblestone => @world.BLOCK_COBBLESTONE
    Planks | MoonwoodSlab => @world.BLOCK_PLANKS
    CoalOre => @world.BLOCK_COAL_ORE
    IronOre => @world.BLOCK_IRON_ORE
    MoonsteelOre => @world.BLOCK_MOONSTEEL_ORE
    CraftingTable => @world.BLOCK_CRAFTING_TABLE
    Furnace => @world.BLOCK_FURNACE
    Chest => @world.BLOCK_CHEST
    Torch => @world.BLOCK_TORCH
    Door => @world.BLOCK_DOOR
    Snow => @world.BLOCK_SNOW
    SilverpineLog => @world.BLOCK_SILVERPINE_LOG
    SilverpineLeaves => @world.BLOCK_SILVERPINE_LEAVES
    CanyonSandstone => @world.BLOCK_CANYON_SANDSTONE
    StarlightSand => @world.BLOCK_STARLIGHT_SAND
    GlowCactus => @world.BLOCK_GLOW_CACTUS
    Moonflower => @world.BLOCK_MOONFLOWER
    StarrootBlock | StarrootCutting => @world.BLOCK_STARROOT
    GlowWool => @world.BLOCK_GLOW_WOOL
    _ => 0
  }
}

///|
/// Maps a block ID (`1..31`) to its direct item form.
pub fn item_from_block(block_id : Int32) -> ItemId? {
  match block_id {
    1 => Some(Grass)
    2 => Some(Dirt)
    3 => Some(Stone)
    4 => Some(Sand)
    6 => Some(Wood)
    7 => Some(Leaves)
    8 => Some(Marble)
    9 => Some(Glass)
    10 => Some(Lantern)
    11 => Some(TearsCrystal)
    13 => Some(Cobblestone)
    14 => Some(Planks)
    15 => Some(CoalOre)
    16 => Some(IronOre)
    17 => Some(MoonsteelOre)
    18 => Some(CraftingTable)
    19 => Some(Furnace)
    20 => Some(Chest)
    21 => Some(Torch)
    22 => Some(Door)
    23 => Some(Snow)
    24 => Some(SilverpineLog)
    25 => Some(SilverpineLeaves)
    26 => Some(CanyonSandstone)
    27 => Some(StarlightSand)
    28 => Some(GlowCactus)
    29 => Some(Moonflower)
    30 => Some(Starroot)
    31 => Some(GlowWool)
    _ => None
  }
}

///|
/// Atlas tile ID hint (`0..43`) for HUD icons and bobbing item entity cubes.
pub fn ItemId::tile_id(self : ItemId) -> Int32 {
  match self {
    Grass => 1
    Dirt => 2
    Stone => 3
    Sand => 4
    Wood => 6
    Leaves => 8
    Marble => 9
    Glass => 10
    Lantern => 11
    TearsCrystal | TearsShard => 12
    Cobblestone => 15
    Planks | MoonwoodSlab | Stick => 16
    CoalOre | Coal => 17
    IronOre | RawIron | IronIngot => 18
    MoonsteelOre | RawMoonsteel | MoonsteelIngot => 19
    CraftingTable => 20
    Furnace => 22
    Chest => 26
    Torch => 29
    Door => 30
    Snow => 32
    SilverpineLog => 33
    SilverpineLeaves => 35
    CanyonSandstone => 37
    StarlightSand => 38
    GlowCactus => 39
    Moonflower | Moonberry => 41
    StarrootBlock | Starroot | StarrootCutting | BakedStarroot => 42
    GlowWool | RawGlowMutton | GlowMutton => 43
    SilverfireIngot | WispDust => 11
    UmbraGel | ShadeBone => 13
    WoodPickaxe | WoodAxe | WoodShovel | WoodSword => 16
    StonePickaxe | StoneAxe | StoneShovel | StoneSword => 15
    IronPickaxe => 18
    MoonsteelPickaxe | MoonsteelAxe | MoonsteelShovel | MoonsteelSword => 19
    SilverfirePickaxe | SilverfireAxe | SilverfireShovel | SilverfireSword => 11
  }
}

///|
/// Matching shrine workshop repair material for each repairable tool tier (`SCG-016`).
pub fn ItemId::repair_material(self : ItemId) -> ItemId? {
  match self {
    WoodPickaxe | WoodAxe | WoodShovel | WoodSword => Some(Planks)
    StonePickaxe | StoneAxe | StoneShovel | StoneSword => Some(Cobblestone)
    IronPickaxe => Some(IronIngot)
    MoonsteelPickaxe | MoonsteelAxe | MoonsteelShovel | MoonsteelSword =>
      Some(MoonsteelIngot)
    SilverfirePickaxe | SilverfireAxe | SilverfireShovel | SilverfireSword =>
      Some(SilverfireIngot)
    _ => None
  }
}
