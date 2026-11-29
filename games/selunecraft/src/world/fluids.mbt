///|
/// Bounded scheduled block-update simulation (`SC2-011`):
/// - At most `MAX_UPDATES_PER_TICK = 512` updates processed per simulation tick.
/// - Flowing water: level nibble `0` = source, `1..7` = flowing (spreads at most 7 blocks horizontally).
/// - Gravity blocks (`BLOCK_SAND`, `BLOCK_STARLIGHT_SAND`): unsupported blocks emit
///   `FallingBlockSpawn` events so `src/web` spawns falling block entities in `src/entities`.

///|
pub const MAX_UPDATES_PER_TICK : Int = 512

///|
/// Enqueue `(x, y, z)` for block simulation (deduplicated).
pub fn World::schedule_block_update(
  self : World,
  x : Int,
  y : Int,
  z : Int,
) -> Unit {
  if x < 0 || x >= WORLD_W || y < 0 || y >= WORLD_H || z < 0 || z >= WORLD_D {
    return
  }
  let p = pack_coord(x, y, z)
  if !self.update_queued.contains(p) {
    self.update_queued.set(p, true)
    self.update_queue.push(p)
  }
}

///|
/// Schedule all 6 orthogonal neighbors of `(x, y, z)`.
pub fn World::schedule_neighbors(
  self : World,
  x : Int,
  y : Int,
  z : Int,
) -> Unit {
  self.schedule_block_update(x + 1, y, z)
  self.schedule_block_update(x - 1, y, z)
  self.schedule_block_update(x, y + 1, z)
  self.schedule_block_update(x, y - 1, z)
  self.schedule_block_update(x, y, z + 1)
  self.schedule_block_update(x, y, z - 1)
}

///|
/// Number of currently queued block updates awaiting future ticks.
pub fn World::pending_update_count(self : World) -> Int {
  self.update_queue.length() - self.update_head
}

///|
/// Re-enqueue a deferred falling block when `src/entities`'s falling-block pool is full.
pub fn World::defer_falling_block(
  self : World,
  ev : FallingBlockSpawn,
) -> Unit {
  let _ = self.set_block_with_meta(ev.x, ev.y, ev.z, ev.block_id, ev.meta)
  self.schedule_block_update(ev.x, ev.y, ev.z)
}

///|
fn World::water_has_feeder(
  self : World,
  x : Int,
  y : Int,
  z : Int,
  level : Int,
) -> Bool {
  if y + 1 < WORLD_H && self.get_block(x, y + 1, z) == BLOCK_WATER {
    return true
  }
  let dirs : Array[(Int, Int)] = [(1, 0), (-1, 0), (0, 1), (0, -1)]
  for d in dirs {
    let nx = x + d.0
    let nz = z + d.1
    if self.get_block(nx, y, nz) == BLOCK_WATER {
      let nlv = self.get_meta(nx, y, nz) & 7
      if nlv < level {
        return true
      }
    }
  }
  false
}

///|
/// Process up to `MAX_UPDATES_PER_TICK` (512) queued block updates for one 50 ms tick.
/// Returns `(processed_count, falling_block_spawns)`.
pub fn World::step_block_updates(
  self : World,
) -> (Int, Array[FallingBlockSpawn]) {
  let falls : Array[FallingBlockSpawn] = []
  let mut processed = 0
  while processed < MAX_UPDATES_PER_TICK &&
    self.update_head < self.update_queue.length() {
    let p = self.update_queue[self.update_head]
    self.update_head = self.update_head + 1
    self.update_queued.remove(p)
    processed = processed + 1
    let x = p & 127
    let z = (p >> 7) & 127
    let y = p >> 14
    let id = self.get_block(x, y, z)
    if block_is_gravity(id) {
      if y > 1 {
        let below = self.get_block(x, y - 1, z)
        if below == BLOCK_AIR || below == BLOCK_WATER {
          let meta = self.get_meta(x, y, z)
          let _ = self.set_block(x, y, z, BLOCK_AIR)
          falls.push({ x, y, z, block_id: id, meta })
          self.schedule_block_update(x, y + 1, z)
        }
      }
    } else if id == BLOCK_WATER {
      let level = self.get_meta(x, y, z) & 7
      // Flowing water without an upstream feeder recedes cleanly.
      if level > 0 && !self.water_has_feeder(x, y, z, level) {
        if level >= 7 {
          let _ = self.set_block(x, y, z, BLOCK_AIR)
        } else {
          let _ = self.set_block_with_meta(x, y, z, BLOCK_WATER, level + 1)
        }
        continue
      }
      // 1. Flow straight downward into Air (or replace weaker flowing water).
      if y > 1 {
        let below = self.get_block(x, y - 1, z)
        if below == BLOCK_AIR {
          let _ = self.set_block_with_meta(x, y - 1, z, BLOCK_WATER, 1)
          continue
        } else if below == BLOCK_WATER && (self.get_meta(x, y - 1, z) & 7) > 1 {
          let _ = self.set_block_with_meta(x, y - 1, z, BLOCK_WATER, 1)
          continue
        }
      }
      // 2. Spread horizontally up to 7 blocks (`level 0 -> 1 .. -> 7`, stop at 7).
      if level < 7 {
        let can_spread_horiz = level == 0 ||
          y <= 0 ||
          block_is_solid(self.get_block(x, y - 1, z))
        if can_spread_horiz {
          let next_lv = level + 1
          let dirs : Array[(Int, Int)] = [(1, 0), (-1, 0), (0, 1), (0, -1)]
          for d in dirs {
            let nx = x + d.0
            let nz = z + d.1
            if nx < 0 || nx >= WORLD_W || nz < 0 || nz >= WORLD_D {
              continue
            }
            let nb = self.get_block(nx, y, nz)
            if nb == BLOCK_AIR {
              let _ = self.set_block_with_meta(nx, y, nz, BLOCK_WATER, next_lv)
            } else if nb == BLOCK_WATER {
              let nlv = self.get_meta(nx, y, nz) & 7
              if nlv > next_lv {
                let _ = self.set_block_with_meta(
                  nx, y, nz, BLOCK_WATER, next_lv,
                )
              }
            }
          }
        }
      }
    }
  }
  // Compact queue array once drained or head advances past half.
  if self.update_head >= self.update_queue.length() {
    self.update_queue.clear()
    self.update_head = 0
  } else if self.update_head >= 1024 &&
    self.update_head * 2 >= self.update_queue.length() {
    let rem : Array[Int] = []
    for i in self.update_head..<self.update_queue.length() {
      rem.push(self.update_queue[i])
    }
    self.update_queue.clear()
    for v in rem {
      self.update_queue.push(v)
    }
    self.update_head = 0
  }
  (processed, falls)
}
