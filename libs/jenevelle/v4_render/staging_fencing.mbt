///|
/// Staged slice bounds & alignment (`SWB4-022`) and arena lease ownership fencing
/// with mandatory view invalidation on `memory.grow` / generation change (`SWB4-038`).
/// Reuses frozen v3 `@proofs.v3_upload_fits` and `@arena.StagingArena`.

///|
/// Exported pure predicate (for N04 formal alignment, `SWB4-022`):
/// Overflow-safe subtraction-from-capacity slice bounds and alignment validation.
/// Reuses frozen `@proofs.v3_upload_fits` AND dual-prelude proved `@v4_proofs.v4_slice_fits`,
/// never computing `offset + byte_len`.
pub fn check_slice_bounds_aligned(
  capacity : Int,
  offset : Int,
  byte_len : Int,
  align : Int,
) -> Bool {
  if capacity < 0 || offset < 0 || byte_len < 0 {
    return false
  }
  if align < 1 || align > 65536 {
    return false
  }
  @proofs.v3_upload_fits(capacity, offset, byte_len) &&
  @v4_proofs.v4_slice_fits(capacity, offset, byte_len, align)
}

///|
/// Exported pure predicate (Phase 0 `N04_formal_chain` slab invariant):
/// Checks `base_off + rel_off + byte_len <= memory_bytes` and alignment on both
/// `base_off` and `rel_off` using subtraction via proved `@v4_proofs.v4_slab_subslice_fits`
/// and `@proofs.v3_upload_fits`.
pub fn check_slab_slice_fits(
  memory_bytes : Int,
  base_off : Int,
  rel_off : Int,
  byte_len : Int,
  align : Int,
) -> Bool {
  if memory_bytes < 0 || base_off < 0 || rel_off < 0 || byte_len < 0 {
    return false
  }
  if align < 1 || align > 65536 || base_off > memory_bytes {
    return false
  }
  @proofs.v3_upload_fits(memory_bytes - base_off, rel_off, byte_len) &&
  @v4_proofs.v4_slab_subslice_fits(
    memory_bytes,
    base_off,
    rel_off,
    byte_len,
    align,
  )
}

///|
/// Negative-control mutant (`SWB4-022`): naive wrapping `offset + byte_len <= capacity`
/// check that erroneously admits 32-bit signed-wrapping pairs (e.g. `2147483640 + 16`).
pub fn naive_wrapping_slice_check_mutant(
  capacity : Int,
  offset : Int,
  byte_len : Int,
  align : Int,
) -> Bool {
  if capacity < 0 || offset < 0 || byte_len < 0 || align < 1 {
    return false
  }
  let wrapped_end = offset + byte_len
  wrapped_end <= capacity && offset % align == 0
}

///|
/// Exported pure lease transition predicate (for N04 formal alignment, `SWB4-038`).
/// Delegates directly to dual-prelude proved `@v4_proofs.v4_lease_transition_ok`.
/// `state`: `0 = Free`, `1 = ProducerWriting`, `2 = PublishedToConsumer`.
/// `action_kind`: `0 = BeginWrite`, `1 = Publish`, `2 = ProducerWrite`, `3 = ConsumerRetire`.
pub fn check_lease_transition(
  state : Int,
  arena_gen : Int,
  lease_gen : Int,
  action_kind : Int,
) -> (Bool, Int) {
  if state < 0 ||
    state > 2 ||
    arena_gen < 0 ||
    arena_gen > 1000000 ||
    lease_gen < -1 ||
    lease_gen > 1000000 ||
    action_kind < 0 ||
    action_kind > 3 {
    return (false, state)
  }
  @v4_proofs.v4_lease_transition_ok(state, arena_gen, lease_gen, action_kind)
}

///|
#derive(Eq, Debug)
pub(all) enum LeaseState {
  Free
  ProducerWriting
  PublishedToConsumer
}

///|
pub fn LeaseState::code(self : LeaseState) -> Int {
  match self {
    Free => 0
    ProducerWriting => 1
    PublishedToConsumer => 2
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ArenaLease {
  lease_id : Int
  offset : Int
  byte_len : Int
  align : Int
  arena_gen : Int
  view_gen : Int
}

///|
#derive(Eq, Debug)
pub(all) struct ArenaViewToken {
  arena_gen : Int
  view_gen : Int
  memory_bytes : Int
}

///|
struct LeaseSlot {
  lease_id : Int
  offset : Int
  byte_len : Int
  align : Int
  arena_gen : Int
  view_gen : Int
  mut state : LeaseState
}

///|
fn slices_overlap(off_a : Int, len_a : Int, off_b : Int, len_b : Int) -> Bool {
  if len_a == 0 || len_b == 0 {
    return false
  }
  // Subtraction-based overlap check: avoids computing `off + len`.
  if off_a <= off_b {
    off_b - off_a < len_a
  } else {
    off_a - off_b < len_b
  }
}

///|
/// Ownership-fenced wrapper around frozen v3 `@arena.StagingArena` implementing
/// `SWB4-022` (overflow-safe bounds + alignment) and `SWB4-038` (lease -> publish
/// immutable -> consume/retire, mandatory view invalidation on `memory.grow` or
/// generation change).
pub struct FencedStagingArena {
  arena : @arena.StagingArena
  mut arena_gen : Int
  mut view_gen : Int
  mut memory_bytes : Int
  transport : TransportMode
  mut next_lease_id : Int
  slots : Array[LeaseSlot]
}

///|
pub fn FencedStagingArena::init(
  capacity_bytes? : Int = 65536,
  transport? : TransportMode = TransferBacked,
  isolation? : IsolationProfile = IsolationProfile::default_unisolated(),
) -> Result[FencedStagingArena, RenderError] {
  match select_transport_mode(transport, isolation) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match @arena.StagingArena::init(capacity_bytes~) {
    Err(e) => Err(ArenaError(e))
    Ok(arena) => {
      let cap = arena.capacity()
      let base = arena.base_offset()
      let mem_bytes = if base >= 0 && cap <= 2147483647 - base {
        base + cap
      } else {
        cap
      }
      Ok({
        arena,
        arena_gen: arena.generation(),
        view_gen: 1,
        memory_bytes: mem_bytes,
        transport,
        next_lease_id: 1,
        slots: [],
      })
    }
  }
}

///|
pub fn FencedStagingArena::capacity(self : FencedStagingArena) -> Int {
  self.arena.capacity()
}

///|
pub fn FencedStagingArena::arena_gen(self : FencedStagingArena) -> Int {
  self.arena_gen
}

///|
pub fn FencedStagingArena::view_gen(self : FencedStagingArena) -> Int {
  self.view_gen
}

///|
pub fn FencedStagingArena::memory_bytes(self : FencedStagingArena) -> Int {
  self.memory_bytes
}

///|
pub fn FencedStagingArena::transport(self : FencedStagingArena) -> TransportMode {
  self.transport
}

///|
pub fn FencedStagingArena::current_view(
  self : FencedStagingArena,
) -> ArenaViewToken {
  {
    arena_gen: self.arena_gen,
    view_gen: self.view_gen,
    memory_bytes: self.memory_bytes,
  }
}

///|
pub fn FencedStagingArena::begin_frame(
  self : FencedStagingArena,
) -> Result[Unit, RenderError] {
  match self.arena.begin_frame() {
    Ok(_) => Ok(())
    Err(e) => Err(ArenaError(e))
  }
}

///|
pub fn FencedStagingArena::end_frame(self : FencedStagingArena) -> Int {
  self.arena.end_frame()
}

///|
pub fn FencedStagingArena::dispose(self : FencedStagingArena) -> Unit {
  self.arena_gen = self.arena_gen + 1
  self.view_gen = self.view_gen + 1
  self.slots.clear()
  self.arena.dispose()
}

///|
/// Phase 0 mandatory rule: any `memory.grow` MUST invalidate all previously
/// created typed-array views and outstanding leases.
pub fn FencedStagingArena::on_memory_grow(
  self : FencedStagingArena,
  new_memory_bytes : Int,
) -> ArenaViewToken {
  if new_memory_bytes > self.memory_bytes {
    self.memory_bytes = new_memory_bytes
  }
  self.view_gen = self.view_gen + 1
  self.arena_gen = self.arena_gen + 1
  self.slots.clear()
  self.current_view()
}

///|
/// Context-loss fencing: advances `arena_gen` and `view_gen`, invalidating any
/// pre-loss view or unpublished/unconsumed lease.
pub fn FencedStagingArena::on_context_loss(
  self : FencedStagingArena,
) -> ArenaViewToken {
  self.arena_gen = self.arena_gen + 1
  self.view_gen = self.view_gen + 1
  self.slots.clear()
  self.current_view()
}

///|
pub fn FencedStagingArena::validate_slice(
  self : FencedStagingArena,
  offset : Int,
  byte_len : Int,
  align? : Int = V4_DEFAULT_SPAN_ALIGN,
) -> Result[Int, RenderError] {
  let cap = self.arena.capacity()
  if align < 1 || align > 65536 || (offset >= 0 && offset % align != 0) {
    return Err(SliceMisaligned(offset~, align~))
  }
  if !check_slice_bounds_aligned(cap, offset, byte_len, align) {
    return Err(SliceOutOfBounds(offset~, byte_len~, capacity=cap))
  }
  match self.arena.validate_slice(offset, byte_len, align~) {
    Ok(abs_off) => Ok(abs_off)
    Err(e) => Err(ArenaError(e))
  }
}

///|
fn FencedStagingArena::find_slot_index(
  self : FencedStagingArena,
  lease_id : Int,
) -> Int? {
  for i = 0; i < self.slots.length(); i = i + 1 {
    if self.slots[i].lease_id == lease_id {
      return Some(i)
    }
  }
  None
}

///|
pub fn FencedStagingArena::lease_state(
  self : FencedStagingArena,
  lease_id : Int,
) -> LeaseState {
  match self.find_slot_index(lease_id) {
    Some(idx) => self.slots[idx].state
    None => Free
  }
}

///|
pub fn FencedStagingArena::active_lease_count(self : FencedStagingArena) -> Int {
  let mut count = 0
  for i = 0; i < self.slots.length(); i = i + 1 {
    match self.slots[i].state {
      Free => ()
      ProducerWriting | PublishedToConsumer => count = count + 1
    }
  }
  count
}

///|
/// Step 1 of `SWB4-038`: Producer leases a writable aligned slice.
/// Refuses overlap with any unretired (`ProducerWriting` or `PublishedToConsumer`) lease.
pub fn FencedStagingArena::lease_writable(
  self : FencedStagingArena,
  offset : Int,
  byte_len : Int,
  align? : Int = V4_DEFAULT_SPAN_ALIGN,
) -> Result[ArenaLease, RenderError] {
  match self.validate_slice(offset, byte_len, align~) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  for i = 0; i < self.slots.length(); i = i + 1 {
    let slot = self.slots[i]
    match slot.state {
      Free => ()
      ProducerWriting | PublishedToConsumer =>
        if slices_overlap(slot.offset, slot.byte_len, offset, byte_len) {
          return Err(LeaseOverlap(offset~, byte_len~))
        }
    }
  }
  let (admit, next_code) = check_lease_transition(
    Free.code(),
    self.arena_gen,
    self.arena_gen,
    0,
  )
  if !admit || next_code != ProducerWriting.code() {
    return Err(
      LeaseStateViolation(lease_id=0, detail="failed to enter ProducerWriting"),
    )
  }
  let lease_id = self.next_lease_id
  self.next_lease_id = self.next_lease_id + 1
  self.slots.push({
    lease_id,
    offset,
    byte_len,
    align,
    arena_gen: self.arena_gen,
    view_gen: self.view_gen,
    state: ProducerWriting,
  })
  Ok({
    lease_id,
    offset,
    byte_len,
    align,
    arena_gen: self.arena_gen,
    view_gen: self.view_gen,
  })
}

///|
/// Step 2 of `SWB4-038`: Producer writes bytes into a leased slice while in
/// `ProducerWriting`. Rejects write-after-publish, stale `arena_gen`, or stale `view_gen`.
pub fn FencedStagingArena::write_lease(
  self : FencedStagingArena,
  lease : ArenaLease,
  payload : Bytes,
) -> Result[Int, RenderError] {
  if lease.view_gen != self.view_gen {
    return Err(
      StaleViewGeneration(expected=self.view_gen, actual=lease.view_gen),
    )
  }
  if lease.arena_gen != self.arena_gen {
    return Err(
      StaleArenaGeneration(expected=self.arena_gen, actual=lease.arena_gen),
    )
  }
  match self.find_slot_index(lease.lease_id) {
    None =>
      Err(
        LeaseStateViolation(
          lease_id=lease.lease_id,
          detail="unknown or retired lease",
        ),
      )
    Some(idx) => {
      let slot = self.slots[idx]
      if slot.view_gen != self.view_gen || slot.arena_gen != self.arena_gen {
        return Err(
          StaleViewGeneration(expected=self.view_gen, actual=slot.view_gen),
        )
      }
      if slot.offset % slot.align != 0 {
        return Err(SliceMisaligned(offset=slot.offset, align=slot.align))
      }
      let (admit, _) = check_lease_transition(
        slot.state.code(),
        self.arena_gen,
        lease.arena_gen,
        2,
      )
      if !admit {
        return Err(
          LeaseStateViolation(
            lease_id=lease.lease_id,
            detail="write forbidden after publish or retire",
          ),
        )
      }
      if payload.length() != slot.byte_len {
        return Err(
          SliceOutOfBounds(
            offset=slot.offset,
            byte_len=payload.length(),
            capacity=slot.byte_len,
          ),
        )
      }
      match self.arena.write_bytes(slot.offset, payload) {
        Ok(abs_off) => Ok(abs_off)
        Err(e) => Err(ArenaError(e))
      }
    }
  }
}

///|
/// Step 3 of `SWB4-038`: Producer publishes a filled lease, freezing it immutable
/// (`PublishedToConsumer`) until the matching consumer acknowledges and retires it.
pub fn FencedStagingArena::publish_lease(
  self : FencedStagingArena,
  lease : ArenaLease,
) -> Result[ArenaLease, RenderError] {
  if lease.view_gen != self.view_gen {
    return Err(
      StaleViewGeneration(expected=self.view_gen, actual=lease.view_gen),
    )
  }
  if lease.arena_gen != self.arena_gen {
    return Err(
      StaleArenaGeneration(expected=self.arena_gen, actual=lease.arena_gen),
    )
  }
  match self.find_slot_index(lease.lease_id) {
    None =>
      Err(
        LeaseStateViolation(
          lease_id=lease.lease_id,
          detail="unknown or retired lease",
        ),
      )
    Some(idx) => {
      let slot = self.slots[idx]
      let (admit, next_code) = check_lease_transition(
        slot.state.code(),
        self.arena_gen,
        lease.arena_gen,
        1,
      )
      if !admit || next_code != PublishedToConsumer.code() {
        return Err(
          LeaseStateViolation(
            lease_id=lease.lease_id,
            detail="lease must be ProducerWriting to publish",
          ),
        )
      }
      slot.state = PublishedToConsumer
      Ok(lease)
    }
  }
}

///|
/// Step 4 of `SWB4-038`: Consumer reads published immutable bytes using a live
/// `ArenaViewToken` and retires the lease so the range can be reused later.
/// Rejects stale views (post-`memory.grow` or post-context-loss), unpublished leases,
/// and double-retire.
pub fn FencedStagingArena::consume_and_retire(
  self : FencedStagingArena,
  lease : ArenaLease,
  view : ArenaViewToken,
) -> Result[Bytes, RenderError] {
  if view.view_gen != self.view_gen || lease.view_gen != self.view_gen {
    return Err(
      StaleViewGeneration(expected=self.view_gen, actual=view.view_gen),
    )
  }
  if view.arena_gen != self.arena_gen || lease.arena_gen != self.arena_gen {
    return Err(
      StaleArenaGeneration(expected=self.arena_gen, actual=view.arena_gen),
    )
  }
  match self.find_slot_index(lease.lease_id) {
    None =>
      Err(
        LeaseStateViolation(
          lease_id=lease.lease_id,
          detail="lease already retired or unknown",
        ),
      )
    Some(idx) => {
      let slot = self.slots[idx]
      let (admit, next_code) = check_lease_transition(
        slot.state.code(),
        self.arena_gen,
        lease.arena_gen,
        3,
      )
      if !admit || next_code != Free.code() {
        return Err(
          LeaseStateViolation(
            lease_id=lease.lease_id,
            detail="cannot consume/retire lease unless PublishedToConsumer (double-retire rejected)",
          ),
        )
      }
      match self.arena.read_bytes(slot.offset, slot.byte_len) {
        Err(e) => Err(ArenaError(e))
        Ok(bytes) => {
          slot.state = Free
          Ok(bytes)
        }
      }
    }
  }
}
