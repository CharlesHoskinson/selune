///|
/// Pure MoonBit Recipe Journal & Furnace Inspection (`SCG-006`).
/// Built directly from the authoritative `all_recipes()` crafting rules and
/// `smelt_output_for` furnace smelting rules without mutating inventory state.

///|
pub(all) struct RecipeMissing {
  item : ItemId
  required : Int32
  have : Int32
  missing : Int32
}

///|
pub(all) struct RecipeInspection {
  id : String
  output : ItemId
  output_count : Int32
  needs_table : Bool
  width : Int32
  height : Int32
  pattern : Array[ItemId?]
  shapeless : Bool
  missing : Array[RecipeMissing]
  craftable : Bool
}

///|
pub(all) struct FurnaceRecipeEntry {
  input_name : String
  output_name : String
  note : String
  active : Bool
}

///|
pub(all) struct FurnaceInspection {
  primed : Bool
  active_title : String
  next_input_name : String
  expected_output_name : String
  hint : String
  recipes : Array[FurnaceRecipeEntry]
}

///|
/// Filters authoritative crafting recipes available for `station`:
/// - `"inventory"` -> 2x2 hand-craftable recipes (`!needs_table`)
/// - `"crafting"` -> all crafting-table recipes (`all_recipes()`)
pub fn recipes_for_station(station : String) -> Array[Recipe] {
  let out : Array[Recipe] = []
  let is_table = station == "crafting"
  for r in all_recipes() {
    if is_table || !r.needs_table {
      out.push(r)
    }
  }
  out
}

///|
fn count_required_items(kind : RecipeKind) -> Array[(ItemId, Int32)] {
  let items : Array[ItemId] = []
  let counts : Array[Int32] = []
  fn add_item(it : ItemId) {
    for i in 0..<items.length() {
      if items[i] == it {
        counts[i] = counts[i] + 1
        return
      }
    }
    items.push(it)
    counts.push(1)
  }
  match kind {
    Shaped(_, _, cells) =>
      for c in cells {
        if c is Some(it) {
          add_item(it)
        }
      }
    Shapeless(req) =>
      for it in req {
        add_item(it)
      }
  }
  let res : Array[(ItemId, Int32)] = []
  for i in 0..<items.length() {
    res.push((items[i], counts[i]))
  }
  res
}

///|
/// Read-only inspection of one crafting recipe against `inv` (`SCG-006`).
/// Computes the exact pattern and missing quantities without changing `inv`.
pub fn inspect_crafting_recipe(
  recipe_id : String,
  inv : Inventory,
) -> RecipeInspection? {
  let mut found : Recipe? = None
  for r in all_recipes() {
    if r.id == recipe_id || r.output.to_key() == recipe_id {
      found = Some(r)
      break
    }
  }
  let r = match found {
    Some(rec) => rec
    None => return None
  }
  let reqs = count_required_items(r.kind)
  let missing : Array[RecipeMissing] = []
  let mut craftable = true
  for pair in reqs {
    let (it, need) = pair
    let have = inv.total_count(it)
    let miss = if have >= need { 0 } else { need - have }
    if miss > 0 {
      craftable = false
    }
    missing.push({ item: it, required: need, have, missing: miss, })
  }
  let (width, height, pattern, shapeless) = match r.kind {
    Shaped(w, h, cells) => (w, h, cells, false)
    Shapeless(list) => {
      let cells : Array[ItemId?] = []
      for it in list {
        cells.push(Some(it))
      }
      (list.length(), 1, cells, true)
    }
  }
  Some({
    id: r.id,
    output: r.output,
    output_count: r.output_count,
    needs_table: r.needs_table,
    width,
    height,
    pattern,
    shapeless,
    missing,
    craftable,
  })
}

///|
/// Read-only inspection of a Silverfire Furnace's live state and smelting recipes (`SCG-006`).
/// When `furn.alloy_primed` is true, explicitly identifies `Tears Shard` as the next input
/// and `Silverfire Ingot` as the expected output.
pub fn inspect_furnace_recipes(furn : Furnace) -> FurnaceInspection {
  let cur_in_opt = match furn.input {
    Stack(it, c, _) if c > 0 => Some(it)
    _ => None
  }
  let (active_title, next_input_name, expected_output_name, hint) = if furn.alloy_primed {
    (
      "Silverfire Alloy (Primed)", "Tears Shard", "Silverfire Ingot", "Crucible primed with Iron Ingot. Insert Tears Shard to smelt Silverfire Ingot.",
    )
  } else {
    match cur_in_opt {
      Some(in_item) => {
        let (out_opt, primes) = smelt_output_for(in_item, false)
        if primes {
          (
            "Silverfire Alloy Priming", "Tears Shard", "Silverfire Ingot", "Iron Ingot primes the crucible. Next input: Tears Shard -> Silverfire Ingot.",
          )
        } else {
          match out_opt {
            Some(out_item) =>
              (
                "Smelting " + in_item.display_name(),
                in_item.display_name(),
                out_item.display_name(),
                in_item.display_name() +
                " smelts into " +
                out_item.display_name() +
                ".",
              )
            None =>
              (
                "Furnace Idle", "Raw Ore or Food", "Ingot or Cooked Food", "Insert ore, sand, cobblestone, or food with fuel to smelt.",
              )
          }
        }
      }
      None =>
        (
          "Furnace Recipes", "Raw Ore / Iron Ingot", "Ingots / Silverfire Ingot",
          "Smelt ores or prime with Iron Ingot + Tears Shard for Silverfire Ingot.",
        )
    }
  }
  let recipes : Array[FurnaceRecipeEntry] = [
    {
      input_name: "Raw Iron",
      output_name: "Iron Ingot",
      note: "Recovery & tools",
      active: cur_in_opt == Some(RawIron),
    },
    {
      input_name: "Raw Moonsteel",
      output_name: "Moonsteel Ingot",
      note: "Tier 3 gear",
      active: cur_in_opt == Some(RawMoonsteel),
    },
    {
      input_name: "Iron Ingot -> Tears Shard",
      output_name: "Silverfire Ingot",
      note: if furn.alloy_primed {
        "PRIMED: add Tears Shard -> Silverfire Ingot"
      } else {
        "Prime with Iron Ingot, then add Tears Shard"
      },
      active: furn.alloy_primed ||
      cur_in_opt == Some(IronIngot) ||
      cur_in_opt == Some(TearsShard),
    },
    {
      input_name: "Sand / Starlight Sand",
      output_name: "Starlight Glass",
      note: "Windows & lanterns",
      active: cur_in_opt == Some(Sand) || cur_in_opt == Some(StarlightSand),
    },
    {
      input_name: "Cobblestone",
      output_name: "Stone",
      note: "Building stone",
      active: cur_in_opt == Some(Cobblestone),
    },
    {
      input_name: "Raw Glow-Mutton",
      output_name: "Glow-Mutton",
      note: "+6 hunger",
      active: cur_in_opt == Some(RawGlowMutton),
    },
    {
      input_name: "Starroot",
      output_name: "Baked Starroot",
      note: "+5 hunger",
      active: cur_in_opt == Some(Starroot),
    },
  ]
  {
    primed: furn.alloy_primed,
    active_title,
    next_input_name,
    expected_output_name,
    hint,
    recipes,
  }
}
