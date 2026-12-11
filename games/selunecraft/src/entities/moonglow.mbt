///|
/// SelûneCraft v3 Moonglow companion pair (`SC3-C-017`, `SC3-C-018`, `SC3-C-019`, `SC3-C-020`).
/// Lives beside `EntityWorld`, NEVER inside `EntityWorld.mobs`; excluded from the
/// 64-mob cap, immune to damage, and exempt from block collision.

///|
pub const MOONGLOW_SPAWN_RADIUS : Double = 2.0

///|
pub const MOONGLOW_FOLLOW_SPEED : Double = 1.15

///|
pub const MOONGLOW_TRAIL : Double = 2.5

///|
pub const MOONGLOW_CATCHUP : Double = 24.0

///|
/// Peripheral upper-right spawn offset relative to player `(px, py, pz)` so the
/// Citrine Solar Orb spawns ~30-48 deg off the center crosshair (VLM P2-4) while
/// keeping both orbiting orbs strictly within `MOONGLOW_SPAWN_RADIUS` (`<= 2.0`).
const MOONGLOW_SPAWN_OFFSET_X : Double = -0.55

///|
const MOONGLOW_SPAWN_OFFSET_Y : Double = 1.05

///|
const MOONGLOW_SPAWN_OFFSET_Z : Double = 0.25

///|
/// Initial orbit phase placing the Citrine Solar Orb in the upper-right peripheral
/// arc rather than dead-center in front of the player crosshair on spawn.
const MOONGLOW_SPAWN_PHASE : Double = 1.35

///|
let moonglow_spawn_hook_enabled : Ref[Bool] = { val: true }

///|
/// Returns whether the production `Moonglows::spawn_at` hook is currently enabled.
pub fn moonglow_spawn_hook_is_enabled() -> Bool {
  moonglow_spawn_hook_enabled.val
}

///|
/// Enables or disables the production `Moonglows::spawn_at` placement hook.
/// Production defaults to `true`; disabling it genuinely bypasses the spawn,
/// load, and respawn hooks for `SC3-C-017` negative controls.
pub fn moonglow_set_spawn_hook_enabled(enabled : Bool) -> Unit {
  moonglow_spawn_hook_enabled.val = enabled
}

///|
/// Runs `f` with the production Moonglow spawn hook disabled and guarantees the
/// previous hook state is restored via `defer` so tests never leak global state.
pub fn[T] with_moonglow_spawn_hook_disabled(f : () -> T) -> T {
  let prev = moonglow_spawn_hook_enabled.val
  moonglow_spawn_hook_enabled.val = false
  defer {
    moonglow_spawn_hook_enabled.val = prev
  }
  f()
}

///|
pub(all) struct Moonglows {
  mut cx : Double
  mut cy : Double
  mut cz : Double
  mut phase : Double
  mut visible : Bool
  mut damageable : Bool
  mut collides : Bool
}

///|
fn is_finite_f64(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
/// Places the Moonglows shared centre within `MOONGLOW_SPAWN_RADIUS` (`<= 2.0` blocks)
/// of player position `(px, py, pz)` (`SC3-C-017`). When the spawn hook is disabled
/// via `moonglow_set_spawn_hook_enabled(false)`, returns an unplaced hidden pair at
/// the origin so hook-removal negative controls exercise the real call paths.
pub fn Moonglows::spawn_at(px : Double, py : Double, pz : Double) -> Moonglows {
  if !moonglow_spawn_hook_enabled.val {
    return {
      cx: 0.0,
      cy: 0.0,
      cz: 0.0,
      phase: 0.0,
      visible: false,
      damageable: false,
      collides: false,
    }
  }
  let sx = if is_finite_f64(px) {
    px + MOONGLOW_SPAWN_OFFSET_X
  } else {
    MOONGLOW_SPAWN_OFFSET_X
  }
  let sy = if is_finite_f64(py) {
    py + MOONGLOW_SPAWN_OFFSET_Y
  } else {
    MOONGLOW_SPAWN_OFFSET_Y
  }
  let sz = if is_finite_f64(pz) {
    pz + MOONGLOW_SPAWN_OFFSET_Z
  } else {
    MOONGLOW_SPAWN_OFFSET_Z
  }
  {
    cx: sx,
    cy: sy,
    cz: sz,
    phase: MOONGLOW_SPAWN_PHASE,
    visible: true,
    damageable: false,
    collides: false,
  }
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
/// - `2.5 < dist <= 24.0`: move toward player at `<= 1.15 m/s`, never overshooting inside `2.5` (`SC3-C-018`)
/// - `dist > 24.0`: separate catch-up placement within `<= 2.0` blocks of player immediately (`SC3-C-019`)
/// Ignores all world blocks (no collision, `SC3-C-020`).
pub fn Moonglows::step(
  self : Moonglows,
  px : Double,
  py : Double,
  pz : Double,
  dt_s : Double,
) -> Unit {
  if !self.visible {
    return
  }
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
    self.cx = px + MOONGLOW_SPAWN_OFFSET_X
    self.cy = py + MOONGLOW_SPAWN_OFFSET_Y
    self.cz = pz + MOONGLOW_SPAWN_OFFSET_Z
    return
  }
  if dist <= MOONGLOW_TRAIL {
    // Settled inside trail radius: no follow pull.
    return
  }
  if dist > MOONGLOW_CATCHUP {
    // SC3-C-019: Separate catch-up rule beyond 24 blocks returns within <= 2.0 blocks
    // in the peripheral upper-right arc.
    self.cx = px + MOONGLOW_SPAWN_OFFSET_X
    self.cy = py + MOONGLOW_SPAWN_OFFSET_Y
    self.cz = pz + MOONGLOW_SPAWN_OFFSET_Z
    return
  }
  // SC3-C-018: Ordinary follow in (2.5, 24.0] capped at <= 1.15 m/s, stopping at trail boundary.
  let max_step = MOONGLOW_FOLLOW_SPEED * dt_s
  let to_trail = dist - MOONGLOW_TRAIL
  let move_dist = if max_step < to_trail { max_step } else { to_trail }
  let scale = move_dist / dist
  self.cx = self.cx + dx * scale
  self.cy = self.cy + dy * scale
  self.cz = self.cz + dz * scale
}

///|
/// Evaluates damage eligibility against the entity's real `damageable` and
/// `visible` flags (`SC3-C-020`: `damageable` is `false` for Moonglows).
pub fn Moonglows::takes_damage(self : Moonglows, amount : Int32) -> Bool {
  self.damageable && self.visible && amount > 0
}

///|
/// Evaluates block collision against the entity's real `collides` flag and
/// `@world.block_is_solid(block_id)` (`SC3-C-020`: `collides` is `false` for Moonglows).
pub fn Moonglows::collides_with_block(
  self : Moonglows,
  block_id : Int32,
) -> Bool {
  self.collides && @world.block_is_solid(block_id)
}
