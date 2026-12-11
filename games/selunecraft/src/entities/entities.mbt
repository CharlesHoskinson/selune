///|
/// SelûneCraft v2 Entity Table, Living Mobs, AI, Spawning, Melee Combat, Item Entities & Falling Blocks (`SC2-004`, `SC2-011`, `SC2-012`).
/// Fixed capacities: `MAX_MOBS = 64`, `MAX_ITEMS = 256`, `MAX_FALLING_BLOCKS = 64`.
/// Uses deterministic `@world.Xorshift64` RNG so `libs/sim` night replays are identical.

///|
pub const MAX_MOBS : Int32 = 64

///|
pub const MAX_ITEMS : Int32 = 256

///|
pub const MAX_FALLING_BLOCKS : Int32 = 64

///|
pub const ITEM_DESPAWN_MS : Int32 = 300000 // 5 minutes (`SC2-004`)

///|
pub const ITEM_PICKUP_RADIUS : Double = 1.5 // `SC2-005`

///|
pub const MANUAL_DROP_PICKUP_DELAY_MS : Int32 = 1200

///|
pub const ITEM_MERGE_RADIUS : Double = 3.0 // `P0-3`

///|
pub const SHRINE_CENTER_X : Double = 56.5

///|
pub const SHRINE_CENTER_Z : Double = 56.5

///|
pub const SHRINE_SANCTUARY_RADIUS : Double = 18.0 // `P0-5`

///|
/// Returns true if `(x, z)` lies strictly inside the 18-block Moonstone Shrine sanctuary (`P0-5`).
pub fn is_in_shrine_sanctuary(x : Double, z : Double) -> Bool {
  if x.is_nan() || x.is_inf() || z.is_nan() || z.is_inf() {
    return false
  }
  let dx = x - SHRINE_CENTER_X
  let dz = z - SHRINE_CENTER_Z
  let r2 = SHRINE_SANCTUARY_RADIUS * SHRINE_SANCTUARY_RADIUS
  let sx = @math.floor(x).to_int() - 56
  let sz = @math.floor(z).to_int() - 56
  dx * dx + dz * dz < r2 || sx * sx + sz * sz < 324
}

///|
pub const MELEE_RANGE : Double = 4.2 // `SC2-012` / v3 forgiving melee reach

///|
pub const INVULN_DURATION_MS : Int32 = 500 // `SC2-012`

///|
pub const KNOCKBACK_HORIZ : Double = 0.4 // `SC2-012`

///|
pub const KNOCKBACK_VERT : Double = 0.36 // `SC2-012`

///|
pub const ENTITY_INSTANCE_FLOATS : Int32 = 8 // `[kind, x, y, z, yaw, anim, health, flags]`

///|
#derive(Eq, Debug)
pub(all) enum MobKind {
  MoonWisp // kind 0: passive, floats, HP 4, drops 1 WispDust
  GlowSheep // kind 1: passive, HP 8, drops 1-2 RawGlowMutton + 1 GlowWool
  UmbraSlime // kind 2: hostile, hops, splits once, HP 8, atk 2, drops 1-2 UmbraGel
  ShadowStalker // kind 3: hostile, A* pathfinder, HP 20, atk 4, drops 0-2 ShadeBone
}

///|
pub fn MobKind::to_int(self : MobKind) -> Int32 {
  match self {
    MoonWisp => 0
    GlowSheep => 1
    UmbraSlime => 2
    ShadowStalker => 3
  }
}

///|
pub fn MobKind::to_key(self : MobKind) -> String {
  match self {
    MoonWisp => "moon_wisp"
    GlowSheep => "glow_sheep"
    UmbraSlime => "umbra_slime"
    ShadowStalker => "shadow_stalker"
  }
}

///|
pub fn MobKind::display_name(self : MobKind) -> String {
  match self {
    MoonWisp => "MoonWisp"
    GlowSheep => "MoonSheep"
    UmbraSlime => "UmbraSlime"
    ShadowStalker => "StarStalker"
  }
}

///|
pub fn MobKind::from_key(s : String) -> MobKind? {
  match s {
    "moon_wisp" => Some(MoonWisp)
    "glow_sheep" => Some(GlowSheep)
    "umbra_slime" => Some(UmbraSlime)
    "shadow_stalker" => Some(ShadowStalker)
    _ => None
  }
}

///|
pub fn MobKind::is_hostile(self : MobKind) -> Bool {
  match self {
    UmbraSlime | ShadowStalker => true
    MoonWisp | GlowSheep => false
  }
}

///|
pub fn MobKind::max_health(self : MobKind) -> Int32 {
  match self {
    MoonWisp => 4
    GlowSheep => 8
    UmbraSlime => 8
    ShadowStalker => 20
  }
}

///|
pub fn MobKind::attack_damage(self : MobKind, is_small : Bool) -> Int32 {
  match self {
    UmbraSlime => if is_small { 1 } else { 2 }
    ShadowStalker => 4
    _ => 0
  }
}

///|
pub fn MobKind::half_width(self : MobKind, is_small : Bool) -> Double {
  match self {
    MoonWisp => 0.3
    GlowSheep => 0.45
    UmbraSlime => if is_small { 0.25 } else { 0.45 }
    ShadowStalker => 0.35
  }
}

///|
pub fn MobKind::height(self : MobKind, is_small : Bool) -> Double {
  match self {
    MoonWisp => 0.6
    GlowSheep => 1.1
    UmbraSlime => if is_small { 0.5 } else { 0.9 }
    ShadowStalker => 1.85
  }
}

///|
#derive(Eq, Debug)
pub(all) enum AiState {
  Idle
  Wander
  Flee
  Chase
  Attack
  Follow
}

///|
pub const STALKER_TELEGRAPH_MS : Int32 = 650 // readable pre-impact strike telegraph (`SCG-020`)

///|
pub(all) enum MeleeAttackOutcome {
  NoTarget
  HitDealt(Int32, AudioHint)
  GlancedInvuln(AudioHint)
}

///|
/// Returns the exact registered combat cue ID for any melee attack outcome:
/// clean hit (`hurt_impact`), invulnerability glance (`combat_glance`), or
/// air miss (`combat_swing`) (`SC2-SFX-002`).
pub fn MeleeAttackOutcome::cue_id(self : MeleeAttackOutcome) -> String {
  match self {
    HitDealt(_, h) => h.cue
    GlancedInvuln(h) => h.cue
    NoTarget => "combat_swing"
  }
}

///|
/// Returns the exact `AudioHint` for any melee attack outcome, supplying a
/// player-origin `combat_swing` hint on air miss (`NoTarget`).
pub fn MeleeAttackOutcome::audio_hint(
  self : MeleeAttackOutcome,
  player : @physics.Player,
) -> AudioHint {
  match self {
    HitDealt(_, h) => h
    GlancedInvuln(h) => h
    NoTarget =>
      {
        cue: "combat_swing",
        x: player.x,
        y: player.y + @physics.PLAYER_EYE_HEIGHT,
        z: player.z,
        entity_id: 0,
      }
  }
}

///|
pub(all) struct Mob {
  kind : MobKind
  mut x : Double
  mut y : Double
  mut z : Double
  mut vx : Double
  mut vy : Double
  mut vz : Double
  mut yaw : Double
  mut health : Int32
  mut ai : AiState
  mut invuln_ms : Int32
  mut state_timer_ms : Int32
  mut attack_cd_ms : Int32
  mut burn_timer_ms : Int32
  mut burning : Bool
  mut is_small : Bool
  mut anim : Double
  mut last_astar_nodes : Int32
  mut telegraph_ms : Int32
  mut strike_origin_x : Double
  mut strike_origin_z : Double
  mut strike_dir_x : Double
  mut strike_dir_z : Double
  mut strike_telegraphed : Bool
}

///|
pub(all) struct ItemEntity {
  item : @survival.ItemId
  mut count : Int32
  durability : Int32
  mut x : Double
  mut y : Double
  mut z : Double
  mut vx : Double
  mut vy : Double
  mut vz : Double
  mut age_ms : Int32
  mut pickup_delay_ms : Int32
}

///|
pub(all) struct FallingBlock {
  block_id : Int32
  meta : Int32
  x : Int32
  mut y : Int32
  z : Int32
  mut tick_acc_ms : Int32
}

///|
pub(all) struct AudioHint {
  cue : String
  x : Double
  y : Double
  z : Double
  entity_id : Int
}

///|
pub(all) struct EntityWorld {
  mobs : FixedArray[Mob?]
  items : FixedArray[ItemEntity?]
  falling : FixedArray[FallingBlock?]
  pending_loot : Array[@survival.ItemDrop]
  rng : @world.Xorshift64
  mut mob_count : Int32
  mut item_count : Int32
  mut falling_count : Int32
  mut spawn_timer_ms : Int32
  mut last_combat_cue : String
  mut last_combat_hint : AudioHint?
  mut last_hit_mob_name : String
  mut last_hit_killed : Bool
  mut last_hit_remaining_hp : Int32
}

///|
pub fn EntityWorld::new(seed : UInt64) -> EntityWorld {
  {
    mobs: FixedArray::make(MAX_MOBS, None),
    items: FixedArray::make(MAX_ITEMS, None),
    falling: FixedArray::make(MAX_FALLING_BLOCKS, None),
    pending_loot: [],
    rng: @world.Xorshift64::new(seed ^ 0xE17171E500002026UL),
    mob_count: 0,
    item_count: 0,
    falling_count: 0,
    spawn_timer_ms: 0,
    last_combat_cue: "",
    last_combat_hint: None,
    last_hit_mob_name: "",
    last_hit_killed: false,
    last_hit_remaining_hp: 0,
  }
}

///|
/// Spawns a mob into the fixed 64-slot pool; returns slot index or `-1` if full (`SC2-012`).
pub fn EntityWorld::spawn_mob(
  self : EntityWorld,
  kind : MobKind,
  x : Double,
  y : Double,
  z : Double,
  health~ : Int32 = -1,
  is_small~ : Bool = false,
) -> Int32 {
  if self.mob_count >= MAX_MOBS {
    return -1
  }
  for i in 0..<MAX_MOBS {
    if self.mobs[i] is None {
      let max_hp = @kernel.clamp_vital(kind.max_health())
      let raw_hp = if health > 0 {
        if health > max_hp {
          max_hp
        } else {
          health
        }
      } else if is_small && kind == UmbraSlime {
        4
      } else {
        max_hp
      }
      let hp = @kernel.clamp_vital(raw_hp)
      self.mobs[i] = Some({
        kind,
        x,
        y,
        z,
        vx: 0.0,
        vy: 0.0,
        vz: 0.0,
        yaw: self.rng.next_double() * 6.2831853,
        health: hp,
        ai: Idle,
        invuln_ms: 0,
        state_timer_ms: 1000 + self.rng.next_int(2500),
        attack_cd_ms: 0,
        burn_timer_ms: 0,
        burning: false,
        is_small,
        anim: 0.0,
        last_astar_nodes: 0,
        telegraph_ms: 0,
        strike_origin_x: x,
        strike_origin_z: z,
        strike_dir_x: 0.0,
        strike_dir_z: 1.0,
        strike_telegraphed: false,
      })
      self.mob_count = self.mob_count + 1
      return i
    }
  }
  -1
}

///|
/// Spawns an item entity into the fixed 256-slot pool; returns slot index or `-1` if full (`SC2-004`, `SC2-012`).
pub fn EntityWorld::spawn_item(
  self : EntityWorld,
  drop : @survival.ItemDrop,
  pickup_delay_ms~ : Int32 = 0,
) -> Int32 {
  if drop.count <= 0 || self.item_count >= MAX_ITEMS {
    return -1
  }
  for i in 0..<MAX_ITEMS {
    if self.items[i] is None {
      self.items[i] = Some({
        item: drop.item,
        count: drop.count,
        durability: drop.durability,
        x: drop.x,
        y: drop.y,
        z: drop.z,
        vx: (self.rng.next_double() - 0.5) * 1.2,
        vy: 2.0,
        vz: (self.rng.next_double() - 0.5) * 1.2,
        age_ms: 0,
        pickup_delay_ms: pickup_delay_ms.clamp(
          min=0,
          max=MANUAL_DROP_PICKUP_DELAY_MS,
        ),
      })
      self.item_count = self.item_count + 1
      return i
    }
  }
  -1
}

///|
/// Restores an item entity directly from a save payload with preserved position and age (`P0-2`).
pub fn EntityWorld::restore_item(
  self : EntityWorld,
  item : @survival.ItemId,
  count : Int32,
  durability : Int32,
  x : Double,
  y : Double,
  z : Double,
  age_ms : Int32,
  pickup_delay_ms~ : Int32 = 0,
) -> Int32 {
  if count <= 0 || self.item_count >= MAX_ITEMS {
    return -1
  }
  for i in 0..<MAX_ITEMS {
    if self.items[i] is None {
      self.items[i] = Some({
        item,
        count,
        durability,
        x,
        y,
        z,
        vx: 0.0,
        vy: 0.0,
        vz: 0.0,
        age_ms,
        pickup_delay_ms: pickup_delay_ms.clamp(
          min=0,
          max=MANUAL_DROP_PICKUP_DELAY_MS,
        ),
      })
      self.item_count = self.item_count + 1
      return i
    }
  }
  -1
}

///|
/// Checks whether `drop` can be fully accepted into the 256-slot item pool via nearby compatible
/// stack merges and/or free slots without losing items (`P0-3`).
pub fn EntityWorld::can_accept_item(
  self : EntityWorld,
  drop : @survival.ItemDrop,
) -> Bool {
  if drop.count <= 0 {
    return false
  }
  let max_s = drop.item.max_stack()
  let mut rem = drop.count
  if max_s > 1 {
    let r2 = ITEM_MERGE_RADIUS * ITEM_MERGE_RADIUS
    for i in 0..<MAX_ITEMS {
      if rem <= 0 {
        return true
      }
      match self.items[i] {
        Some(ent) if ent.item == drop.item &&
          ent.durability == drop.durability &&
          ent.count < max_s => {
          let dx = ent.x - drop.x
          let dy = ent.y - drop.y
          let dz = ent.z - drop.z
          if dx * dx + dy * dy + dz * dz <= r2 {
            rem = rem - (max_s - ent.count)
          }
        }
        _ => ()
      }
    }
  }
  if rem <= 0 {
    return true
  }
  let free_slots = MAX_ITEMS - self.item_count
  let needed_slots = (rem + max_s - 1) / max_s
  free_slots >= needed_slots
}

///|
/// Splits a non-empty drop into single-stack chunks (`1..=item.max_stack()`), so each
/// unmerged entry requires exactly one world item-pool slot.
fn split_drop_into_stacks(
  drop : @survival.ItemDrop,
  out : Array[@survival.ItemDrop],
) -> Unit {
  if drop.count <= 0 {
    return
  }
  let max_s = drop.item.max_stack().max(1)
  let mut rem = drop.count
  while rem > 0 {
    let put = if rem > max_s { max_s } else { rem }
    out.push({
      item: drop.item,
      count: put,
      durability: drop.durability,
      x: drop.x,
      y: drop.y,
      z: drop.z,
    })
    rem = rem - put
  }
}

///|
/// Merges `drop` into compatible nearby world item stacks without allocating any new pool slots.
/// Returns the item count absorbed into existing stacks (`0..=drop.count`).
fn EntityWorld::merge_into_existing_items(
  self : EntityWorld,
  drop : @survival.ItemDrop,
  pickup_delay_ms~ : Int32 = 0,
) -> Int32 {
  if drop.count <= 0 {
    return 0
  }
  let delay = pickup_delay_ms.clamp(min=0, max=MANUAL_DROP_PICKUP_DELAY_MS)
  let max_s = drop.item.max_stack()
  if max_s <= 1 {
    return 0
  }
  let mut rem = drop.count
  let r2 = ITEM_MERGE_RADIUS * ITEM_MERGE_RADIUS
  for i in 0..<MAX_ITEMS {
    if rem <= 0 {
      break
    }
    match self.items[i] {
      Some(ent) if ent.item == drop.item &&
        ent.durability == drop.durability &&
        ent.count < max_s => {
        let dx = ent.x - drop.x
        let dy = ent.y - drop.y
        let dz = ent.z - drop.z
        if dx * dx + dy * dy + dz * dz <= r2 {
          let space = max_s - ent.count
          let add = if rem < space { rem } else { space }
          ent.count = ent.count + add
          ent.age_ms = 0
          if delay > ent.pickup_delay_ms {
            ent.pickup_delay_ms = delay
          }
          rem = rem - add
        }
      }
      _ => ()
    }
  }
  drop.count - rem
}

///|
/// Merges `drop` into compatible nearby item stacks first, then spawns into free slots (`P0-3`).
/// Returns the total item count accepted into the world (`0..drop.count`).
pub fn EntityWorld::spawn_item_or_merge(
  self : EntityWorld,
  drop : @survival.ItemDrop,
  pickup_delay_ms~ : Int32 = 0,
) -> Int32 {
  if drop.count <= 0 {
    return 0
  }
  let delay = pickup_delay_ms.clamp(min=0, max=MANUAL_DROP_PICKUP_DELAY_MS)
  let max_s = drop.item.max_stack()
  let merged = self.merge_into_existing_items(drop, pickup_delay_ms=delay)
  let mut rem = drop.count - merged
  while rem > 0 && self.item_count < MAX_ITEMS {
    let put = if rem > max_s { max_s } else { rem }
    let idx = self.spawn_item(
      {
        item: drop.item,
        count: put,
        durability: drop.durability,
        x: drop.x,
        y: drop.y,
        z: drop.z,
      },
      pickup_delay_ms=delay,
    )
    if idx < 0 {
      break
    }
    rem = rem - put
  }
  drop.count - rem
}

///|
/// Spawns `drops` via merge-first insertion and returns any unplaced remainder drops (`P0-3`).
pub fn EntityWorld::spawn_drops_or_merge(
  self : EntityWorld,
  drops : Array[@survival.ItemDrop],
) -> Array[@survival.ItemDrop] {
  let leftover : Array[@survival.ItemDrop] = []
  for d in drops {
    if d.count <= 0 {
      continue
    }
    let placed = self.spawn_item_or_merge(d)
    if placed < d.count {
      leftover.push({
        item: d.item,
        count: d.count - placed,
        durability: d.durability,
        x: d.x,
        y: d.y,
        z: d.z,
      })
    }
  }
  leftover
}

///|
/// Spawns `drops` into the world item pool or queues any undelivered remainder into
/// `self.pending_loot` so lethal hits and rewards never lose loot when the pool is full (`SCG-003`).
/// Pool slot allocation and queue partitioning are driven directly by the proved
/// `@formal_kernels.loot_pool_queue_step` contract outputs.
/// Returns the number of queued overflow drops recorded in `pending_loot`.
pub fn EntityWorld::spawn_drops_or_queue(
  self : EntityWorld,
  drops : Array[@survival.ItemDrop],
) -> Int32 {
  // 1. Merge into existing nearby stacks first (consumes 0 new pool slots).
  let unmerged : Array[@survival.ItemDrop] = []
  for d in drops {
    if d.count <= 0 {
      continue
    }
    let merged = self.merge_into_existing_items(d)
    if merged < d.count {
      split_drop_into_stacks(
        {
          item: d.item,
          count: d.count - merged,
          durability: d.durability,
          x: d.x,
          y: d.y,
          z: d.z,
        },
        unmerged,
      )
    }
  }
  if unmerged.is_empty() {
    return 0
  }
  // 2. Partition single-stack entries strictly via proved `loot_pool_queue_step` outputs.
  let mut queued_total = 0
  let mut offset = 0
  while offset < unmerged.length() {
    let batch_len = (unmerged.length() - offset).min(64)
    let free_before = (MAX_ITEMS - self.item_count).max(0).min(256)
    let pending_before = self.pending_loot.length().min(1024)
    let (slot_budget, expected_pending) = @formal_kernels.loot_pool_queue_step(
      batch_len, free_before, pending_before,
    )
    let queue_budget = expected_pending - pending_before
    for i in 0..<slot_budget {
      let entry = unmerged[offset + i]
      if self.spawn_item(entry) < 0 {
        self.pending_loot.push(entry)
        queued_total = queued_total + 1
      }
    }
    for j in 0..<queue_budget {
      self.pending_loot.push(unmerged[offset + slot_budget + j])
      queued_total = queued_total + 1
    }
    offset = offset + batch_len
  }
  queued_total
}

///|
/// Drains queued `pending_loot` drops in FIFO order as item-pool capacity returns (`SCG-003`).
/// Each queued drop enters the world at most once and is removed from `pending_loot` on delivery.
/// Pool slot draining and remainder retention are driven directly by the proved
/// `@formal_kernels.loot_pool_drain_step` contract outputs.
pub fn EntityWorld::drain_pending_loot(self : EntityWorld) -> Int32 {
  if self.pending_loot.is_empty() {
    return 0
  }
  // 1. Merge into existing nearby compatible stacks first (consumes 0 new pool slots).
  let unmerged : Array[@survival.ItemDrop] = []
  let mut delivered_entries = 0
  for d in self.pending_loot {
    if d.count <= 0 {
      continue
    }
    let merged = self.merge_into_existing_items(d)
    if merged >= d.count {
      delivered_entries = delivered_entries + 1
    } else {
      split_drop_into_stacks(
        {
          item: d.item,
          count: d.count - merged,
          durability: d.durability,
          x: d.x,
          y: d.y,
          z: d.z,
        },
        unmerged,
      )
    }
  }
  if unmerged.is_empty() {
    self.pending_loot.clear()
    return delivered_entries
  }
  // 2. Drain single-stack entries in FIFO order strictly via proved `loot_pool_drain_step`.
  let free_slots = (MAX_ITEMS - self.item_count).max(0).min(256)
  let window_n = unmerged.length().min(1024)
  let (drain_budget, expected_rem) = @formal_kernels.loot_pool_drain_step(
    window_n, free_slots,
  )
  let remaining : Array[@survival.ItemDrop] = []
  for i in 0..<drain_budget {
    let entry = unmerged[i]
    if self.spawn_item(entry) >= 0 {
      delivered_entries = delivered_entries + 1
    } else {
      remaining.push(entry)
    }
  }
  for j in 0..<expected_rem {
    remaining.push(unmerged[drain_budget + j])
  }
  for k in window_n..<unmerged.length() {
    remaining.push(unmerged[k])
  }
  self.pending_loot.clear()
  for r in remaining {
    self.pending_loot.push(r)
  }
  delivered_entries
}

///|
/// Restores one validated pending mob loot drop during save loading (`SCG-003`).
pub fn EntityWorld::restore_pending_loot(
  self : EntityWorld,
  drop : @survival.ItemDrop,
) -> Unit {
  split_drop_into_stacks(drop, self.pending_loot)
}

///|
/// Returns total pending item count across `self.pending_loot` for a specific `ItemId`.
pub fn EntityWorld::pending_item_count(
  self : EntityWorld,
  item : @survival.ItemId,
) -> Int32 {
  let mut total = 0
  for d in self.pending_loot {
    if d.item == item {
      total = total + d.count
    }
  }
  total
}

///|
pub fn EntityWorld::spawn_drops(
  self : EntityWorld,
  drops : Array[@survival.ItemDrop],
) -> Unit {
  let _ = self.spawn_drops_or_queue(drops)
}

///|
/// Restores a falling block directly from a save payload with preserved tick accumulator (`P0-2`).
pub fn EntityWorld::restore_falling_block(
  self : EntityWorld,
  block_id : Int32,
  meta : Int32,
  x : Int32,
  y : Int32,
  z : Int32,
  tick_acc_ms : Int32,
) -> Bool {
  if self.falling_count >= MAX_FALLING_BLOCKS {
    return false
  }
  for i in 0..<MAX_FALLING_BLOCKS {
    if self.falling[i] is None {
      self.falling[i] = Some({ block_id, meta, x, y, z, tick_acc_ms, })
      self.falling_count = self.falling_count + 1
      return true
    }
  }
  false
}

///|
/// Spawns a falling gravity block (`BLOCK_SAND` / `BLOCK_STARLIGHT_SAND`) into the 64-slot pool (`SC2-011`).
/// Returns `false` if the pool is full so the caller defers the update back to the world queue.
pub fn EntityWorld::spawn_falling_block(
  self : EntityWorld,
  ev : @world.FallingBlockSpawn,
) -> Bool {
  if self.falling_count >= MAX_FALLING_BLOCKS {
    return false
  }
  for i in 0..<MAX_FALLING_BLOCKS {
    if self.falling[i] is None {
      self.falling[i] = Some({
        block_id: ev.block_id,
        meta: ev.meta,
        x: ev.x,
        y: ev.y,
        z: ev.z,
        tick_acc_ms: 0,
      })
      self.falling_count = self.falling_count + 1
      return true
    }
  }
  false
}

///|
/// Total count of item `item` currently lying in the world as item entities.
pub fn EntityWorld::world_item_count(
  self : EntityWorld,
  item : @survival.ItemId,
) -> Int32 {
  let mut total = 0
  for i in 0..<MAX_ITEMS {
    match self.items[i] {
      Some(ent) if ent.item == item => total = total + ent.count
      _ => ()
    }
  }
  total
}

///|
/// Checks whether a passive mob can spawn on top of surface voxel `(x, y, z)` (`SC2-012`):
/// lit grass (`light >= 8`) with 2 blocks of air above.
pub fn can_spawn_passive_at(
  world : @world.World,
  x : Int32,
  y : Int32,
  z : Int32,
) -> Bool {
  if x < 2 || x >= @world.WORLD_W - 2 || z < 2 || z >= @world.WORLD_D - 2 {
    return false
  }
  if y < 1 || y + 2 >= @world.WORLD_H {
    return false
  }
  world.get_block(x, y, z) == @world.BLOCK_GRASS &&
  world.get_block(x, y + 1, z) == @world.BLOCK_AIR &&
  world.get_block(x, y + 2, z) == @world.BLOCK_AIR &&
  world.get_max_light(x, y + 1, z) >= 8
}

///|
/// Checks whether a hostile mob can spawn on top of surface voxel `(x, y, z)` (`SC2-012`):
/// night (`is_night == true`), solid ground, 2 air blocks above, and block light strictly `< 8`.
pub fn can_spawn_hostile_at(
  world : @world.World,
  x : Int32,
  y : Int32,
  z : Int32,
  is_night : Bool,
) -> Bool {
  if !is_night {
    return false
  }
  if x < 2 || x >= @world.WORLD_W - 2 || z < 2 || z >= @world.WORLD_D - 2 {
    return false
  }
  if y < 1 || y + 2 >= @world.WORLD_H {
    return false
  }
  world.is_solid_at(x, y, z) &&
  world.get_block(x, y + 1, z) == @world.BLOCK_AIR &&
  world.get_block(x, y + 2, z) == @world.BLOCK_AIR &&
  world.get_block_light(x, y + 1, z) < 8
}

///|
/// Runs one deterministic seeded spawn pass (passive mobs on lit grass, hostile mobs at night in dark `< 8`).
/// Returns the number of mobs spawned.
pub fn EntityWorld::run_spawn_pass(
  self : EntityWorld,
  world : @world.World,
  player : @physics.Player,
  sky : @survival.SkyState,
) -> Int32 {
  if self.mob_count >= MAX_MOBS {
    return 0
  }
  let mut passive_now = 0
  let mut hostile_now = 0
  for i in 0..<MAX_MOBS {
    match self.mobs[i] {
      Some(m) =>
        if m.kind.is_hostile() {
          hostile_now = hostile_now + 1
        } else {
          passive_now = passive_now + 1
        }
      None => ()
    }
  }
  let mut spawned = 0
  let is_night = sky.is_night()
  let max_hostile = (16.0 * sky.spawn_mult()).to_int()
  let cap_hostile = if max_hostile < 6 {
    6
  } else if max_hostile > 36 {
    36
  } else {
    max_hostile
  }
  let cap_passive = 16

  for _attempt in 0..<8 {
    if self.mob_count >= MAX_MOBS {
      break
    }
    let rx = self.rng.next_int(48) - 24
    let rz = self.rng.next_int(48) - 24
    if rx * rx + rz * rz < 64 {
      continue // keep >= 8 blocks from player
    }
    let sx = @math.floor(player.x).to_int() + rx
    let sz = @math.floor(player.z).to_int() + rz
    if sx < 3 || sx >= @world.WORLD_W - 3 || sz < 3 || sz >= @world.WORLD_D - 3 {
      continue
    }
    let sy = world.spawn_height(sx, sz) - 1
    if is_night && hostile_now < cap_hostile {
      // Keep hostile spawns >= 14 blocks from player AND outside the 18-block Moonstone Shrine sanctuary (`P0-5`)
      if rx * rx + rz * rz < 196 ||
        is_in_shrine_sanctuary(sx.to_double() + 0.5, sz.to_double() + 0.5) {
        continue
      }
      if can_spawn_hostile_at(world, sx, sy, sz, true) {
        let kind = if self.rng.next_int(2) == 0 {
          UmbraSlime
        } else {
          ShadowStalker
        }
        if self.spawn_mob(
            kind,
            sx.to_double() + 0.5,
            (sy + 1).to_double(),
            sz.to_double() + 0.5,
          ) >=
          0 {
          hostile_now = hostile_now + 1
          spawned = spawned + 1
        }
      }
    } else if !is_night && passive_now < cap_passive {
      if can_spawn_passive_at(world, sx, sy, sz) {
        let kind = if self.rng.next_int(2) == 0 { MoonWisp } else { GlowSheep }
        let y_off = if kind == MoonWisp { 1.6 } else { 0.0 }
        if self.spawn_mob(
            kind,
            sx.to_double() + 0.5,
            (sy + 1).to_double() + y_off,
            sz.to_double() + 0.5,
          ) >=
          0 {
          passive_now = passive_now + 1
          spawned = spawned + 1
        }
      }
    }
  }
  spawned
}

///|
/// Returns true if any hostile mob (`UmbraSlime` or `ShadowStalker`) is within `radius` blocks of `(px, py, pz)`.
/// Used directly by the MoonBit adaptive soundtrack director for Track 9 (Ripples at the Edge of Sleep).
pub fn EntityWorld::has_nearby_hostile(
  self : EntityWorld,
  px : Double,
  py : Double,
  pz : Double,
  radius : Double,
) -> Bool {
  let r2 = radius * radius
  for i in 0..<MAX_MOBS {
    match self.mobs[i] {
      Some(m) if m.kind.is_hostile() => {
        let dx = m.x - px
        let dy = m.y - py
        let dz = m.z - pz
        if dx * dx + dy * dy + dz * dz <= r2 {
          return true
        }
      }
      _ => ()
    }
  }
  false
}

///|
/// Banishes hostile mobs within `radius` blocks of `(cx, cz)` (used on Moonstone Shrine spawn & respawn).
pub fn EntityWorld::clear_hostiles_near(
  self : EntityWorld,
  cx : Double,
  cz : Double,
  radius : Double,
) -> Int32 {
  let r2 = radius * radius
  let mut removed = 0
  for i in 0..<MAX_MOBS {
    match self.mobs[i] {
      Some(m) if m.kind.is_hostile() => {
        let dx = m.x - cx
        let dz = m.z - cz
        if dx * dx + dz * dz <= r2 {
          self.mobs[i] = None
          self.mob_count = self.mob_count - 1
          removed = removed + 1
        }
      }
      _ => ()
    }
  }
  removed
}

///|
/// Computes defined loot drops when mob `m` is killed (`SC2-012`).
fn EntityWorld::mob_death_drops(
  self : EntityWorld,
  m : Mob,
) -> Array[@survival.ItemDrop] {
  let drops : Array[@survival.ItemDrop] = []
  match m.kind {
    MoonWisp =>
      drops.push({
        item: WispDust,
        count: 1,
        durability: 0,
        x: m.x,
        y: m.y + 0.4,
        z: m.z,
      })
    GlowSheep => {
      let mutton = 1 + self.rng.next_int(2)
      drops.push({
        item: RawGlowMutton,
        count: mutton,
        durability: 0,
        x: m.x,
        y: m.y + 0.4,
        z: m.z,
      })
      drops.push({
        item: GlowWool,
        count: 1,
        durability: 0,
        x: m.x,
        y: m.y + 0.4,
        z: m.z,
      })
    }
    UmbraSlime => {
      let gel = if m.is_small { 1 } else { 1 + self.rng.next_int(2) }
      drops.push({
        item: UmbraGel,
        count: gel,
        durability: 0,
        x: m.x,
        y: m.y + 0.4,
        z: m.z,
      })
    }
    ShadowStalker => {
      let bones = self.rng.next_int(3) // 0..2 Shade Bone
      if bones > 0 {
        drops.push({
          item: ShadeBone,
          count: bones,
          durability: 0,
          x: m.x,
          y: m.y + 0.4,
          z: m.z,
        })
      }
    }
  }
  drops
}

///|
/// Resolves a direct hit on mob at pool index `mob_idx` with `damage` and knockback away from `(src_x, src_z)`.
/// Enforces 500 ms invulnerability frames, knockback `(0.4 horiz, 0.36 vert)`, Umbra-Slime split-once
/// (respecting the 18-block Moonstone Shrine sanctuary when `enforce_shrine` is true, `P0-5`), and loot drops (`SC2-012`).
pub fn EntityWorld::hit_mob(
  self : EntityWorld,
  mob_idx : Int32,
  damage : Int32,
  src_x : Double,
  src_z : Double,
  enforce_shrine~ : Bool = false,
) -> Int32 {
  if mob_idx < 0 || mob_idx >= MAX_MOBS || damage <= 0 {
    return 0
  }
  match self.mobs[mob_idx] {
    None => 0
    Some(m) => {
      if m.invuln_ms > 0 {
        return 0
      }
      let max_hp = @kernel.clamp_vital(m.kind.max_health())
      let bounded_hp = if m.health > max_hp { max_hp } else { m.health }
      let cur_hp = @kernel.clamp_vital(bounded_hp)
      let safe_dmg = if damage < 0 { 0 } else { damage }
      m.health = @kernel.apply_damage(cur_hp, safe_dmg)
      m.invuln_ms = INVULN_DURATION_MS
      let dx = m.x - src_x
      let dz = m.z - src_z
      let dlen = (dx * dx + dz * dz).sqrt()
      let (nx, nz) = if dlen > 0.0001 {
        (dx / dlen, dz / dlen)
      } else {
        (1.0, 0.0)
      }
      // Immediate knockback impulse + velocity (0.4 horiz, 0.36 vert), never pushing hostiles into sanctuary (`P0-5`)
      let kb_x = m.x + nx * KNOCKBACK_HORIZ
      let kb_z = m.z + nz * KNOCKBACK_HORIZ
      if enforce_shrine &&
        m.kind.is_hostile() &&
        !is_in_shrine_sanctuary(m.x, m.z) &&
        is_in_shrine_sanctuary(kb_x, kb_z) {
        m.vx = 0.0
        m.vz = 0.0
      } else {
        m.x = kb_x
        m.z = kb_z
        m.vx = nx * 4.0
        m.vz = nz * 4.0
      }
      m.y = m.y + KNOCKBACK_VERT
      m.vy = 4.2
      if !m.kind.is_hostile() {
        m.ai = Flee
        m.state_timer_ms = 3000
      } else {
        m.ai = Chase
      }
      self.last_hit_mob_name = m.kind.display_name()
      self.last_hit_remaining_hp = m.health
      self.last_hit_killed = m.health <= 0
      if m.health <= 0 {
        let dead_mob = m
        self.mobs[mob_idx] = None
        self.mob_count = self.mob_count - 1
        // Loot drops (queued in pending_loot if item pool is full, `SCG-003`)
        let drops = self.mob_death_drops(dead_mob)
        let _ = self.spawn_drops_or_queue(drops)
        // Umbra-Slime splits once into 2 small slimes, respecting Moonstone Shrine sanctuary (`P0-5`)
        if dead_mob.kind == UmbraSlime && !dead_mob.is_small {
          let sx1 = dead_mob.x + 0.4
          let sx2 = dead_mob.x - 0.4
          if !enforce_shrine || !is_in_shrine_sanctuary(sx1, dead_mob.z) {
            let _ = self.spawn_mob(
              UmbraSlime,
              sx1,
              dead_mob.y + 0.2,
              dead_mob.z,
              health=4,
              is_small=true,
            )
          }
          if !enforce_shrine || !is_in_shrine_sanctuary(sx2, dead_mob.z) {
            let _ = self.spawn_mob(
              UmbraSlime,
              sx2,
              dead_mob.y + 0.2,
              dead_mob.z,
              health=4,
              is_small=true,
            )
          }
        }
      }
      damage
    }
  }
}

///|
/// Classified player melee attack (`SC2-012`, `SCG-012`): distinguishes hitting a target (`HitDealt`),
/// glancing off an invulnerable target in the attack arc (`GlancedInvuln` — keeps input in combat
/// rather than falling through to mining!), and swinging at empty air (`NoTarget`).
/// When `los_fn` is provided (e.g., live v3 chunk terrain LOS), it takes precedence over legacy
/// v2 `world` so v2 ghost terrain never blocks v3 melee hits.
pub fn EntityWorld::player_melee_attack_classified(
  self : EntityWorld,
  player : @physics.Player,
  held : @survival.Slot,
  world? : @world.World,
  los_fn? : (Double, Double, Double, Double, Double, Double) -> Bool,
) -> MeleeAttackOutcome {
  let dmg = match held {
    @survival.Stack(it, c, _) if c > 0 => it.melee_damage()
    _ => 1
  }
  let (lx, ly, lz) = @physics.look_direction(player.yaw, player.pitch)
  let eye_y = player.y + @physics.PLAYER_EYE_HEIGHT
  let mut best_idx = -1
  let mut best_dist = MELEE_RANGE + 0.001

  for i in 0..<MAX_MOBS {
    match self.mobs[i] {
      None => ()
      Some(m) => {
        let mh = m.kind.height(m.is_small)
        let cy = m.y + mh * 0.5
        let top_y = m.y + mh * 0.85
        let dx = m.x - player.x
        let dy = cy - eye_y
        let dz = m.z - player.z
        let dist = (dx * dx + dy * dy + dz * dz).sqrt()
        if dist <= MELEE_RANGE && dist < best_dist {
          let dot_center = if dist > 0.001 {
            (dx * lx + dy * ly + dz * lz) / dist
          } else {
            1.0
          }
          let dy_top = top_y - eye_y
          let dist_top = (dx * dx + dy_top * dy_top + dz * dz).sqrt()
          let dot_top = if dist_top > 0.001 {
            (dx * lx + dy_top * ly + dz * lz) / dist_top
          } else {
            1.0
          }
          let dot = if dot_top > dot_center { dot_top } else { dot_center }
          if dot >= 0.40 || dist <= 1.5 {
            let los_ok = match los_fn {
              Some(check_los) =>
                check_los(player.x, eye_y, player.z, m.x, cy, m.z) ||
                check_los(player.x, eye_y, player.z, m.x, top_y, m.z)
              None =>
                match world {
                  Some(w) =>
                    @physics.has_solid_line_of_sight(
                      w,
                      player.x,
                      eye_y,
                      player.z,
                      m.x,
                      cy,
                      m.z,
                    ) ||
                    @physics.has_solid_line_of_sight(
                      w,
                      player.x,
                      eye_y,
                      player.z,
                      m.x,
                      top_y,
                      m.z,
                    )
                  None => true
                }
            }
            if los_ok {
              best_dist = dist
              best_idx = i
            }
          }
        }
      }
    }
  }

  if best_idx < 0 {
    self.last_hit_killed = false
    let swing_hint : AudioHint = {
      cue: "combat_swing",
      x: player.x,
      y: eye_y,
      z: player.z,
      entity_id: 0,
    }
    self.last_combat_cue = "combat_swing"
    self.last_combat_hint = Some(swing_hint)
    return NoTarget
  }
  let (mx, my, mz, is_invuln) = match self.mobs[best_idx] {
    Some(m) => (m.x, m.y, m.z, m.invuln_ms > 0)
    None => {
      self.last_hit_killed = false
      let swing_hint : AudioHint = {
        cue: "combat_swing",
        x: player.x,
        y: eye_y,
        z: player.z,
        entity_id: 0,
      }
      self.last_combat_cue = "combat_swing"
      self.last_combat_hint = Some(swing_hint)
      return NoTarget
    }
  }
  let target_entity_id = best_idx + 1
  if is_invuln {
    self.last_hit_killed = false
    let glance_hint : AudioHint = {
      cue: "combat_glance",
      x: mx,
      y: my,
      z: mz,
      entity_id: target_entity_id,
    }
    self.last_combat_cue = "combat_glance"
    self.last_combat_hint = Some(glance_hint)
    return GlancedInvuln(glance_hint)
  }
  let dealt = self.hit_mob(
    best_idx,
    dmg,
    player.x,
    player.z,
    enforce_shrine=true,
  )
  if dealt > 0 {
    let hit_hint : AudioHint = {
      cue: "hurt_impact",
      x: mx,
      y: my,
      z: mz,
      entity_id: target_entity_id,
    }
    self.last_combat_cue = "hurt_impact"
    self.last_combat_hint = Some(hit_hint)
    HitDealt(dealt, hit_hint)
  } else {
    self.last_hit_killed = false
    let glance_hint : AudioHint = {
      cue: "combat_glance",
      x: mx,
      y: my,
      z: mz,
      entity_id: target_entity_id,
    }
    self.last_combat_cue = "combat_glance"
    self.last_combat_hint = Some(glance_hint)
    GlancedInvuln(glance_hint)
  }
}

///|
/// Classified player melee attack returning BOTH the `MeleeAttackOutcome` and the
/// exact registered `AudioHint` (`hurt_impact`, `combat_glance`, or `combat_swing`)
/// so `bridge.mbt` emits every combat cue cleanly (`SC2-SFX-002`).
pub fn EntityWorld::player_melee_attack_cue(
  self : EntityWorld,
  player : @physics.Player,
  held : @survival.Slot,
  world? : @world.World,
  los_fn? : (Double, Double, Double, Double, Double, Double) -> Bool,
) -> (MeleeAttackOutcome, AudioHint) {
  let outcome = self.player_melee_attack_classified(
    player,
    held,
    world?,
    los_fn?,
  )
  (outcome, outcome.audio_hint(player))
}

///|
/// Player melee attack (`SC2-012`, `SC2-SFX-002`): backwards-compatible wrapper
/// returning `(damage_dealt, audio_hint?)` with exact cue IDs for hit (`hurt_impact`),
/// invulnerability glance (`combat_glance`), and air miss (`combat_swing`).
pub fn EntityWorld::player_melee_attack(
  self : EntityWorld,
  player : @physics.Player,
  held : @survival.Slot,
  world? : @world.World,
  los_fn? : (Double, Double, Double, Double, Double, Double) -> Bool,
) -> (Int32, AudioHint?) {
  let (outcome, hint) = self.player_melee_attack_cue(
    player,
    held,
    world?,
    los_fn?,
  )
  match outcome {
    HitDealt(dmg, _) => (dmg, Some(hint))
    GlancedInvuln(_) | NoTarget => (0, Some(hint))
  }
}

///|
/// Returns the first active Shadow-Stalker strike telegraph `(active, ox, oz, dir_x, dir_z, remaining_ms)` (`SCG-020`).
pub fn EntityWorld::active_stalker_telegraph(
  self : EntityWorld,
) -> (Bool, Double, Double, Double, Double, Int32) {
  for i in 0..<MAX_MOBS {
    match self.mobs[i] {
      Some(m) if m.kind == ShadowStalker && m.strike_telegraphed && m.telegraph_ms > 0 =>
        return (
          true,
          m.strike_origin_x,
          m.strike_origin_z,
          m.strike_dir_x,
          m.strike_dir_z,
          m.telegraph_ms,
        )
      _ => ()
    }
  }
  (false, 0.0, 0.0, 0.0, 0.0, 0)
}

///|
/// Advances all mobs (AI, A*, movement, sunrise burn, melee attacks on player),
/// item entities (gravity, pickup within 1.5 blocks, 5-min despawn),
/// falling blocks (1 voxel per 50 ms tick -> lands as block), and seeded mob spawning.
/// Returns `(player_damaged_by_mob, audio_hints)`.
pub fn EntityWorld::step(
  self : EntityWorld,
  world : @world.World,
  player : @physics.Player,
  vitals : @survival.Vitals,
  inv : @survival.Inventory,
  mode : @survival.GameMode,
  sky : @survival.SkyState,
  dt_ms : Int32,
  skip_items? : Bool = false,
) -> (Bool, Array[AudioHint]) {
  let hints : Array[AudioHint] = []
  let mut player_hurt = false
  if dt_ms <= 0 {
    return (false, hints)
  }
  let dt = dt_ms.to_double() / 1000.0
  let is_night = sky.is_night()

  // 1. Periodic deterministic mob spawn pass (every 4000 ms)
  self.spawn_timer_ms = self.spawn_timer_ms + dt_ms
  if self.spawn_timer_ms >= 4000 {
    self.spawn_timer_ms = self.spawn_timer_ms - 4000
    let _ = self.run_spawn_pass(world, player, sky)
  }

  // 2. Step all active mobs
  let px_i = @math.floor(player.x).to_int()
  let py_i = @math.floor(player.y).to_int()
  let pz_i = @math.floor(player.z).to_int()
  for i in 0..<MAX_MOBS {
    match self.mobs[i] {
      None => ()
      Some(m) => {
        m.anim = m.anim + dt
        if m.invuln_ms > 0 {
          m.invuln_ms = if m.invuln_ms > dt_ms {
            m.invuln_ms - dt_ms
          } else {
            0
          }
        }
        if m.attack_cd_ms > 0 {
          m.attack_cd_ms = if m.attack_cd_ms > dt_ms {
            m.attack_cd_ms - dt_ms
          } else {
            0
          }
        }
        let mx_i = @math.floor(m.x).to_int()
        let my_i = @math.floor(m.y).to_int()
        let mz_i = @math.floor(m.z).to_int()

        // Hostile sunrise burn unless shaded (`SC2-012`)
        if m.kind.is_hostile() && !is_night {
          let sl = world.get_sky_light(mx_i, my_i + 1, mz_i)
          if sl >= 12 {
            m.burning = true
            m.burn_timer_ms = m.burn_timer_ms + dt_ms
            if m.burn_timer_ms >= 1000 {
              m.burn_timer_ms = m.burn_timer_ms - 1000
              let max_hp = @kernel.clamp_vital(m.kind.max_health())
              let bounded_hp = if m.health > max_hp { max_hp } else { m.health }
              let cur_hp = @kernel.clamp_vital(bounded_hp)
              m.health = @kernel.apply_damage(cur_hp, 2)
              self.last_hit_mob_name = m.kind.display_name()
      self.last_hit_remaining_hp = m.health
      self.last_hit_killed = m.health <= 0
      if m.health <= 0 {
                self.mobs[i] = None
                self.mob_count = self.mob_count - 1
                continue
              }
            }
          } else {
            m.burning = false
          }
        } else {
          m.burning = false
        }

        // AI state selection & movement
        let dx_p = player.x - m.x
        let dy_p = player.y - m.y
        let dz_p = player.z - m.z
        let dist_p = (dx_p * dx_p + dy_p * dy_p + dz_p * dz_p).sqrt()
        let player_in_sanctuary = is_in_shrine_sanctuary(player.x, player.z)
        let can_target_player = !vitals.dead &&
          @survival.mode_takes_damage(mode) &&
          !player_in_sanctuary

        if m.kind.is_hostile() && can_target_player && dist_p <= 16.0 {
          let mob_eye_y = m.y + m.kind.height(m.is_small) * 0.75
          let strike_range = if m.kind == ShadowStalker { 2.4 } else { 1.8 }
          let attack_los = dist_p <= strike_range &&
            (
              @physics.has_solid_line_of_sight(
                world,
                m.x,
                mob_eye_y,
                m.z,
                player.x,
                player.y + 0.9,
                player.z,
              ) ||
              @physics.has_solid_line_of_sight(
                world,
                m.x,
                mob_eye_y,
                m.z,
                player.x,
                player.y + @physics.PLAYER_EYE_HEIGHT,
                player.z,
              )
            )
          if m.kind == ShadowStalker && m.strike_telegraphed {
            // Committed Stalker strike windup: hold direction without re-tracking player (`SCG-020`)
            m.ai = Attack
            m.vx = 0.0
            m.vz = 0.0
            m.telegraph_ms = m.telegraph_ms - dt_ms
            if m.telegraph_ms <= 0 {
              m.telegraph_ms = 0
              m.strike_telegraphed = false
              m.attack_cd_ms = 1000
              // Resolve impact strictly against the committed attack lane so sidestepping evades cleanly!
              let rx = player.x - m.strike_origin_x
              let rz = player.z - m.strike_origin_z
              let along = rx * m.strike_dir_x + rz * m.strike_dir_z
              let lateral = (rx * m.strike_dir_z - rz * m.strike_dir_x).abs()
              let dy_abs = (player.y - m.y).abs()
              let in_strike_lane = along >= -0.3 &&
                along <= 2.3 &&
                lateral <= 0.75 &&
                dy_abs <= 1.6 &&
                !player_in_sanctuary &&
                @physics.has_solid_line_of_sight(
                  world,
                  m.x,
                  mob_eye_y,
                  m.z,
                  player.x,
                  player.y + 0.9,
                  player.z,
                )
              if in_strike_lane {
                let atk = m.kind.attack_damage(m.is_small)
                if vitals.damage(atk, "Slain by a Shadow-Stalker", mode) {
                  player_hurt = true
                  hints.push({
                    cue: "mob_stalker",
                    x: m.x,
                    y: m.y,
                    z: m.z,
                    entity_id: i + 1,
                  })
                  hints.push({
                    cue: "hurt_impact",
                    x: player.x,
                    y: player.y,
                    z: player.z,
                    entity_id: 0,
                  })
                }
              }
            }
          } else if m.kind == ShadowStalker &&
            dist_p <= strike_range &&
            attack_los &&
            !player_in_sanctuary &&
            m.attack_cd_ms == 0 {
            // Begin readable pre-impact strike telegraph (`SCG-020`)
            let hlen = (dx_p * dx_p + dz_p * dz_p).sqrt()
            let (sdx, sdz) = if hlen > 0.001 {
              (dx_p / hlen, dz_p / hlen)
            } else {
              (0.0, 1.0)
            }
            m.ai = Attack
            m.vx = 0.0
            m.vz = 0.0
            m.yaw = @math.atan2(sdx, sdz)
            m.strike_origin_x = m.x
            m.strike_origin_z = m.z
            m.strike_dir_x = sdx
            m.strike_dir_z = sdz
            m.telegraph_ms = STALKER_TELEGRAPH_MS
            m.strike_telegraphed = true
            let telegraph_hint : AudioHint = {
              cue: "stalker_telegraph",
              x: m.x,
              y: m.y,
              z: m.z,
              entity_id: i + 1,
            }
            self.last_combat_cue = "stalker_telegraph"
            self.last_combat_hint = Some(telegraph_hint)
            hints.push(telegraph_hint)
          } else if m.kind != ShadowStalker &&
            dist_p <= 1.8 &&
            attack_los &&
            !player_in_sanctuary {
            m.ai = Attack
            if m.attack_cd_ms == 0 {
              let atk = m.kind.attack_damage(m.is_small)
              if vitals.damage(atk, "Slain by an Umbra-Slime", mode) {
                player_hurt = true
                hints.push({
                  cue: "mob_slime",
                  x: m.x,
                  y: m.y,
                  z: m.z,
                  entity_id: i + 1,
                })
                hints.push({
                  cue: "hurt_impact",
                  x: player.x,
                  y: player.y,
                  z: player.z,
                  entity_id: 0,
                })
              }
              m.attack_cd_ms = 1000
            }
          } else {
            m.ai = Chase
            // Advance Umbra-Slime hop cooldown during chase (`P1-8`)
            if m.kind == UmbraSlime && m.state_timer_ms > 0 {
              m.state_timer_ms = m.state_timer_ms - dt_ms
            }
            let mut tx = player.x
            let mut tz = player.z
            if m.kind == ShadowStalker {
              let ps = find_next_step(world, mx_i, my_i, mz_i, px_i, py_i, pz_i)
              m.last_astar_nodes = ps.nodes_expanded
              if ps.found {
                tx = ps.next_x.to_double() + 0.5
                tz = ps.next_z.to_double() + 0.5
              }
            }
            let dtx = tx - m.x
            let dtz = tz - m.z
            let dlen = (dtx * dtx + dtz * dtz).sqrt()
            if dlen > 0.05 {
              let speed = if m.kind == ShadowStalker { 3.1 } else { 2.2 }
              m.vx = dtx / dlen * speed
              m.vz = dtz / dlen * speed
              m.yaw = @math.atan2(m.vx, m.vz)
              // Umbra-Slime hops periodically
              if m.kind == UmbraSlime && m.state_timer_ms <= 0 {
                m.vy = 5.4
                m.state_timer_ms = 900
                hints.push({
                  cue: "mob_slime",
                  x: m.x,
                  y: m.y,
                  z: m.z,
                  entity_id: i + 1,
                })
              }
            }
          }
        } else if m.ai == Flee {
          m.strike_telegraphed = false
          m.telegraph_ms = 0
          m.state_timer_ms = m.state_timer_ms - dt_ms
          if m.state_timer_ms <= 0 {
            m.ai = Idle
            m.state_timer_ms = 1500
          } else if dist_p > 0.05 {
            m.vx = -dx_p / dist_p * 3.6
            m.vz = -dz_p / dist_p * 3.6
            m.yaw = @math.atan2(m.vx, m.vz)
          }
        } else {
          m.strike_telegraphed = false
          m.telegraph_ms = 0
          m.state_timer_ms = m.state_timer_ms - dt_ms
          if m.state_timer_ms <= 0 {
            if m.ai == Idle {
              m.ai = Wander
              m.yaw = self.rng.next_double() * 6.2831853
              m.state_timer_ms = 1500 + self.rng.next_int(2500)
            } else {
              m.ai = Idle
              m.vx = 0.0
              m.vz = 0.0
              m.state_timer_ms = 1200 + self.rng.next_int(2000)
            }
          }
          if m.ai == Wander {
            let speed = if m.kind == MoonWisp { 1.6 } else { 1.4 }
            m.vx = @math.sin(m.yaw) * speed
            m.vz = @math.cos(m.yaw) * speed
          }
        }

        // Integrate mob physics with world collision
        let hw = m.kind.half_width(m.is_small)
        let mh = m.kind.height(m.is_small)
        if m.kind == MoonWisp {
          // Floating passive wisp hovers gently 1.5 blocks above terrain
          let gnd = world.spawn_height(mx_i, mz_i).to_double()
          let target_y = gnd + 1.4 + @math.sin(m.anim * 2.5) * 0.35
          m.vy = (target_y - m.y) * 2.0
        } else {
          m.vy = m.vy + @physics.GRAVITY * dt
          if m.vy < -25.0 {
            m.vy = -25.0
          }
        }
        // Enforce 18-block Moonstone Shrine sanctuary boundary on hostile movement (`P0-5`):
        // steer away if approaching perimeter, block crossing inward, and repel if inside.
        let hostile_started_in_shrine = m.kind.is_hostile() &&
          is_in_shrine_sanctuary(m.x, m.z)
        if m.kind.is_hostile() {
          let look_x = m.x + m.vx * dt
          let look_z = m.z + m.vz * dt
          if hostile_started_in_shrine || is_in_shrine_sanctuary(look_x, look_z) {
            let sdx = m.x - SHRINE_CENTER_X
            let sdz = m.z - SHRINE_CENTER_Z
            let sdist = (sdx * sdx + sdz * sdz).sqrt()
            let (out_x, out_z) = if sdist > 0.001 {
              (sdx / sdist, sdz / sdist)
            } else {
              (1.0, 0.0)
            }
            let repel_speed = if m.kind == ShadowStalker { 3.1 } else { 2.2 }
            m.vx = out_x * repel_speed
            m.vz = out_z * repel_speed
            m.yaw = @math.atan2(m.vx, m.vz)
          }
        }

        let nx = m.x + m.vx * dt
        let nx_blocked_by_shrine = m.kind.is_hostile() &&
          !hostile_started_in_shrine &&
          is_in_shrine_sanctuary(nx, m.z)
        if !nx_blocked_by_shrine &&
          nx > 1.0 &&
          nx < @world.WORLD_W.to_double() - 1.0 &&
          !@physics.aabb_collides_world(world, nx, m.y, m.z, hw, mh) {
          m.x = nx
        } else if !nx_blocked_by_shrine &&
          m.kind != MoonWisp &&
          nx > 1.0 &&
          nx < @world.WORLD_W.to_double() - 1.0 &&
          !@physics.aabb_collides_world(world, nx, m.y + 1.05, m.z, hw, mh) {
          // 1-block mob step-up
          m.x = nx
          m.y = m.y + 1.02
        } else {
          m.vx = 0.0
        }
        let nz = m.z + m.vz * dt
        let nz_blocked_by_shrine = m.kind.is_hostile() &&
          !hostile_started_in_shrine &&
          is_in_shrine_sanctuary(m.x, nz)
        if !nz_blocked_by_shrine &&
          nz > 1.0 &&
          nz < @world.WORLD_D.to_double() - 1.0 &&
          !@physics.aabb_collides_world(world, m.x, m.y, nz, hw, mh) {
          m.z = nz
        } else if !nz_blocked_by_shrine &&
          m.kind != MoonWisp &&
          nz > 1.0 &&
          nz < @world.WORLD_D.to_double() - 1.0 &&
          !@physics.aabb_collides_world(world, m.x, m.y + 1.05, nz, hw, mh) {
          m.z = nz
          m.y = m.y + 1.02
        } else {
          m.vz = 0.0
        }
        // Final sanctuary clamp for any hostile that started inside the shrine perimeter (`P0-5`)
        if m.kind.is_hostile() && is_in_shrine_sanctuary(m.x, m.z) {
          let sdx = m.x - SHRINE_CENTER_X
          let sdz = m.z - SHRINE_CENTER_Z
          let sdist = (sdx * sdx + sdz * sdz).sqrt()
          let (out_x, out_z) = if sdist > 0.001 {
            (sdx / sdist, sdz / sdist)
          } else {
            (1.0, 0.0)
          }
          let safe_r = SHRINE_SANCTUARY_RADIUS + 1.5
          let mut clamp_x = SHRINE_CENTER_X + out_x * safe_r
          let mut clamp_z = SHRINE_CENTER_Z + out_z * safe_r
          if clamp_x < 2.0 {
            clamp_x = 2.0
          }
          if clamp_x > @world.WORLD_W.to_double() - 2.0 {
            clamp_x = @world.WORLD_W.to_double() - 2.0
          }
          if clamp_z < 2.0 {
            clamp_z = 2.0
          }
          if clamp_z > @world.WORLD_D.to_double() - 2.0 {
            clamp_z = @world.WORLD_D.to_double() - 2.0
          }
          m.x = clamp_x
          m.z = clamp_z
          let cx_i = @math.floor(clamp_x).to_int()
          let cz_i = @math.floor(clamp_z).to_int()
          if @physics.aabb_collides_world(world, m.x, m.y, m.z, hw, mh) {
            m.y = world.spawn_height(cx_i, cz_i).to_double()
          }
        }
        let ny = m.y + m.vy * dt
        if !@physics.aabb_collides_world(world, m.x, ny, m.z, hw, mh) {
          m.y = ny
        } else {
          if m.vy < 0.0 {
            let by = @math.floor(ny + 0.0001).to_int()
            m.y = (by + 1).to_double()
          }
          m.vy = 0.0
        }
        // Remove mob if it falls into the void
        if m.y < -16.0 {
          self.mobs[i] = None
          self.mob_count = self.mob_count - 1
        }
      }
    }
  }

  // 3. Step item entities: age/despawn (5 min), gravity, and player pickup within 1.5 blocks (`SC2-004`, `SC2-005`)
  for i in 0..<MAX_ITEMS {
    match self.items[i] {
      None => ()
      Some(ent) => {
        ent.age_ms = ent.age_ms + dt_ms
        if ent.pickup_delay_ms > 0 {
          ent.pickup_delay_ms = (ent.pickup_delay_ms - dt_ms).clamp(
            min=0,
            max=MANUAL_DROP_PICKUP_DELAY_MS,
          )
        }
        if ent.age_ms >= ITEM_DESPAWN_MS {
          self.items[i] = None
          self.item_count = self.item_count - 1
          continue
        }
        if !skip_items {
          // Simple settling gravity
          ent.vy = ent.vy + @physics.GRAVITY * dt
          if ent.vy < -20.0 {
            ent.vy = -20.0
          }
          let nx = ent.x + ent.vx * dt
          let nz = ent.z + ent.vz * dt
          let ny = ent.y + ent.vy * dt
          let bx = @math.floor(ent.x).to_int()
          let bz = @math.floor(ent.z).to_int()
          let by = @math.floor(ny).to_int()
          if by >= 0 && world.is_solid_at(bx, by, bz) {
            ent.y = (by + 1).to_double() + 0.05
            ent.vy = 0.0
            ent.vx = ent.vx * 0.7
            ent.vz = ent.vz * 0.7
          } else {
            ent.y = ny
            ent.x = nx
            ent.z = nz
          }
          // Manual drops get enough time to settle before pickup.
          if !vitals.dead && ent.pickup_delay_ms == 0 {
            let dx = ent.x - player.x
            let dy = ent.y - (player.y + 0.7)
            let dz = ent.z - player.z
            if dx * dx + dy * dy + dz * dz <=
              ITEM_PICKUP_RADIUS * ITEM_PICKUP_RADIUS {
              let left = inv.add_item(
                ent.item,
                ent.count,
                durability=ent.durability,
              )
              if left == 0 {
                self.items[i] = None
                self.item_count = self.item_count - 1
              } else if left < ent.count {
                ent.count = left
              }
            }
          }
        }
      }
    }
  }

  // 4. Step falling blocks: drop 1 voxel per 50 ms tick and land as a solid block (`SC2-011`, `P0-4`)
  for i in 0..<MAX_FALLING_BLOCKS {
    match self.falling[i] {
      None => ()
      Some(fb) => {
        fb.tick_acc_ms = fb.tick_acc_ms + dt_ms
        while fb.tick_acc_ms >= 50 {
          fb.tick_acc_ms = fb.tick_acc_ms - 50
          let cur_blk = world.get_block(fb.x, fb.y, fb.z)
          if cur_blk != @world.BLOCK_AIR && cur_blk != @world.BLOCK_WATER {
            // Destination voxel was occupied mid-fall (e.g. chest, furnace, stone):
            // preserve the existing block and drop the falling block as an item entity (`P0-4`).
            // If the 256-slot item pool is full and cannot merge, keep the falling block pending
            // so it retries next tick rather than deleting the block (`P0-3`/`P0-4`).
            let drop_item = match @survival.item_from_block(fb.block_id) {
              Some(it) => it
              None => @survival.Sand
            }
            let accepted = self.spawn_item_or_merge({
              item: drop_item,
              count: 1,
              durability: 0,
              x: fb.x.to_double() + 0.5,
              y: fb.y.to_double() + 0.5,
              z: fb.z.to_double() + 0.5,
            })
            if accepted > 0 {
              self.falling[i] = None
              self.falling_count = self.falling_count - 1
            } else {
              fb.tick_acc_ms = 0
            }
            break
          }
          let below_y = fb.y - 1
          if below_y <= 0 || world.is_solid_at(fb.x, below_y, fb.z) {
            let _ = world.set_block_with_meta(
              fb.x,
              fb.y,
              fb.z,
              fb.block_id,
              fb.meta,
            )
            self.falling[i] = None
            self.falling_count = self.falling_count - 1
            break
          } else {
            let below_blk = world.get_block(fb.x, below_y, fb.z)
            if below_blk != @world.BLOCK_AIR && below_blk != @world.BLOCK_WATER {
              // Non-solid occupied block below (e.g. torch or open door): preserve it and drop sand (`P0-4`).
              // If the 256-slot item pool is full and cannot merge, keep pending to retry next tick.
              let drop_item = match @survival.item_from_block(fb.block_id) {
                Some(it) => it
                None => @survival.Sand
              }
              let accepted = self.spawn_item_or_merge({
                item: drop_item,
                count: 1,
                durability: 0,
                x: fb.x.to_double() + 0.5,
                y: fb.y.to_double() + 0.5,
                z: fb.z.to_double() + 0.5,
              })
              if accepted > 0 {
                self.falling[i] = None
                self.falling_count = self.falling_count - 1
              } else {
                fb.tick_acc_ms = 0
              }
              break
            }
            fb.y = below_y
          }
        }
      }
    }
  }

  // 5. Drain any pending mob loot as item pool slots become available (`SCG-003`)
  let _ = self.drain_pending_loot()

  (player_hurt, hints)
}

///|
/// Packs all active mobs, item entities, and falling blocks into a flat stride-8 float array:
/// `[kind, x, y, z, yaw, anim, health, flags]` (`design.md` §3).
/// - `kind`: `0=MoonWisp, 1=GlowSheep, 2=UmbraSlime, 3=ShadowStalker, 4=ItemDrop, 5=FallingBlock`
/// - Mob `flags`: bit 0 (`1`) = `invuln_ms > 0`, bit 1 (`2`) = `burning`, bit 2 (`4`) = `is_small`, bit 3 (`8`) = `Attack`.
pub fn EntityWorld::pack_instances(self : EntityWorld) -> FixedArray[Float] {
  let total = self.mob_count + self.item_count + self.falling_count
  let out = FixedArray::make(total * ENTITY_INSTANCE_FLOATS, 0.0F)
  let mut k = 0
  for i in 0..<MAX_MOBS {
    match self.mobs[i] {
      None => ()
      Some(m) => {
        let mut flags = 0
        if m.invuln_ms > 0 {
          flags = flags | 1
        }
        if m.burning {
          flags = flags | 2
        }
        if m.is_small {
          flags = flags | 4
        }
        if m.ai == Attack {
          flags = flags | 8
        }
        if m.strike_telegraphed {
          flags = flags | 16
        }
        out[k] = Float::from_int(m.kind.to_int())
        out[k + 1] = Float::from_double(m.x)
        out[k + 2] = Float::from_double(m.y)
        out[k + 3] = Float::from_double(m.z)
        out[k + 4] = Float::from_double(m.yaw)
        out[k + 5] = Float::from_double(m.anim)
        out[k + 6] = Float::from_int(m.health)
        out[k + 7] = Float::from_int(flags)
        k = k + ENTITY_INSTANCE_FLOATS
      }
    }
  }
  for i in 0..<MAX_ITEMS {
    match self.items[i] {
      None => ()
      Some(ent) => {
        out[k] = 4.0F
        out[k + 1] = Float::from_double(ent.x)
        out[k + 2] = Float::from_double(ent.y)
        out[k + 3] = Float::from_double(ent.z)
        out[k + 4] = Float::from_double(ent.age_ms.to_double() * 0.002)
        out[k + 5] = Float::from_double(ent.age_ms.to_double() * 0.001)
        out[k + 6] = Float::from_int(ent.count)
        out[k + 7] = Float::from_int(ent.item.tile_id())
        k = k + ENTITY_INSTANCE_FLOATS
      }
    }
  }
  for i in 0..<MAX_FALLING_BLOCKS {
    match self.falling[i] {
      None => ()
      Some(fb) => {
        let tile = if fb.block_id == @world.BLOCK_STARLIGHT_SAND {
          38
        } else {
          4
        }
        out[k] = 5.0F
        out[k + 1] = Float::from_double(fb.x.to_double() + 0.5)
        out[k + 2] = Float::from_double(fb.y.to_double())
        out[k + 3] = Float::from_double(fb.z.to_double() + 0.5)
        out[k + 4] = 0.0F
        out[k + 5] = 0.0F
        out[k + 6] = Float::from_int(fb.block_id)
        out[k + 7] = Float::from_int(tile)
        k = k + ENTITY_INSTANCE_FLOATS
      }
    }
  }
  out
}
