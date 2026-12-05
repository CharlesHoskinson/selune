///|
/// SelûneCraft v3 Moonglow companion pair (`SC3-C-017`, `SC3-C-018`, `SC3-C-019`, `SC3-C-020`).
/// Lives beside `EntityWorld`, NEVER inside `EntityWorld.mobs`; excluded from the
/// 64-mob cap, immune to damage, and exempt from block collision.

///|
pub const MOONGLOW_SPAWN_RADIUS : Double = 2.0

///|
pub const MOONGLOW_FOLLOW_SPEED : Double = 3.0

///|
pub const MOONGLOW_TRAIL : Double = 2.5

///|
pub const MOONGLOW_CATCHUP : Double = 24.0

///|
const MOONGLOW_SPAWN_OFFSET_Y : Double = 1.0

///|
pub(all) struct Moonglows {
  mut cx : Double
  mut cy : Double
  mut cz : Double
  mut phase : Double
  mut visible : Bool
}

///|
fn is_finite_f64(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
/// Places the Moonglows shared centre within `MOONGLOW_SPAWN_RADIUS` (`<= 2.0` blocks)
/// of player position `(px, py, pz)` (`SC3-C-017`).
pub fn Moonglows::spawn_at(px : Double, py : Double, pz : Double) -> Moonglows {
  let sx = if is_finite_f64(px) { px } else { 0.0 }
  let sy = if is_finite_f64(py) { py + MOONGLOW_SPAWN_OFFSET_Y } else { MOONGLOW_SPAWN_OFFSET_Y }
  let sz = if is_finite_f64(pz) { pz } else { 0.0 }
  { cx: sx, cy: sy, cz: sz, phase: 0.0, visible: true }
}

///|
/// Euclidean distance from the Moonglows shared centre to `(px, py, pz)`.
pub fn Moonglows::distance_to(
  self : Moonglows,
  px : Double,
  py : Double,
  pz : Double,
) -> Double {
  let dx = self.cx - px
  let dy = self.cy - py
  let dz = self.cz - pz
  (dx * dx + dy * dy + dz * dz).sqrt()
}

///|
/// Steps the Moonglows toward player position `(px, py, pz)` over `dt_s` seconds:
/// - `dist <= 2.5`: settled (no follow pull)
/// - `2.5 < dist <= 24.0`: move toward player at `<= 3.0 m/s`, never overshooting inside `2.5` (`SC3-C-018`)
/// - `dist > 24.0`: separate catch-up placement within `<= 2.0` blocks of player immediately (`SC3-C-019`)
/// Ignores all world blocks (no collision, `SC3-C-020`).
pub fn Moonglows::step(
  self : Moonglows,
  px : Double,
  py : Double,
  pz : Double,
  dt_s : Double,
) -> Unit {
  if !is_finite_f64(px) || !is_finite_f64(py) || !is_finite_f64(pz) {
    return
  }
  if !is_finite_f64(dt_s) || dt_s <= 0.0 {
    return
  }
  self.phase = self.phase + dt_s
  let dx = px - self.cx
  let dy = py - self.cy
  let dz = pz - self.cz
  let dist = (dx * dx + dy * dy + dz * dz).sqrt()
  if !is_finite_f64(dist) {
    self.cx = px
    self.cy = py + MOONGLOW_SPAWN_OFFSET_Y
    self.cz = pz
    return
  }
  if dist <= MOONGLOW_TRAIL {
    // Settled inside trail radius: no follow pull.
    return
  }
  if dist > MOONGLOW_CATCHUP {
    // SC3-C-019: Separate catch-up rule beyond 24 blocks returns within <= 2.0 blocks.
    self.cx = px
    self.cy = py + MOONGLOW_SPAWN_OFFSET_Y
    self.cz = pz
    return
  }
  // SC3-C-018: Ordinary follow in (2.5, 24.0] capped at <= 3.0 m/s, stopping at trail boundary.
  let max_step = MOONGLOW_FOLLOW_SPEED * dt_s
  let to_trail = dist - MOONGLOW_TRAIL
  let move_dist = if max_step < to_trail { max_step } else { to_trail }
  let scale = move_dist / dist
  self.cx = self.cx + dx * scale
  self.cy = self.cy + dy * scale
  self.cz = self.cz + dz * scale
}

///|
/// Moonglows are immune to damage (`SC3-C-020`).
pub fn Moonglows::takes_damage(_self : Moonglows, _amount : Int32) -> Bool {
  false
}

///|
/// Moonglows pass through all blocks without collision (`SC3-C-020`).
pub fn Moonglows::collides_with_block(
  _self : Moonglows,
  _block_id : Int32,
) -> Bool {
  false
}
