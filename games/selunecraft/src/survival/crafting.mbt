///|
/// 2x2 hand and 3x3 Moonstone Crafting Table matching & atomic confirmation (`SC2-007`).

///|
fn grid_cell_item(grid : FixedArray[Slot], idx : Int) -> ItemId? {
  if idx < 0 || idx >= grid.length() {
    return None
  }
  match grid[idx] {
    Stack(it, c, _) if c > 0 => Some(it)
    _ => None
  }
}

///|
/// Matches a shaped recipe against `grid` (`grid_size` = 2 or 3) after trimming empty
/// rows and columns (also supports horizontal mirror for asymmetric recipes like axes).
fn matches_shaped(
  grid : FixedArray[Slot],
  grid_size : Int,
  rw : Int,
  rh : Int,
  pat : Array[ItemId?],
) -> Bool {
  let mut min_r = grid_size
  let mut max_r = -1
  let mut min_c = grid_size
  let mut max_c = -1
  for r in 0..<grid_size {
    for c in 0..<grid_size {
      if grid_cell_item(grid, r * grid_size + c) is Some(_) {
        if r < min_r { min_r = r }
        if r > max_r { max_r = r }
        if c < min_c { min_c = c }
        if c > max_c { max_c = c }
      }
    }
  }
  if max_r < min_r || max_c < min_c {
    return false
  }
  let gw = max_c - min_c + 1
  let gh = max_r - min_r + 1
  if gw != rw || gh != rh {
    return false
  }
  // Normal orientation
  let mut ok_normal = true
  for r in 0..<rh {
    for c in 0..<rw {
      if grid_cell_item(grid, (min_r + r) * grid_size + (min_c + c)) !=
        pat[r * rw + c] {
        ok_normal = false
        break
      }
    }
    if !ok_normal {
      break
    }
  }
  if ok_normal {
    return true
  }
  // Horizontally mirrored orientation (e.g., left/right-facing axe)
  let mut ok_mirror = true
  for r in 0..<rh {
    for c in 0..<rw {
      if grid_cell_item(grid, (min_r + r) * grid_size + (min_c + c)) !=
        pat[r * rw + (rw - 1 - c)] {
        ok_mirror = false
        break
      }
    }
    if !ok_mirror {
      break
    }
  }
  ok_mirror
}

///|
/// Matches a shapeless recipe by exact multiset equality against active grid cells.
fn matches_shapeless(
  grid : FixedArray[Slot],
  grid_size : Int,
  req : Array[ItemId],
) -> Bool {
  let present : Array[ItemId] = []
  let cells = grid_size * grid_size
  for i in 0..<cells {
    match grid_cell_item(grid, i) {
      Some(it) => present.push(it)
      None => ()
    }
  }
  if present.length() != req.length() {
    return false
  }
  let used = FixedArray::make(present.length(), false)
  for need in req {
    let mut found = false
    for j in 0..<present.length() {
      if !used[j] && present[j] == need {
        used[j] = true
        found = true
        break
      }
    }
    if !found {
      return false
    }
  }
  true
}

///|
/// Finds the matching recipe for `grid` (`grid_size`: 2 for 2x2 hand grid, 3 for 3x3 table).
pub fn match_recipe(grid : FixedArray[Slot], grid_size : Int) -> Recipe? {
  let gs = if grid_size == 3 { 3 } else { 2 }
  let recipes = all_recipes()
  for rec in recipes {
    if rec.needs_table && gs < 3 {
      continue
    }
    let matched = match rec.kind {
      Shaped(rw, rh, pat) => matches_shaped(grid, gs, rw, rh, pat)
      Shapeless(req) => matches_shapeless(grid, gs, req)
    }
    if matched {
      return Some(rec)
    }
  }
  None
}

///|
/// Previews the output `Slot` for the current crafting grid without mutating any slot.
pub fn craft_preview(grid : FixedArray[Slot], grid_size : Int) -> Slot {
  match match_recipe(grid, grid_size) {
    Some(rec) => Stack(rec.output, rec.output_count, rec.output.max_durability())
    None => Empty
  }
}

///|
/// Atomically confirms a craft: consumes 1 from every non-empty active grid cell
/// and adds the output to `inv`, OR refuses leaving both grid and inventory untouched
/// if no recipe matches or the inventory has no space (`SC2-007`).
/// Returns the output item count added (`0` if refused).
pub fn craft_confirm(inv : Inventory, grid_size : Int) -> Int {
  let gs = if grid_size == 3 { 3 } else { 2 }
  match match_recipe(inv.craft_grid, gs) {
    None => 0
    Some(rec) => {
      if !inv.can_fit(rec.output, rec.output_count) {
        return 0
      }
      // Consume exactly 1 from every non-empty cell in active grid `[0..gs*gs)`
      let cells = gs * gs
      for i in 0..<cells {
        match inv.craft_grid[i] {
          Stack(it, c, d) =>
            if c <= 1 {
              inv.craft_grid[i] = Empty
            } else {
              inv.craft_grid[i] = Stack(it, c - 1, d)
            }
          Empty => ()
        }
      }
      let leftover = inv.add_item(
        rec.output,
        rec.output_count,
        durability=rec.output.max_durability(),
      )
      rec.output_count - leftover
    }
  }
}
