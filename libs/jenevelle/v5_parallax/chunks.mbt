///|
/// Bounded transactional chunk window recycler and deterministic sparse prop
/// mapper (`SWBP-016`–`SWBP-021`).

///|
/// `SWBP-019`: Pure deterministic mapping from `(layer_id, seed, chunk_idx)` to
/// `Empty` or `Piece(variant)`. Depends ONLY on identity — never on travel
/// history, direction, or renderer generation — so recovery rebuilds identically.
pub fn deterministic_sparse_piece(
  layer_id : String,
  seed : Int64,
  chunk_idx : Int,
  density_num : Int,
  density_den : Int,
  variant_count : Int,
) -> SparseSlotContent {
  if density_num <= 0 || density_den <= 0 || variant_count <= 0 {
    return Empty
  }
  let key = layer_id + "|" + seed.to_string() + "|" + chunk_idx.to_string()
  let digest = @v5_shader.sha256_string_hex(key)
  // Extract first 8 hex digits into a positive 31-bit integer
  let h0 = hex_prefix_u31(digest, 0)
  let h1 = hex_prefix_u31(digest, 8)
  if density_num >= density_den || h0 % density_den < density_num {
    Piece(variant=h1 % variant_count)
  } else {
    Empty
  }
}

///|
fn hex_nibble(ch : Char) -> Int {
  if ch >= '0' && ch <= '9' {
    ch.to_int() - '0'.to_int()
  } else if ch >= 'a' && ch <= 'f' {
    10 + (ch.to_int() - 'a'.to_int())
  } else if ch >= 'A' && ch <= 'F' {
    10 + (ch.to_int() - 'A'.to_int())
  } else {
    0
  }
}

///|
fn hex_prefix_u31(hex : String, start : Int) -> Int {
  let arr = hex.to_array()
  let mut acc = 0
  let mut i = 0
  while i < 7 && start + i < arr.length() {
    acc = (acc << 4) | hex_nibble(arr[start + i])
    i += 1
  }
  if acc < 0 {
    -acc
  } else {
    acc
  }
}

///|
/// Mutable per-layer chunk pool maintaining separate logical-slot and
/// allocated-sprite ledgers, exact single-release accounting, and transactional
/// staging rollback (`SWBP-017`–`SWBP-021`).
#derive(Debug)
pub struct ChunkPoolState {
  layer_id : String
  max_capacity : Int
  active_slots : Map[Int, Int]
  active_sprites : Map[Int, Int]
  mut next_slot_id : Int
  mut next_sprite_id : Int
  mut initial_filled : Bool
  mut initial_indices : Array[Int]
  initial_slot_ids : Map[Int, Bool]
  outbound_live_slot_ids : Map[Int, Bool]
  mut post_fill_slot_spawns : Int
  mut post_fill_slot_frees : Int
  mut post_fill_sprite_spawns : Int
  mut post_fill_sprite_frees : Int
  mut total_slot_allocations : Int
  mut total_sprite_allocations : Int
  mut double_free_violations : Int
  mut rolled_back_stagings : Int
  mut staging_fault_after : Int?
}

///|
pub fn ChunkPoolState::new(
  layer_id : String,
  max_capacity : Int,
) -> Result[ChunkPoolState, ParallaxError] {
  if max_capacity < 1 {
    return Err(
      InvalidDimension(layer_id~, field="max_capacity", value=max_capacity),
    )
  }
  Ok({
    layer_id,
    max_capacity,
    active_slots: Map([]),
    active_sprites: Map([]),
    next_slot_id: 1,
    next_sprite_id: 1,
    initial_filled: false,
    initial_indices: [],
    initial_slot_ids: Map([]),
    outbound_live_slot_ids: Map([]),
    post_fill_slot_spawns: 0,
    post_fill_slot_frees: 0,
    post_fill_sprite_spawns: 0,
    post_fill_sprite_frees: 0,
    total_slot_allocations: 0,
    total_sprite_allocations: 0,
    double_free_violations: 0,
    rolled_back_stagings: 0,
    staging_fault_after: None,
  })
}

///|
pub fn ChunkPoolState::set_staging_fault_after(
  self : ChunkPoolState,
  limit : Int?,
) -> Unit {
  self.staging_fault_after = limit
}

///|
pub fn ChunkPoolState::live_slot_count(self : ChunkPoolState) -> Int {
  self.active_slots.length()
}

///|
pub fn ChunkPoolState::live_sprite_count(self : ChunkPoolState) -> Int {
  self.active_sprites.length()
}

///|
pub fn ChunkPoolState::live_sorted_indices(self : ChunkPoolState) -> Array[Int] {
  let out : Array[Int] = []
  self.active_slots.each((idx, _) => out.push(idx))
  out.sort()
  out
}

///|
pub fn ChunkPoolState::has_any_double_free(self : ChunkPoolState) -> Bool {
  self.double_free_violations > 0
}

///|
/// Total map entries retained across all bounded tables in `ChunkPoolState`
/// (`P2D-R1-H05`: strictly bounded by `4 * max_capacity`, independent of travel).
pub fn ChunkPoolState::retained_map_entries(self : ChunkPoolState) -> Int {
  self.active_slots.length() +
  self.active_sprites.length() +
  self.initial_slot_ids.length() +
  self.outbound_live_slot_ids.length()
}

///|
/// Returns the live slot instance ID for `chunk_idx`, if present.
pub fn ChunkPoolState::slot_id_for(
  self : ChunkPoolState,
  chunk_idx : Int,
) -> Int? {
  self.active_slots.get(chunk_idx)
}

///|
/// Returns sorted active non-initial slot IDs still live in the pool.
pub fn ChunkPoolState::live_non_initial_slot_ids(
  self : ChunkPoolState,
) -> Array[Int] {
  let out : Array[Int] = []
  self.outbound_live_slot_ids.each((sid, _) => out.push(sid))
  out.sort()
  out
}

///|
/// Rebuilds sprite allocations from the currently live logical chunk indices
/// after backend / device recovery (`SWBP-019`).
pub fn ChunkPoolState::rebuild_backend_sprites(
  self : ChunkPoolState,
  mode : ParallaxMode,
) -> Int {
  self.active_sprites.clear()
  let indices = self.live_sorted_indices()
  let mut rebuilt = 0
  for idx in indices {
    let needs_sprite = match mode {
      StripChunks(_) => true
      SparseChunks(seed~, density_num~, density_den~, variant_count~, ..) =>
        match
          deterministic_sparse_piece(
            self.layer_id,
            seed,
            idx,
            density_num,
            density_den,
            variant_count,
          ) {
          Piece(_) => true
          Empty => false
        }
      _ => false
    }
    if needs_sprite {
      let sp_id = self.next_sprite_id
      self.next_sprite_id += 1
      self.active_sprites.set(idx, sp_id)
      rebuilt += 1
    }
  }
  rebuilt
}

///|
/// Pure pre-check validating whether staging `[first, last]` can succeed without
/// mutating live state (used by `ParallaxPlanner::commit_frame` for multi-layer
/// atomic rollback).
pub fn ChunkPoolState::can_stage_window(
  self : ChunkPoolState,
  first : Int,
  last : Int,
) -> Result[Unit, ParallaxError] {
  if !check_window_fits_capacity(first, last, self.max_capacity) {
    let needed = if last >= first { last - first + 1 } else { 0 }
    return Err(
      CapacityExceeded(
        layer_id=self.layer_id,
        needed~,
        capacity=self.max_capacity,
      ),
    )
  }
  match self.staging_fault_after {
    Some(limit) => {
      let mut needed_new = 0
      let mut idx = first
      while idx <= last {
        if !self.active_slots.contains(idx) {
          if needed_new >= limit {
            self.rolled_back_stagings += needed_new
            return Err(
              StagingAllocationFailed(layer_id=self.layer_id, chunk_idx=idx),
            )
          }
          needed_new += 1
        }
        idx += 1
      }
      Ok(())
    }
    None => Ok(())
  }
}

///|
/// `SWBP-017`–`SWBP-021`: Reconciles `active_slots` and `active_sprites` directly
/// from the current set to the inclusive range `[first, last]` in `O(|old| + |new|)`.
/// Validates capacity via the proved kernel and stages all new allocations BEFORE
/// mutating live state; on failure rolls back every staged allocation cleanly.
pub fn reconcile_chunk_window(
  pool : ChunkPoolState,
  first : Int,
  last : Int,
  mode : ParallaxMode,
) -> Result[ChunkReconcileDelta, ParallaxError] {
  if !check_window_fits_capacity(first, last, pool.max_capacity) {
    let needed = if last >= first { last - first + 1 } else { 0 }
    return Err(
      CapacityExceeded(
        layer_id=pool.layer_id,
        needed~,
        capacity=pool.max_capacity,
      ),
    )
  }

  // Stage new slots/sprites first without touching live active maps
  let staged_slots : Array[(Int, Int)] = []
  let staged_sprites : Array[(Int, Int)] = []
  let retained_slots : Array[Int] = []
  let mut temp_next_slot = pool.next_slot_id
  let mut temp_next_sprite = pool.next_sprite_id
  let mut staged_count = 0

  let mut idx = first
  while idx <= last {
    if pool.active_slots.contains(idx) {
      retained_slots.push(idx)
    } else {
      match pool.staging_fault_after {
        Some(limit) =>
          if staged_count >= limit {
            // Transactional rollback: return every staged allocation, mutate nothing live
            pool.rolled_back_stagings += staged_slots.length()
            return Err(
              StagingAllocationFailed(layer_id=pool.layer_id, chunk_idx=idx),
            )
          }
        None => ()
      }
      let slot_id = temp_next_slot
      temp_next_slot += 1
      staged_slots.push((idx, slot_id))
      staged_count += 1
      let needs_sprite = match mode {
        StripChunks(_) => true
        SparseChunks(seed~, density_num~, density_den~, variant_count~, ..) =>
          match
            deterministic_sparse_piece(
              pool.layer_id,
              seed,
              idx,
              density_num,
              density_den,
              variant_count,
            ) {
            Piece(_) => true
            Empty => false
          }
        _ => false
      }
      if needs_sprite {
        let sprite_id = temp_next_sprite
        temp_next_sprite += 1
        staged_sprites.push((idx, sprite_id))
      }
    }
    idx += 1
  }

  // Identify exiting indices (old \ new)
  let exiting : Array[Int] = []
  pool.active_slots.each((old_idx, _) => {
    if old_idx < first || old_idx > last {
      exiting.push(old_idx)
    }
  })
  exiting.sort()

  // Commit phase: release exiting slots/sprites once, bounded O(max_capacity) memory
  let freed_slots : Array[Int] = []
  let freed_sprites : Array[Int] = []
  for old_idx in exiting {
    match pool.active_slots.get(old_idx) {
      Some(slot_id) => {
        pool.active_slots.remove(old_idx)
        pool.outbound_live_slot_ids.remove(slot_id)
        freed_slots.push(old_idx)
        if pool.initial_filled {
          pool.post_fill_slot_frees += 1
        }
      }
      None => pool.double_free_violations += 1
    }
    match pool.active_sprites.get(old_idx) {
      Some(_) => {
        pool.active_sprites.remove(old_idx)
        freed_sprites.push(old_idx)
        if pool.initial_filled {
          pool.post_fill_sprite_frees += 1
        }
      }
      None => ()
    }
  }

  // Commit staged slots/sprites
  let spawned_slots : Array[Int] = []
  let spawned_sprites : Array[Int] = []
  pool.next_slot_id = temp_next_slot
  pool.next_sprite_id = temp_next_sprite
  for pair in staged_slots {
    let (new_idx, slot_id) = pair
    pool.active_slots.set(new_idx, slot_id)
    spawned_slots.push(new_idx)
    pool.total_slot_allocations += 1
    if pool.initial_filled {
      pool.post_fill_slot_spawns += 1
      pool.outbound_live_slot_ids.set(slot_id, true)
    } else {
      pool.initial_slot_ids.set(slot_id, true)
    }
  }
  for pair in staged_sprites {
    let (new_idx, sprite_id) = pair
    pool.active_sprites.set(new_idx, sprite_id)
    spawned_sprites.push(new_idx)
    pool.total_sprite_allocations += 1
    if pool.initial_filled {
      pool.post_fill_sprite_spawns += 1
    }
  }
  if !pool.initial_filled {
    pool.initial_filled = true
    pool.initial_indices = pool.live_sorted_indices()
  }

  Ok({
    first,
    last,
    live_slot_count: pool.active_slots.length(),
    live_sprite_count: pool.active_sprites.length(),
    retained_slots,
    spawned_slots,
    freed_slots,
    spawned_sprites,
    freed_sprites,
  })
}
