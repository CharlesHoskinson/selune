///|
/// Data-driven SelûneCraft v2 recipe book (`SC2-007`): 28 shaped and shapeless recipes
/// covering planks, sticks, crafting table, furnace, chest, torches, doors, lanterns,
/// marble, glow wool, and pickaxe/axe/shovel/sword across all 4 tool tiers.

///|
#derive(Eq, Debug)
pub(all) enum RecipeKind {
  Shaped(Int32, Int32, Array[ItemId?]) // (width, height, row-major pattern)
  Shapeless(Array[ItemId])
}

///|
pub(all) struct Recipe {
  id : String
  kind : RecipeKind
  output : ItemId
  output_count : Int32
  needs_table : Bool
}

///|
fn pickaxe_recipe(id : String, mat : ItemId, out : ItemId) -> Recipe {
  {
    id,
    kind: Shaped(3, 3, [
      Some(mat),
      Some(mat),
      Some(mat),
      None,
      Some(Stick),
      None,
      None,
      Some(Stick),
      None,
    ]),
    output: out,
    output_count: 1,
    needs_table: true,
  }
}

///|
fn axe_recipe(id : String, mat : ItemId, out : ItemId) -> Recipe {
  {
    id,
    kind: Shaped(2, 3, [
      Some(mat),
      Some(mat),
      Some(mat),
      Some(Stick),
      None,
      Some(Stick),
    ]),
    output: out,
    output_count: 1,
    needs_table: true,
  }
}

///|
fn shovel_recipe(id : String, mat : ItemId, out : ItemId) -> Recipe {
  {
    id,
    kind: Shaped(1, 3, [Some(mat), Some(Stick), Some(Stick)]),
    output: out,
    output_count: 1,
    needs_table: true,
  }
}

///|
fn sword_recipe(id : String, mat : ItemId, out : ItemId) -> Recipe {
  {
    id,
    kind: Shaped(1, 3, [Some(mat), Some(mat), Some(Stick)]),
    output: out,
    output_count: 1,
    needs_table: true,
  }
}

///|
/// Authoritative v2 recipe table (28 recipes >= 24 required by SC2-007).
pub fn all_recipes() -> Array[Recipe] {
  [
    // 1..2: Planks (2x2 shapeless)
    {
      id: "planks_from_wood",
      kind: Shapeless([Wood]),
      output: Planks,
      output_count: 4,
      needs_table: false,
    },
    {
      id: "planks_from_silverpine",
      kind: Shapeless([SilverpineLog]),
      output: Planks,
      output_count: 4,
      needs_table: false,
    },
    // 3: Sticks (2x2 shaped 1x2)
    {
      id: "sticks",
      kind: Shaped(1, 2, [Some(Planks), Some(Planks)]),
      output: Stick,
      output_count: 4,
      needs_table: false,
    },
    // 4: Moonstone Crafting Table (2x2 shaped)
    {
      id: "crafting_table",
      kind: Shaped(2, 2, [
        Some(Planks),
        Some(Planks),
        Some(Planks),
        Some(Planks),
      ]),
      output: CraftingTable,
      output_count: 1,
      needs_table: false,
    },
    // 5: Torch (2x2 shaped 1x2)
    {
      id: "torch",
      kind: Shaped(1, 2, [Some(Coal), Some(Stick)]),
      output: Torch,
      output_count: 4,
      needs_table: false,
    },
    // 6: Silverfire Furnace (3x3 cobble ring)
    {
      id: "furnace",
      kind: Shaped(3, 3, [
        Some(Cobblestone),
        Some(Cobblestone),
        Some(Cobblestone),
        Some(Cobblestone),
        None,
        Some(Cobblestone),
        Some(Cobblestone),
        Some(Cobblestone),
        Some(Cobblestone),
      ]),
      output: Furnace,
      output_count: 1,
      needs_table: true,
    },
    // 7: Moonstone Chest (3x3 planks ring)
    {
      id: "chest",
      kind: Shaped(3, 3, [
        Some(Planks),
        Some(Planks),
        Some(Planks),
        Some(Planks),
        None,
        Some(Planks),
        Some(Planks),
        Some(Planks),
        Some(Planks),
      ]),
      output: Chest,
      output_count: 1,
      needs_table: true,
    },
    // Moonwood Half Block (`SCG-019`: 3x1 planks -> 6 half blocks)
    {
      id: "moonwood_slab",
      kind: Shaped(3, 1, [Some(Planks), Some(Planks), Some(Planks)]),
      output: MoonwoodSlab,
      output_count: 6,
      needs_table: true,
    },
    // 8: Moonwood Door (2x3 planks -> 3 doors)
    {
      id: "door",
      kind: Shaped(2, 3, [
        Some(Planks),
        Some(Planks),
        Some(Planks),
        Some(Planks),
        Some(Planks),
        Some(Planks),
      ]),
      output: Door,
      output_count: 3,
      needs_table: true,
    },
    // 9: Silverfire Lantern (3x3: glass + iron + torch)
    {
      id: "lantern",
      kind: Shaped(3, 3, [
        None,
        Some(IronIngot),
        None,
        Some(Glass),
        Some(Torch),
        Some(Glass),
        None,
        Some(IronIngot),
        None,
      ]),
      output: Lantern,
      output_count: 1,
      needs_table: true,
    },
    // 10: Moon Marble (2x2 stone)
    {
      id: "marble",
      kind: Shaped(2, 2, [Some(Stone), Some(Stone), Some(Stone), Some(Stone)]),
      output: Marble,
      output_count: 4,
      needs_table: false,
    },
    // 11: Tears Crystal block from 4 Tears Shards (2x2)
    {
      id: "tears_crystal_block",
      kind: Shaped(2, 2, [
        Some(TearsShard),
        Some(TearsShard),
        Some(TearsShard),
        Some(TearsShard),
      ]),
      output: TearsCrystal,
      output_count: 1,
      needs_table: false,
    },
    // 12: Glow Torch from Wisp Dust + Stick (2x2 shaped 1x2)
    {
      id: "torch_from_wisp",
      kind: Shaped(1, 2, [Some(WispDust), Some(Stick)]),
      output: Torch,
      output_count: 4,
      needs_table: false,
    },
    // 13..16: Tier 1 Wood tools (speed 2, dur 60)
    pickaxe_recipe("wood_pickaxe", Planks, WoodPickaxe),
    axe_recipe("wood_axe", Planks, WoodAxe),
    shovel_recipe("wood_shovel", Planks, WoodShovel),
    sword_recipe("wood_sword", Planks, WoodSword),
    // 17..20: Tier 2 Stone tools (speed 4, dur 132)
    pickaxe_recipe("stone_pickaxe", Cobblestone, StonePickaxe),
    axe_recipe("stone_axe", Cobblestone, StoneAxe),
    shovel_recipe("stone_shovel", Cobblestone, StoneShovel),
    sword_recipe("stone_sword", Cobblestone, StoneSword),
    // Iron-fitted recovery pickaxe (`SCG-002`: mines Moonsteel ore without camp supplies)
    pickaxe_recipe("iron_pickaxe", IronIngot, IronPickaxe),
    // 21..24: Tier 3 Moonsteel tools (speed 6, dur 251)
    pickaxe_recipe("moonsteel_pickaxe", MoonsteelIngot, MoonsteelPickaxe),
    axe_recipe("moonsteel_axe", MoonsteelIngot, MoonsteelAxe),
    shovel_recipe("moonsteel_shovel", MoonsteelIngot, MoonsteelShovel),
    sword_recipe("moonsteel_sword", MoonsteelIngot, MoonsteelSword),
    // 25..28: Tier 4 Silverfire tools (speed 9, dur 1562)
    pickaxe_recipe("silverfire_pickaxe", SilverfireIngot, SilverfirePickaxe),
    axe_recipe("silverfire_axe", SilverfireIngot, SilverfireAxe),
    shovel_recipe("silverfire_shovel", SilverfireIngot, SilverfireShovel),
    sword_recipe("silverfire_sword", SilverfireIngot, SilverfireSword),
  ]
}
