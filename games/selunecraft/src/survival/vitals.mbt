///|
/// Player vitals: health `0..20`, hunger `0..20`, oxygen `0..10`, regen, starvation,
/// drowning, fall damage, void death, and respawn at the Moonstone Shrine (`SC2-001`..`SC2-004`).
/// Every health and hunger mutation routes through `@kernel.clamp_vital`,
/// `@kernel.apply_damage`, and `@kernel.apply_food`.

///|
pub const MAX_VITAL : Int = 20

///|
pub const MAX_OXYGEN : Int = 10

///|
pub const HUNGER_DRAIN_MS : Int = 40000

///|
pub const REGEN_INTERVAL_MS : Int = 4000

///|
pub const STARVE_INTERVAL_MS : Int = 4000

///|
pub const OXYGEN_DRAIN_MS : Int = 1000

///|
pub const OXYGEN_REFILL_MS : Int = 200

///|
pub const DROWN_INTERVAL_MS : Int = 1000

///|
pub(all) struct Vitals {
  mut health : Int
  mut hunger : Int
  mut oxygen : Int
  mut dead : Bool
  mut death_cause : String
  mut hunger_timer_ms : Int
  mut regen_timer_ms : Int
  mut starve_timer_ms : Int
  mut oxygen_drain_ms : Int
  mut oxygen_refill_ms : Int
  mut drown_timer_ms : Int
}

///|
pub fn Vitals::new() -> Vitals {
  {
    health: MAX_VITAL,
    hunger: MAX_VITAL,
    oxygen: MAX_OXYGEN,
    dead: false,
    death_cause: "",
    hunger_timer_ms: 0,
    regen_timer_ms: 0,
    starve_timer_ms: 0,
    oxygen_drain_ms: 0,
    oxygen_refill_ms: 0,
    drown_timer_ms: 0,
  }
}

///|
/// Applies damage through `@kernel.apply_damage` (ignored in Creative mode unless `bypass_creative`).
/// Returns `true` if damage actually reduced health.
pub fn Vitals::damage(
  self : Vitals,
  amount : Int,
  cause : String,
  mode : GameMode,
  bypass_creative? : Bool = false,
) -> Bool {
  if self.dead || amount <= 0 {
    return false
  }
  if !bypass_creative && !mode_takes_damage(mode) {
    return false
  }
  let cur = @kernel.clamp_vital(self.health)
  let safe_dmg = if amount < 0 { 0 } else { amount }
  self.health = @kernel.apply_damage(cur, safe_dmg)
  if self.health == 0 {
    self.dead = true
    self.death_cause = cause
  }
  self.health < cur
}

///|
/// Restores hunger from eating a food item through `@kernel.apply_food`.
pub fn Vitals::eat(self : Vitals, item : ItemId) -> Bool {
  let food = item.food_value()
  if self.dead || food <= 0 || self.hunger >= MAX_VITAL {
    return false
  }
  let cur = @kernel.clamp_vital(self.hunger)
  self.hunger = @kernel.apply_food(cur, food)
  true
}

///|
/// Respawns the player with full vitals (20 health, 20 hunger, 10 oxygen) at the Moonstone Shrine (`SC2-004`).
pub fn Vitals::respawn(
  self : Vitals,
  player : @physics.Player,
  world : @world.World,
) -> Unit {
  self.health = MAX_VITAL
  self.hunger = MAX_VITAL
  self.oxygen = MAX_OXYGEN
  self.dead = false
  self.death_cause = ""
  self.hunger_timer_ms = 0
  self.regen_timer_ms = 0
  self.starve_timer_ms = 0
  self.oxygen_drain_ms = 0
  self.oxygen_refill_ms = 0
  self.drown_timer_ms = 0
  player.reset_to_spawn(world)
}

///|
/// Steps all vital rules for `dt_ms` using physical facts from `player`.
/// Returns `(took_damage, death_drops)` — when the player dies, `death_drops` contains
/// every carried item from `inv` so total items are conserved (`SC2-004`).
pub fn Vitals::step(
  self : Vitals,
  dt_ms : Int,
  mode : GameMode,
  diff : Difficulty,
  player : @physics.Player,
  inv : Inventory,
  is_active? : Bool = true,
) -> (Bool, Array[ItemDrop]) {
  if self.dead || dt_ms <= 0 {
    return (false, [])
  }
  let mut hurt = false

  // 1. Void check (Survival: y < -16.0; Creative: y < -64.0)
  if player.y < mode_void_death_y(mode) {
    let _ = self.damage(
      MAX_VITAL,
      "Fell into the Astral Void",
      mode,
      bypass_creative=true,
    )
    hurt = true
  }

  if !self.dead && mode_takes_damage(mode) {
    // 2. Fall damage (`SC2-003`): max(0, floor(distance) - 3)
    if player.last_landed_fall > 0.0 {
      let fall_dmg = @math.floor(player.last_landed_fall).to_int() - 3
      if fall_dmg > 0 {
        if self.damage(fall_dmg, "Fell from a high place", mode) {
          hurt = true
        }
      }
    }
  }

  if !self.dead && mode_drains_hunger(mode) {
    // 3. Hunger drain: 1 every 40 s of activity, doubled when sprinting (`SC2-002`)
    if is_active {
      let rate = if player.sprinting { dt_ms * 2 } else { dt_ms }
      self.hunger_timer_ms = self.hunger_timer_ms + rate
      while self.hunger_timer_ms >= HUNGER_DRAIN_MS {
        self.hunger_timer_ms = self.hunger_timer_ms - HUNGER_DRAIN_MS
        if self.hunger > 0 {
          self.hunger = @kernel.clamp_vital(self.hunger - 1)
        }
      }
    }

    // 4. Natural regeneration at hunger >= 18: +1 health every 4 s (`SC2-002`)
    if self.hunger >= 18 && self.health < MAX_VITAL && self.health > 0 {
      self.regen_timer_ms = self.regen_timer_ms + dt_ms
      while self.regen_timer_ms >= REGEN_INTERVAL_MS && self.health < MAX_VITAL {
        self.regen_timer_ms = self.regen_timer_ms - REGEN_INTERVAL_MS
        self.health = @kernel.clamp_vital(self.health + 1)
      }
    } else {
      self.regen_timer_ms = 0
    }

    // 5. Starvation at hunger == 0: 1 damage every 4 s down to difficulty floor (`SC2-002`)
    if self.hunger == 0 && self.health > 0 {
      let floor_hp = difficulty_starvation_floor(diff)
      self.starve_timer_ms = self.starve_timer_ms + dt_ms
      while self.starve_timer_ms >= STARVE_INTERVAL_MS && !self.dead {
        self.starve_timer_ms = self.starve_timer_ms - STARVE_INTERVAL_MS
        if self.health > floor_hp {
          if self.damage(1, "Starved to death", mode) {
            hurt = true
          }
        }
      }
    } else {
      self.starve_timer_ms = 0
    }
  } else if !self.dead {
    // Creative mode keeps hunger fixed at 20 and oxygen at 10
    self.hunger = MAX_VITAL
    self.oxygen = MAX_OXYGEN
  }

  // 6. Oxygen & drowning (`SC2-003`): 10 bubbles, -1/s underwater, +5/s in air, 2 dmg/s at 0
  if !self.dead && mode_takes_damage(mode) {
    if player.eye_in_water {
      self.oxygen_refill_ms = 0
      let mut rem = dt_ms
      if self.oxygen > 0 {
        self.oxygen_drain_ms = self.oxygen_drain_ms + rem
        rem = 0
        while self.oxygen_drain_ms >= OXYGEN_DRAIN_MS && self.oxygen > 0 {
          self.oxygen_drain_ms = self.oxygen_drain_ms - OXYGEN_DRAIN_MS
          self.oxygen = self.oxygen - 1
        }
        if self.oxygen == 0 && self.oxygen_drain_ms > 0 {
          rem = self.oxygen_drain_ms
          self.oxygen_drain_ms = 0
        }
      }
      if self.oxygen == 0 && rem > 0 {
        self.drown_timer_ms = self.drown_timer_ms + rem
        while self.drown_timer_ms >= DROWN_INTERVAL_MS && !self.dead {
          self.drown_timer_ms = self.drown_timer_ms - DROWN_INTERVAL_MS
          if self.damage(2, "Drowned in Moonwater", mode) {
            hurt = true
          }
        }
      }
    } else {
      self.oxygen_drain_ms = 0
      self.drown_timer_ms = 0
      if self.oxygen < MAX_OXYGEN {
        self.oxygen_refill_ms = self.oxygen_refill_ms + dt_ms
        while self.oxygen_refill_ms >= OXYGEN_REFILL_MS && self.oxygen < MAX_OXYGEN {
          self.oxygen_refill_ms = self.oxygen_refill_ms - OXYGEN_REFILL_MS
          self.oxygen = self.oxygen + 1
        }
      }
    }
  }

  // 7. On death in Survival: drop entire inventory as item entities at death position (`SC2-004`)
  if self.dead {
    let drops = if mode_drops_blocks(mode) {
      inv.drain_all_as_drops(player.x, player.y + 0.5, player.z)
    } else {
      []
    }
    return (hurt, drops)
  }

  (hurt, [])
}
