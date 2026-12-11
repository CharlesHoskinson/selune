///|
/// SelûneCraft v3 tiered tool progression (`SC3-C-001`) and unlock-gated tool
/// crafting (`SC3-C-011`).

///|
pub const TIER_STARTER : Int32 = 0

///|
pub const TIER_WOOD : Int32 = 1

///|
pub const TIER_STONE : Int32 = 2

///|
pub const TIER_MOONSTEEL : Int32 = 3

///|
pub const TIER_SILVERFIRE : Int32 = 4

///|
#derive(Eq, Debug)
pub(all) struct TierRule {
  block_id : Int32
  material_tier : Int32
  required_tool_tier : Int32
}

///|
/// Canonical SelûneCraft v3 progression table from starter wood to Silverfire.
pub fn default_tier_table() -> Array[TierRule] {
  [
    {
      block_id: @world.BLOCK_WOOD,
      material_tier: TIER_STARTER,
      required_tool_tier: TIER_STARTER,
    },
    {
      block_id: @world.BLOCK_DIRT,
      material_tier: TIER_STARTER,
      required_tool_tier: TIER_STARTER,
    },
    {
      block_id: @world.BLOCK_STONE,
      material_tier: TIER_WOOD,
      required_tool_tier: TIER_WOOD,
    },
    {
      block_id: @world.BLOCK_COAL_ORE,
      material_tier: TIER_WOOD,
      required_tool_tier: TIER_WOOD,
    },
    {
      block_id: @world.BLOCK_IRON_ORE,
      material_tier: TIER_STONE,
      required_tool_tier: TIER_STONE,
    },
    {
      block_id: @world.BLOCK_MOONSTEEL_ORE,
      material_tier: TIER_MOONSTEEL,
      required_tool_tier: TIER_MOONSTEEL,
    },
    {
      block_id: @world.BLOCK_TEARS_CRYSTAL,
      material_tier: TIER_SILVERFIRE,
      required_tool_tier: TIER_MOONSTEEL,
    },
  ]
}

///|
/// Verifies that no non-starter tier material skips the preceding tool tier (`SC3-C-001`).
pub fn validate_tier_table(rules : Array[TierRule]) -> Result[Unit, String] {
  for rule in rules {
    if rule.material_tier == TIER_STARTER {
      if rule.required_tool_tier != TIER_STARTER {
        return Err(
          "starter block \{rule.block_id} must be mineable at tier 0",
        )
      }
    } else if rule.material_tier > TIER_STARTER {
      let min_allowed = rule.material_tier - 1
      if rule.required_tool_tier < min_allowed {
        return Err(
          "skipped tier for block \{rule.block_id}: material tier \{rule.material_tier} cannot drop for tool tier \{rule.required_tool_tier}",
        )
      }
    } else {
      return Err("invalid negative material tier for block \{rule.block_id}")
    }
  }
  Ok(())
}

///|
/// Deterministic drops for mining `block` with `tool_tier` in `mode` (`SC3-C-001`).
/// Non-starter materials drop only when `tool_tier >= @world.block_min_tier(block)`;
/// Creative mode drops nothing.
pub fn drops_for(
  block : Int32,
  tool_tier : Int32,
  mode : GameMode,
) -> Array[ItemDrop] {
  if !mode_drops_blocks(mode) {
    return []
  }
  if !@world.block_is_breakable(block) {
    return []
  }
  let required = @world.block_min_tier(block)
  if tool_tier < 0 || tool_tier < required {
    return []
  }
  let x = 0.5
  let y = 0.5
  let z = 0.5
  match block {
    1 => [{ item: Dirt, count: 1, durability: 0, x, y, z, }]
    3 => [{ item: Cobblestone, count: 1, durability: 0, x, y, z, }]
    9 => []
    11 => [{ item: TearsShard, count: 1, durability: 0, x, y, z, }]
    15 => [{ item: Coal, count: 1, durability: 0, x, y, z, }]
    16 => [{ item: RawIron, count: 1, durability: 0, x, y, z, }]
    17 => [{ item: RawMoonsteel, count: 1, durability: 0, x, y, z, }]
    30 => [{ item: Starroot, count: 1, durability: 0, x, y, z, }]
    _ =>
      match item_from_block(block) {
        Some(it) => [{ item: it, count: 1, durability: 0, x, y, z, }]
        None => []
      }
  }
}

///|
pub const RECIPE_WOOD_PICKAXE : Int32 = 1

///|
pub const RECIPE_WOOD_AXE : Int32 = 2

///|
pub const RECIPE_WOOD_SHOVEL : Int32 = 3

///|
pub const RECIPE_WOOD_SWORD : Int32 = 4

///|
pub const RECIPE_STONE_PICKAXE : Int32 = 5

///|
pub const RECIPE_STONE_AXE : Int32 = 6

///|
pub const RECIPE_STONE_SHOVEL : Int32 = 7

///|
pub const RECIPE_STONE_SWORD : Int32 = 8

///|
pub const RECIPE_IRON_PICKAXE : Int32 = 9

///|
pub const RECIPE_MOONSTEEL_PICKAXE : Int32 = 10

///|
pub const RECIPE_MOONSTEEL_AXE : Int32 = 11

///|
pub const RECIPE_MOONSTEEL_SHOVEL : Int32 = 12

///|
pub const RECIPE_MOONSTEEL_SWORD : Int32 = 13

///|
pub const RECIPE_SILVERFIRE_PICKAXE : Int32 = 14

///|
pub const RECIPE_SILVERFIRE_AXE : Int32 = 15

///|
pub const RECIPE_SILVERFIRE_SHOVEL : Int32 = 16

///|
pub const RECIPE_SILVERFIRE_SWORD : Int32 = 17

///|
#derive(Eq, Debug)
pub(all) enum CraftError {
  UnknownRecipe(Int32)
  RecipeLocked(Int32)
  MissingIngredient(ItemId, Int32)
}

///|
#derive(Eq, Debug)
pub(all) struct ToolRecipeDef {
  id : Int32
  key : String
  output : ItemId
  output_count : Int32
  ingredients : Array[(ItemId, Int32)]
}

///|
/// Looks up a v3 unlockable tool recipe by numeric `recipe_id` (`SC3-C-011`).
pub fn tool_recipe_by_id(recipe_id : Int32) -> ToolRecipeDef? {
  match recipe_id {
    1 =>
      Some({
        id: 1,
        key: "wood_pickaxe",
        output: WoodPickaxe,
        output_count: 1,
        ingredients: [(Planks, 3), (Stick, 2)],
      })
    2 =>
      Some({
        id: 2,
        key: "wood_axe",
        output: WoodAxe,
        output_count: 1,
        ingredients: [(Planks, 3), (Stick, 2)],
      })
    3 =>
      Some({
        id: 3,
        key: "wood_shovel",
        output: WoodShovel,
        output_count: 1,
        ingredients: [(Planks, 1), (Stick, 2)],
      })
    4 =>
      Some({
        id: 4,
        key: "wood_sword",
        output: WoodSword,
        output_count: 1,
        ingredients: [(Planks, 2), (Stick, 1)],
      })
    5 =>
      Some({
        id: 5,
        key: "stone_pickaxe",
        output: StonePickaxe,
        output_count: 1,
        ingredients: [(Cobblestone, 3), (Stick, 2)],
      })
    6 =>
      Some({
        id: 6,
        key: "stone_axe",
        output: StoneAxe,
        output_count: 1,
        ingredients: [(Cobblestone, 3), (Stick, 2)],
      })
    7 =>
      Some({
        id: 7,
        key: "stone_shovel",
        output: StoneShovel,
        output_count: 1,
        ingredients: [(Cobblestone, 1), (Stick, 2)],
      })
    8 =>
      Some({
        id: 8,
        key: "stone_sword",
        output: StoneSword,
        output_count: 1,
        ingredients: [(Cobblestone, 2), (Stick, 1)],
      })
    9 =>
      Some({
        id: 9,
        key: "iron_pickaxe",
        output: IronPickaxe,
        output_count: 1,
        ingredients: [(IronIngot, 3), (Stick, 2)],
      })
    10 =>
      Some({
        id: 10,
        key: "moonsteel_pickaxe",
        output: MoonsteelPickaxe,
        output_count: 1,
        ingredients: [(MoonsteelIngot, 3), (Stick, 2)],
      })
    11 =>
      Some({
        id: 11,
        key: "moonsteel_axe",
        output: MoonsteelAxe,
        output_count: 1,
        ingredients: [(MoonsteelIngot, 3), (Stick, 2)],
      })
    12 =>
      Some({
        id: 12,
        key: "moonsteel_shovel",
        output: MoonsteelShovel,
        output_count: 1,
        ingredients: [(MoonsteelIngot, 1), (Stick, 2)],
      })
    13 =>
      Some({
        id: 13,
        key: "moonsteel_sword",
        output: MoonsteelSword,
        output_count: 1,
        ingredients: [(MoonsteelIngot, 2), (Stick, 1)],
      })
    14 =>
      Some({
        id: 14,
        key: "silverfire_pickaxe",
        output: SilverfirePickaxe,
        output_count: 1,
        ingredients: [(SilverfireIngot, 3), (Stick, 2)],
      })
    15 =>
      Some({
        id: 15,
        key: "silverfire_axe",
        output: SilverfireAxe,
        output_count: 1,
        ingredients: [(SilverfireIngot, 3), (Stick, 2)],
      })
    16 =>
      Some({
        id: 16,
        key: "silverfire_shovel",
        output: SilverfireShovel,
        output_count: 1,
        ingredients: [(SilverfireIngot, 1), (Stick, 2)],
      })
    17 =>
      Some({
        id: 17,
        key: "silverfire_sword",
        output: SilverfireSword,
        output_count: 1,
        ingredients: [(SilverfireIngot, 2), (Stick, 1)],
      })
    _ => None
  }
}

///|
fn is_recipe_unlocked(recipe_id : Int32, unlocked : Array[Int32]) -> Bool {
  for id in unlocked {
    if id == recipe_id {
      return true
    }
  }
  false
}

///|
fn consume_from_inventory(
  inv : Inventory,
  item : ItemId,
  amount : Int32,
) -> Unit {
  let mut rem = amount
  for i in 0..<INVENTORY_SLOTS {
    if rem <= 0 {
      break
    }
    match inv.slots[i] {
      Stack(it, c, d) if it == item && c > 0 =>
        if c <= rem {
          rem = rem - c
          inv.slots[i] = Empty
        } else {
          inv.slots[i] = Stack(it, c - rem, d)
          rem = 0
        }
      _ => ()
    }
  }
}

///|
/// Crafts a tool only if `recipe_id` is in `unlocked` AND every required ingredient
/// is present in `inv` (`SC3-C-011`). Consumes nothing on any failure.
pub fn craft_tool(
  inv : Inventory,
  recipe_id : Int32,
  unlocked : Array[Int32],
) -> Result[Slot, CraftError] {
  let def = match tool_recipe_by_id(recipe_id) {
    Some(d) => d
    None => return Err(UnknownRecipe(recipe_id))
  }
  if !is_recipe_unlocked(recipe_id, unlocked) {
    return Err(RecipeLocked(recipe_id))
  }
  for req in def.ingredients {
    let (item, needed) = req
    let have = inv.total_count(item)
    if have < needed {
      return Err(MissingIngredient(item, needed - have))
    }
  }
  for req in def.ingredients {
    let (item, needed) = req
    consume_from_inventory(inv, item, needed)
  }
  Ok(Stack(def.output, def.output_count, def.output.max_durability()))
}
