///|
/// Legacy v2->v3->v4 runtime save, reload, and resume compatibility (`SWB4-009`).
///
/// Invokes the production `hoskinson/jenevelle/opfs` codec (`SC3C` 24,588-byte
/// canonical payloads, `SCR3`/`SCC3` regions, CRC32 quarantine, canonical region
/// locks, monotonic revisions via `@opfs.next_chunk_revision` -> `@proofs.v3_next_revision`)
/// and `@opfs.ChunkEditController`, while preserving isolation from v4's separate
/// `v4_assets/` publication namespace.

///|
pub const LEGACY_V3_PAYLOAD_FORMAT_VERSION : UInt = 3U

///|
pub const LEGACY_V2_ORIGIN_VERSION : UInt = 2U

///|
#derive(Eq, @debug.Debug)
pub(all) struct TerrainBlockEdit {
  cx : Int
  cz : Int
  x : Int
  y : Int
  z : Int
  block_id : UInt
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct InventorySlot {
  slot_index : Int
  item_id : UInt
  count : Int
}

///|
/// Pinned v2-origin legacy save containing terrain seed, chunk coords, block edits,
/// player inventory, and player position/orientation (`SWB4-009`).
#derive(Eq, @debug.Debug)
pub(all) struct V2LegacySave {
  world_id : String
  terrain_seed : UInt
  chunk_coords : Array[(Int, Int)]
  terrain_edits : Array[TerrainBlockEdit]
  inventory : Array[InventorySlot]
  player_pos : Vec3
  player_yaw : Double
  player_pitch : Double
}

///|
/// Normalized v3 world snapshot persisted via `hoskinson/jenevelle/opfs` (`SWB4-009`).
#derive(Eq, @debug.Debug)
pub(all) struct V3WorldSnapshot {
  format_version : Int
  origin_version : Int
  world_id : String
  terrain_seed : UInt
  terrain_edits : Array[TerrainBlockEdit]
  inventory : Array[InventorySlot]
  player_pos : Vec3
  player_yaw : Double
  player_pitch : Double
  chunk_revisions : Array[(Int, Int, UInt64)]
  durable_revision : UInt64
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum LegacySaveError {
  OpfsFailure(String)
  InvalidPayload(String)
  PartialPublishDetected(
    expected_rev~ : UInt64,
    actual_rev~ : UInt64,
    cx~ : Int,
    cz~ : Int,
  )
  NamespaceCollision(String)
  NonFinitePlayerState
  MissingChunk(cx~ : Int, cz~ : Int)
  QuarantinedChunk(cx~ : Int, cz~ : Int, reason~ : String)
}

///|
fn put_u32_le(buf : FixedArray[Byte], off : Int, v : UInt) -> Unit {
  buf[off] = (v & 0xFFU).to_byte()
  buf[off + 1] = ((v >> 8) & 0xFFU).to_byte()
  buf[off + 2] = ((v >> 16) & 0xFFU).to_byte()
  buf[off + 3] = ((v >> 24) & 0xFFU).to_byte()
}

///|
fn put_i32_le(buf : FixedArray[Byte], off : Int, v : Int) -> Unit {
  put_u32_le(buf, off, v.reinterpret_as_uint())
}

///|
fn put_u64_le(buf : FixedArray[Byte], off : Int, v : UInt64) -> Unit {
  put_u32_le(buf, off, (v & 0xFFFFFFFFUL).to_uint())
  put_u32_le(buf, off + 4, ((v >> 32) & 0xFFFFFFFFUL).to_uint())
}

///|
fn put_f32_le(buf : FixedArray[Byte], off : Int, v : Double) -> Unit {
  let f = canonical_f32(Float::from_double(v))
  put_u32_le(buf, off, f.reinterpret_as_uint())
}

///|
fn get_u32_le(bytes : Bytes, off : Int) -> UInt {
  let b0 = bytes[off].to_uint()
  let b1 = bytes[off + 1].to_uint()
  let b2 = bytes[off + 2].to_uint()
  let b3 = bytes[off + 3].to_uint()
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
fn get_i32_le(bytes : Bytes, off : Int) -> Int {
  get_u32_le(bytes, off).reinterpret_as_int()
}

///|
fn get_u64_le(bytes : Bytes, off : Int) -> UInt64 {
  let lo = get_u32_le(bytes, off).to_uint64()
  let hi = get_u32_le(bytes, off + 4).to_uint64()
  lo | (hi << 32)
}

///|
fn get_f32_le(bytes : Bytes, off : Int) -> Double {
  Float::reinterpret_from_uint(get_u32_le(bytes, off)).to_double()
}

///|
priv struct DecodedV3ChunkData {
  format_version : Int
  origin_version : Int
  terrain_seed : UInt
  commit_epoch_rev : UInt64
  has_player_meta : Bool
  player_pos : Vec3
  player_yaw : Double
  player_pitch : Double
  inventory : Array[InventorySlot]
  terrain_edits : Array[TerrainBlockEdit]
}

///|
/// Encodes a chunk's terrain edits (and player state/inventory for primary chunks)
/// into the canonical 24,588-byte `SC3C` payload verified by `@opfs.is_canonical_sc3c_payload`.
pub fn encode_v3_sc3c_chunk_payload(
  origin_version : Int,
  terrain_seed : UInt,
  commit_epoch_rev : UInt64,
  has_player_meta : Bool,
  player_pos : Vec3,
  player_yaw : Double,
  player_pitch : Double,
  inventory : Array[InventorySlot],
  chunk_edits : Array[TerrainBlockEdit],
) -> Result[Bytes, LegacySaveError] {
  if !player_pos.is_finite() ||
    !double_is_finite(player_yaw) ||
    !double_is_finite(player_pitch) {
    return Err(NonFinitePlayerState)
  }
  let inv_count = if has_player_meta { inventory.length() } else { 0 }
  let edit_count = chunk_edits.length()
  let needed = 56 + inv_count * 12 + edit_count * 24 + 4
  if needed > @opfs.CANONICAL_CHUNK_BYTES {
    return Err(InvalidPayload("SC3C payload capacity exceeded"))
  }
  let buf : FixedArray[Byte] = FixedArray::make(
    @opfs.CANONICAL_CHUNK_BYTES,
    b'\x00',
  )
  put_u32_le(buf, 0, @opfs.SC3C_MAGIC)
  put_u32_le(buf, 4, LEGACY_V3_PAYLOAD_FORMAT_VERSION)
  put_u32_le(buf, 8, origin_version.reinterpret_as_uint())
  put_u32_le(buf, 12, terrain_seed)
  put_u64_le(buf, 16, commit_epoch_rev)
  put_u32_le(buf, 24, if has_player_meta { 1U } else { 0U })
  put_f32_le(buf, 28, player_pos.x)
  put_f32_le(buf, 32, player_pos.y)
  put_f32_le(buf, 36, player_pos.z)
  put_f32_le(buf, 40, player_yaw)
  put_f32_le(buf, 44, player_pitch)
  put_u32_le(buf, 48, inv_count.reinterpret_as_uint())
  put_u32_le(buf, 52, edit_count.reinterpret_as_uint())

  let mut cursor = 56
  if has_player_meta {
    for slot in inventory {
      put_i32_le(buf, cursor, slot.slot_index)
      put_u32_le(buf, cursor + 4, slot.item_id)
      put_i32_le(buf, cursor + 8, slot.count)
      cursor = cursor + 12
    }
  }
  for ed in chunk_edits {
    put_i32_le(buf, cursor, ed.cx)
    put_i32_le(buf, cursor + 4, ed.cz)
    put_i32_le(buf, cursor + 8, ed.x)
    put_i32_le(buf, cursor + 12, ed.y)
    put_i32_le(buf, cursor + 16, ed.z)
    put_u32_le(buf, cursor + 20, ed.block_id)
    cursor = cursor + 24
  }
  let body_bytes = Bytes::from_array(buf)
  let checksum = @opfs.crc32_range(body_bytes, 0, @opfs.CANONICAL_CHUNK_BYTES - 4)
  put_u32_le(buf, @opfs.CANONICAL_CHUNK_BYTES - 4, checksum)
  let out = Bytes::from_array(buf)
  if !@opfs.is_canonical_sc3c_payload(out) {
    return Err(InvalidPayload("failed canonical SC3C magic/size invariant"))
  }
  Ok(out)
}

///|
fn decode_v3_sc3c_chunk_payload(
  bytes : Bytes,
) -> Result[DecodedV3ChunkData, LegacySaveError] {
  if !@opfs.is_canonical_sc3c_payload(bytes) {
    return Err(InvalidPayload("not a canonical 24588-byte SC3C chunk payload"))
  }
  let stored_crc = get_u32_le(bytes, @opfs.CANONICAL_CHUNK_BYTES - 4)
  let actual_crc = @opfs.crc32_range(bytes, 0, @opfs.CANONICAL_CHUNK_BYTES - 4)
  if stored_crc != actual_crc {
    return Err(InvalidPayload("SC3C inner payload CRC32 mismatch"))
  }
  let format_version = get_u32_le(bytes, 4).reinterpret_as_int()
  if format_version != 3 {
    return Err(InvalidPayload("unsupported v3 format version"))
  }
  let origin_version = get_u32_le(bytes, 8).reinterpret_as_int()
  let terrain_seed = get_u32_le(bytes, 12)
  let commit_epoch_rev = get_u64_le(bytes, 16)
  let has_player_meta = get_u32_le(bytes, 24) == 1U
  let player_pos = Vec3::new(
    get_f32_le(bytes, 28),
    get_f32_le(bytes, 32),
    get_f32_le(bytes, 36),
  )
  let player_yaw = get_f32_le(bytes, 40)
  let player_pitch = get_f32_le(bytes, 44)
  if !player_pos.is_finite() ||
    !double_is_finite(player_yaw) ||
    !double_is_finite(player_pitch) {
    return Err(NonFinitePlayerState)
  }
  let inv_count = get_u32_le(bytes, 48).reinterpret_as_int()
  let edit_count = get_u32_le(bytes, 52).reinterpret_as_int()
  if inv_count < 0 ||
    edit_count < 0 ||
    56 + inv_count * 12 + edit_count * 24 + 4 > @opfs.CANONICAL_CHUNK_BYTES {
    return Err(InvalidPayload("SC3C record counts out of bounds"))
  }
  let mut cursor = 56
  let inventory : Array[InventorySlot] = []
  for _i = 0; _i < inv_count; _i = _i + 1 {
    inventory.push({
      slot_index: get_i32_le(bytes, cursor),
      item_id: get_u32_le(bytes, cursor + 4),
      count: get_i32_le(bytes, cursor + 8),
    })
    cursor = cursor + 12
  }
  let terrain_edits : Array[TerrainBlockEdit] = []
  for _i = 0; _i < edit_count; _i = _i + 1 {
    terrain_edits.push({
      cx: get_i32_le(bytes, cursor),
      cz: get_i32_le(bytes, cursor + 4),
      x: get_i32_le(bytes, cursor + 8),
      y: get_i32_le(bytes, cursor + 12),
      z: get_i32_le(bytes, cursor + 16),
      block_id: get_u32_le(bytes, cursor + 20),
    })
    cursor = cursor + 24
  }
  Ok({
    format_version,
    origin_version,
    terrain_seed,
    commit_epoch_rev,
    has_player_meta,
    player_pos,
    player_yaw,
    player_pitch,
    inventory,
    terrain_edits,
  })
}

///|
fn edits_for_chunk(
  edits : Array[TerrainBlockEdit],
  cx : Int,
  cz : Int,
) -> Array[TerrainBlockEdit] {
  let out : Array[TerrainBlockEdit] = []
  for e in edits {
    if e.cx == cx && e.cz == cz {
      out.push(e)
    }
  }
  out
}

///|
fn compare_edit(a : TerrainBlockEdit, b : TerrainBlockEdit) -> Int {
  if a.cx != b.cx {
    return if a.cx < b.cx { -1 } else { 1 }
  }
  if a.cz != b.cz {
    return if a.cz < b.cz { -1 } else { 1 }
  }
  if a.x != b.x {
    return if a.x < b.x { -1 } else { 1 }
  }
  if a.y != b.y {
    return if a.y < b.y { -1 } else { 1 }
  }
  if a.z != b.z {
    return if a.z < b.z { -1 } else { 1 }
  }
  if a.block_id != b.block_id {
    return if a.block_id < b.block_id { -1 } else { 1 }
  }
  0
}

///|
/// Deterministically normalizes a `V3WorldSnapshot` (sorted edits, sorted inventory,
/// sorted chunk revisions, canonical f32 player position) for exact oracle matching (`SWB4-009`).
pub fn normalize_v3_snapshot(snapshot : V3WorldSnapshot) -> V3WorldSnapshot {
  let edits : Array[TerrainBlockEdit] = []
  for e in snapshot.terrain_edits {
    edits.push(e)
  }
  // Simple insertion sort for guaranteed cross-target determinism
  for i = 1; i < edits.length(); i = i + 1 {
    let key = edits[i]
    let mut j = i - 1
    while j >= 0 && compare_edit(edits[j], key) > 0 {
      edits[j + 1] = edits[j]
      j = j - 1
    }
    edits[j + 1] = key
  }
  let inv : Array[InventorySlot] = []
  for s in snapshot.inventory {
    inv.push(s)
  }
  for i = 1; i < inv.length(); i = i + 1 {
    let key = inv[i]
    let mut j = i - 1
    while j >= 0 && inv[j].slot_index > key.slot_index {
      inv[j + 1] = inv[j]
      j = j - 1
    }
    inv[j + 1] = key
  }
  let revs : Array[(Int, Int, UInt64)] = []
  for r in snapshot.chunk_revisions {
    revs.push(r)
  }
  for i = 1; i < revs.length(); i = i + 1 {
    let key = revs[i]
    let mut j = i - 1
    while j >= 0 &&
          (revs[j].0 > key.0 || (revs[j].0 == key.0 && revs[j].1 > key.1)) {
      revs[j + 1] = revs[j]
      j = j - 1
    }
    revs[j + 1] = key
  }
  {
    format_version: snapshot.format_version,
    origin_version: snapshot.origin_version,
    world_id: snapshot.world_id,
    terrain_seed: snapshot.terrain_seed,
    terrain_edits: edits,
    inventory: inv,
    player_pos: Vec3::new(
      canonical_f32(Float::from_double(snapshot.player_pos.x)).to_double(),
      canonical_f32(Float::from_double(snapshot.player_pos.y)).to_double(),
      canonical_f32(Float::from_double(snapshot.player_pos.z)).to_double(),
    ),
    player_yaw: canonical_f32(Float::from_double(snapshot.player_yaw)).to_double(),
    player_pitch: canonical_f32(Float::from_double(snapshot.player_pitch)).to_double(),
    chunk_revisions: revs,
    durable_revision: snapshot.durable_revision,
  }
}

///|
fn persist_world_chunks(
  world_id : String,
  origin_version : Int,
  terrain_seed : UInt,
  chunk_coords : Array[(Int, Int)],
  terrain_edits : Array[TerrainBlockEdit],
  inventory : Array[InventorySlot],
  player_pos : Vec3,
  player_yaw : Double,
  player_pitch : Double,
  target_rev : UInt64,
  port : @opfs.MockOpfsPort,
  controller : @opfs.ChunkEditController,
  now_ms : Int64,
) -> Result[Array[(Int, Int, UInt64)], LegacySaveError] {
  if chunk_coords.length() == 0 {
    return Err(InvalidPayload("chunk_coords must be non-empty"))
  }
  let epoch = controller.world_epoch()
  let revisions : Array[(Int, Int, UInt64)] = []
  for i = 0; i < chunk_coords.length(); i = i + 1 {
    let (cx, cz) = chunk_coords[i]
    let chunk_edits = edits_for_chunk(terrain_edits, cx, cz)
    let payload = match
      encode_v3_sc3c_chunk_payload(
        origin_version,
        terrain_seed,
        target_rev,
        i == 0,
        player_pos,
        player_yaw,
        player_pitch,
        inventory,
        chunk_edits,
      ) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    let pending = match controller.record_edit(cx, cz, payload, now_ms) {
      Ok(p) => p
      Err(e) => return Err(OpfsFailure(@debug.to_string(e)))
    }
    controller.set_edit_in_flight(cx, cz, pending.edit_seq)
    controller.begin_persist_inflight()
    let outcome_ref : Ref[@opfs.ChunkWriteOutcome?] = { val: None }
    let _ = port.write_chunk(world_id, cx, cz, target_rev, payload, fn(o) {
      outcome_ref.val = Some(o)
    })
    controller.end_persist_inflight()
    match outcome_ref.val {
      Some(@opfs.Durable(revision~, unchanged=_)) => {
        let _ = controller.on_write_outcome(
          epoch,
          cx,
          cz,
          revision,
          @opfs.Durable(revision~, unchanged=false),
          now_ms,
          attempted_seq=pending.edit_seq,
        )
        revisions.push((cx, cz, revision))
      }
      Some(other) => {
        let _ = controller.on_write_outcome(
          epoch,
          cx,
          cz,
          target_rev,
          other,
          now_ms,
          attempted_seq=pending.edit_seq,
        )
        return Err(OpfsFailure(@debug.to_string(other)))
      }
      None =>
        return Err(
          OpfsFailure(
            "interrupted or paused OPFS commit at chunk (" +
            cx.to_string() +
            "," +
            cz.to_string() +
            ")",
          ),
        )
    }
  }
  Ok(revisions)
}

///|
/// Migrates a pinned v2-origin save into the production v3 OPFS authority boundary
/// (`hoskinson/jenevelle/opfs`) preserving terrain, edits, inventory, and player position (`SWB4-009`).
pub fn migrate_v2_to_v3_opfs(
  v2 : V2LegacySave,
  port : @opfs.MockOpfsPort,
  controller : @opfs.ChunkEditController,
  now_ms : Int64,
) -> Result[V3WorldSnapshot, LegacySaveError] {
  let open_res : Ref[Result[@opfs.StorageAuthority, @opfs.OpfsError]?] = {
    val: None,
  }
  let _ = port.open_world(v2.world_id, fn(r) { open_res.val = Some(r) })
  let auth = match open_res.val {
    Some(Ok(a)) => a
    Some(Err(e)) => return Err(OpfsFailure(@debug.to_string(e)))
    None => return Err(OpfsFailure("open_world did not settle"))
  }
  let _ = controller.on_store_opened(controller.world_epoch(), Ok(auth))
  match auth {
    @opfs.UnsavedAuthority =>
      return Err(OpfsFailure("cannot durably migrate under UnsavedAuthority"))
    _ => ()
  }
  let rev1 = match @opfs.next_chunk_revision(0UL) {
    Ok(r) => r
    Err(e) => return Err(OpfsFailure(@debug.to_string(e)))
  }
  let revs = match
    persist_world_chunks(
      v2.world_id,
      2,
      v2.terrain_seed,
      v2.chunk_coords,
      v2.terrain_edits,
      v2.inventory,
      v2.player_pos,
      v2.player_yaw,
      v2.player_pitch,
      rev1,
      port,
      controller,
      now_ms,
    ) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  Ok(
    normalize_v3_snapshot({
      format_version: 3,
      origin_version: 2,
      world_id: v2.world_id,
      terrain_seed: v2.terrain_seed,
      terrain_edits: v2.terrain_edits,
      inventory: v2.inventory,
      player_pos: v2.player_pos,
      player_yaw: v2.player_yaw,
      player_pitch: v2.player_pitch,
      chunk_revisions: revs,
      durable_revision: rev1,
    }),
  )
}

///|
/// Performs a v3 menu Save operation advancing monotonic chunk revisions through
/// `@opfs.next_chunk_revision` (`@proofs.v3_next_revision`) and `MockOpfsPort` (`SWB4-009`).
pub fn v3_menu_save(
  snapshot : V3WorldSnapshot,
  port : @opfs.MockOpfsPort,
  controller : @opfs.ChunkEditController,
  now_ms : Int64,
) -> Result[V3WorldSnapshot, LegacySaveError] {
  let next_rev = match @opfs.next_chunk_revision(snapshot.durable_revision) {
    Ok(r) => r
    Err(e) => return Err(OpfsFailure(@debug.to_string(e)))
  }
  let coords : Array[(Int, Int)] = []
  for r in snapshot.chunk_revisions {
    coords.push((r.0, r.1))
  }
  let revs = match
    persist_world_chunks(
      snapshot.world_id,
      snapshot.origin_version,
      snapshot.terrain_seed,
      coords,
      snapshot.terrain_edits,
      snapshot.inventory,
      snapshot.player_pos,
      snapshot.player_yaw,
      snapshot.player_pitch,
      next_rev,
      port,
      controller,
      now_ms,
    ) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  Ok(
    normalize_v3_snapshot({
      ..snapshot,
      chunk_revisions: revs,
      durable_revision: next_rev,
    }),
  )
}

///|
/// Reloads and resumes a persisted v3 world from `hoskinson/jenevelle/opfs` (`SWB4-009`).
/// Verifies canonical `SC3C` framing, CRC32 integrity, quarantine absence, and strict
/// cross-chunk revision consistency, returning `PartialPublishDetected` on any torn commit.
pub fn v3_reload_and_resume(
  world_id : String,
  chunk_coords : Array[(Int, Int)],
  port : @opfs.MockOpfsPort,
) -> Result[V3WorldSnapshot, LegacySaveError] {
  if chunk_coords.length() == 0 {
    return Err(InvalidPayload("chunk_coords must be non-empty"))
  }
  let mut expected_rev : UInt64? = None
  let mut format_version = 3
  let mut origin_version = 3
  let mut terrain_seed = 0U
  let mut player_pos = Vec3::zero()
  let mut player_yaw = 0.0
  let mut player_pitch = 0.0
  let mut found_player_meta = false
  let inventory : Array[InventorySlot] = []
  let terrain_edits : Array[TerrainBlockEdit] = []
  let chunk_revisions : Array[(Int, Int, UInt64)] = []

  for coord in chunk_coords {
    let (cx, cz) = coord
    let read_res : Ref[Result[@opfs.ChunkReadOutcome, @opfs.OpfsError]?] = {
      val: None,
    }
    let _ = port.read_chunk(world_id, cx, cz, fn(r) { read_res.val = Some(r) })
    let rec = match read_res.val {
      Some(Ok(@opfs.Found(r))) => r
      Some(Ok(@opfs.Missing)) => return Err(MissingChunk(cx~, cz~))
      Some(Ok(@opfs.Quarantined(q))) =>
        return Err(QuarantinedChunk(cx~, cz~, reason=q.reason))
      Some(Err(e)) => return Err(OpfsFailure(@debug.to_string(e)))
      None => return Err(OpfsFailure("read_chunk did not settle"))
    }
    let decoded = match decode_v3_sc3c_chunk_payload(rec.payload) {
      Ok(d) => d
      Err(e) => return Err(e)
    }
    if decoded.commit_epoch_rev != rec.revision {
      return Err(
        PartialPublishDetected(
          expected_rev=rec.revision,
          actual_rev=decoded.commit_epoch_rev,
          cx~,
          cz~,
        ),
      )
    }
    match expected_rev {
      None => {
        expected_rev = Some(rec.revision)
        format_version = decoded.format_version
        origin_version = decoded.origin_version
        terrain_seed = decoded.terrain_seed
      }
      Some(er) =>
        if rec.revision != er || decoded.format_version != format_version {
          return Err(
            PartialPublishDetected(
              expected_rev=er,
              actual_rev=rec.revision,
              cx~,
              cz~,
            ),
          )
        }
    }
    if decoded.has_player_meta {
      found_player_meta = true
      player_pos = decoded.player_pos
      player_yaw = decoded.player_yaw
      player_pitch = decoded.player_pitch
      for item in decoded.inventory {
        inventory.push(item)
      }
    }
    for ed in decoded.terrain_edits {
      terrain_edits.push(ed)
    }
    chunk_revisions.push((cx, cz, rec.revision))
  }
  if !found_player_meta {
    return Err(InvalidPayload("missing primary player metadata chunk"))
  }
  let durable_rev = match expected_rev {
    Some(r) => r
    None => 0UL
  }
  Ok(
    normalize_v3_snapshot({
      format_version,
      origin_version,
      world_id,
      terrain_seed,
      terrain_edits,
      inventory,
      player_pos,
      player_yaw,
      player_pitch,
      chunk_revisions,
      durable_revision: durable_rev,
    }),
  )
}

///|
/// Verifies that v4 asset storage keys remain strictly isolated from the v3 OPFS
/// world namespace and lock keys (`SWB4-009`).
pub fn verify_v4_asset_namespace_isolation(
  world_id : String,
  v4_asset_keys : Array[String],
) -> Result[Unit, LegacySaveError] {
  let v3_lock = @opfs.canonical_lock_key(world_id, 0, 0)
  for key in v4_asset_keys {
    if !v4_scene_asset_namespace_isolated(@opfs.DEFAULT_APP_NAMESPACE, key) ||
      key == v3_lock {
      return Err(NamespaceCollision(key))
    }
  }
  Ok(())
}
