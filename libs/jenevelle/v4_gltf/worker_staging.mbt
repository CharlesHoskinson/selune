///|
/// Worker asset preparation, `@arena.StagingArena` checked slice packing, and
/// atomic frame-boundary activation (`SWB4-046`).
///
/// Reuses `@arena.StagingArena` (`begin_frame`/`validate_slice`/`write_bytes`/`read_bytes`/`end_frame`)
/// and `@proofs.v3_upload_fits` / `@proofs.v3_worker_admit` via `bounds.mbt`.
/// Preserves the prior active asset and checkpoint across refusal, cancellation, or late decode.

///|
fn align4_up(n : Int) -> Int {
  (n + 3) & -4
}

///|
/// Deterministically packs decoded geometry, skinning, and morph target floats/indices
/// into one contiguous 4-byte-aligned byte payload and stages it inside `@arena.StagingArena` (`SWB4-046`).
pub fn pack_and_stage_asset(
  asset : V4NormalizedAsset,
  arena : @arena.StagingArena,
  arena_offset? : Int = @arena.ARENA_BULK_OFFSET,
) -> Result[V4PackedStagingLayout, V4GlbError] {
  // Compute deterministic section byte sizes
  let mut total_verts = 0
  let mut total_indices = 0
  let mut total_skin_verts = 0
  let mut total_morph_floats = 0
  for mi = 0; mi < asset.meshes.length(); mi = mi + 1 {
    let m = asset.meshes[mi]
    for pi = 0; pi < m.primitives.length(); pi = pi + 1 {
      let p = m.primitives[pi]
      total_verts = total_verts + p.vertex_count
      total_indices = total_indices + p.index_count
      if p.is_skinned {
        total_skin_verts = total_skin_verts + p.vertex_count
      }
      for ti = 0; ti < p.morph_targets.length(); ti = ti + 1 {
        total_morph_floats = total_morph_floats +
          p.morph_targets[ti].position_deltas.length() +
          p.morph_targets[ti].normal_deltas.length()
      }
    }
  }
  let mut total_ibm_floats = 0
  for si = 0; si < asset.skins.length(); si = si + 1 {
    total_ibm_floats = total_ibm_floats +
      asset.skins[si].inverse_bind_matrices.length()
  }

  // Overflow-safe section sizing bounded against arena capacity
  let cap = arena.capacity()
  if cap <= 0 || arena_offset < 0 || arena_offset > cap {
    return Err(
      V4GlbError::StagingBoundsFailed(
        "arena offset \{arena_offset} outside capacity \{cap}",
      ),
    )
  }
  let avail = cap - arena_offset
  if total_verts > avail / 24 ||
    total_indices > avail / 4 ||
    total_skin_verts > avail / 24 ||
    total_ibm_floats > avail / 4 ||
    total_morph_floats > avail / 4 {
    return Err(
      V4GlbError::StagingBoundsFailed(
        "packed asset section exceeds arena budget \{avail}",
      ),
    )
  }
  // Vertex section: pos(3*f32) + norm(3*f32) = 24 bytes/vertex
  let vertex_bytes = total_verts * 24
  let index_bytes = total_indices * 4
  // Skin section: joints(4*u16=8B) + weights(4*f32=16B) = 24B/skinned vertex + IBMs(4B/f32)
  let skin_bytes = total_skin_verts * 24 + total_ibm_floats * 4
  let morph_bytes = total_morph_floats * 4

  if vertex_bytes > avail ||
    index_bytes > avail - vertex_bytes ||
    skin_bytes > avail - vertex_bytes - index_bytes ||
    morph_bytes > avail - vertex_bytes - index_bytes - skin_bytes {
    return Err(
      V4GlbError::StagingBoundsFailed(
        "packed asset total exceeds arena budget \{avail}",
      ),
    )
  }

  let vertex_offset = 0
  let index_offset = align4_up(vertex_offset + vertex_bytes)
  let skin_offset = align4_up(index_offset + index_bytes)
  let morph_offset = align4_up(skin_offset + skin_bytes)
  let total_bytes = align4_up(morph_offset + morph_bytes)
  let effective_total = if total_bytes == 0 { 4 } else { total_bytes }

  // Pre-validate staging arena slice bounds with subtraction-from-capacity BEFORE allocating
  if !v4_staging_slice_fits(arena.capacity(), arena_offset, effective_total, 4) {
    return Err(
      V4GlbError::StagingBoundsFailed(
        "packed asset [\{arena_offset}, +\{effective_total}) exceeds arena capacity \{arena.capacity()}",
      ),
    )
  }

  let buf : FixedArray[Byte] = FixedArray::make(effective_total, b'\x00')
  let mut v_cur = vertex_offset
  let mut i_cur = index_offset
  let mut s_cur = skin_offset
  let mut m_cur = morph_offset

  for mi = 0; mi < asset.meshes.length(); mi = mi + 1 {
    let m = asset.meshes[mi]
    for pi = 0; pi < m.primitives.length(); pi = pi + 1 {
      let p = m.primitives[pi]
      for v = 0; v < p.vertex_count; v = v + 1 {
        write_u32_le(buf, v_cur, p.positions[v * 3].reinterpret_as_uint())
        write_u32_le(buf, v_cur + 4, p.positions[v * 3 + 1].reinterpret_as_uint())
        write_u32_le(buf, v_cur + 8, p.positions[v * 3 + 2].reinterpret_as_uint())
        write_u32_le(buf, v_cur + 12, p.normals[v * 3].reinterpret_as_uint())
        write_u32_le(buf, v_cur + 16, p.normals[v * 3 + 1].reinterpret_as_uint())
        write_u32_le(buf, v_cur + 20, p.normals[v * 3 + 2].reinterpret_as_uint())
        v_cur = v_cur + 24
      }
      for ix = 0; ix < p.index_count; ix = ix + 1 {
        write_u32_le(buf, i_cur, p.indices[ix].reinterpret_as_uint())
        i_cur = i_cur + 4
      }
      if p.is_skinned {
        for v = 0; v < p.vertex_count; v = v + 1 {
          for c = 0; c < 4; c = c + 1 {
            write_u16_le(buf, s_cur + c * 2, p.joints[v * 4 + c])
          }
          for c = 0; c < 4; c = c + 1 {
            write_u32_le(
              buf,
              s_cur + 8 + c * 4,
              p.weights[v * 4 + c].reinterpret_as_uint(),
            )
          }
          s_cur = s_cur + 24
        }
      }
      for ti = 0; ti < p.morph_targets.length(); ti = ti + 1 {
        let mt = p.morph_targets[ti]
        for k = 0; k < mt.position_deltas.length(); k = k + 1 {
          write_u32_le(buf, m_cur, mt.position_deltas[k].reinterpret_as_uint())
          m_cur = m_cur + 4
        }
        for k = 0; k < mt.normal_deltas.length(); k = k + 1 {
          write_u32_le(buf, m_cur, mt.normal_deltas[k].reinterpret_as_uint())
          m_cur = m_cur + 4
        }
      }
    }
  }
  for si = 0; si < asset.skins.length(); si = si + 1 {
    let ibms = asset.skins[si].inverse_bind_matrices
    for k = 0; k < ibms.length(); k = k + 1 {
      write_u32_le(buf, s_cur, ibms[k].reinterpret_as_uint())
      s_cur = s_cur + 4
    }
  }

  let packed = Bytes::from_array(buf)
  let packed_sha256 = @idb.sha256_bytes(packed)

  // Stage through StagingArena checked lifecycle
  let began_here = !arena.in_frame()
  if began_here {
    match arena.begin_frame() {
      Err(_) =>
        return Err(
          V4GlbError::StagingBoundsFailed("StagingArena::begin_frame failed"),
        )
      Ok(_) => ()
    }
  }
  match arena.validate_slice(arena_offset, effective_total, align=4) {
    Err(_) => {
      if began_here {
        let _ = arena.end_frame()
      }
      return Err(
        V4GlbError::StagingBoundsFailed(
          "StagingArena::validate_slice rejected [\{arena_offset}, +\{effective_total})",
        ),
      )
    }
    Ok(_) => ()
  }
  match arena.write_bytes(arena_offset, packed) {
    Err(_) => {
      if began_here {
        let _ = arena.end_frame()
      }
      return Err(
        V4GlbError::StagingBoundsFailed("StagingArena::write_bytes failed"),
      )
    }
    Ok(written) =>
      if written != effective_total {
        if began_here {
          let _ = arena.end_frame()
        }
        return Err(
          V4GlbError::StagingBoundsFailed(
            "StagingArena::write_bytes wrote \{written}, expected \{effective_total}",
          ),
        )
      }
  }
  // Readback digest check at host staging boundary
  let readback = match arena.read_bytes(arena_offset, effective_total) {
    Ok(rb) => rb
    Err(_) => {
      if began_here {
        let _ = arena.end_frame()
      }
      return Err(
        V4GlbError::StagingBoundsFailed("StagingArena::read_bytes failed"),
      )
    }
  }
  if began_here {
    let _ = arena.end_frame()
  }
  let readback_sha256 = @idb.sha256_bytes(readback)
  if readback_sha256 != packed_sha256 {
    return Err(
      V4GlbError::DigestMismatch(
        expected=packed_sha256,
        actual=readback_sha256,
      ),
    )
  }

  Ok({
    arena_offset,
    total_bytes: effective_total,
    vertex_offset,
    vertex_bytes,
    index_offset,
    index_bytes,
    skin_offset,
    skin_bytes,
    morph_offset,
    morph_bytes,
    packed_sha256,
  })
}

///|
/// Worker-side decode and staging entry point (`SWB4-046`, `SWB4-047`).
/// Verifies manifest + SHA-256 BEFORE decoding, enforces profile/bounds/core skinning,
/// and stages validated packed buffers into `@arena.StagingArena`.
pub fn prepare_asset_in_worker(
  ticket : V4AssetTicket,
  manifest : V4PublicationManifest,
  glb_bytes : Bytes,
  arena : @arena.StagingArena,
  arena_offset? : Int = @arena.ARENA_BULK_OFFSET,
) -> Result[V4PreparedAssetPacket, V4RefusalDiagnostic] {
  if ticket.scene_revision != manifest.scene_revision ||
    ticket.artifact_digest != manifest.payload_sha256 {
    let err = V4GlbError::StaleTicket(
      "ticket (rev=\{ticket.scene_revision}, digest=\{ticket.artifact_digest}) mismatches manifest (rev=\{manifest.scene_revision}, digest=\{manifest.payload_sha256})",
    )
    return Err(classify_refusal(err))
  }
  let asset = match admit_published_glb(manifest, glb_bytes) {
    Ok(a) => a
    Err(e) => return Err(classify_refusal(e))
  }
  let layout = match pack_and_stage_asset(asset, arena, arena_offset~) {
    Ok(l) => l
    Err(e) => return Err(classify_refusal(e))
  }
  Ok({ ticket, asset, layout, arena_generation: arena.generation() })
}

///|
/// Main-thread worker-ticket session managing staged preparation, atomic
/// frame-boundary activation, cancellation, and static checkpoint preservation (`SWB4-046`, `SWB4-048`).
pub struct V4AssetLoaderSession {
  priv mut active_asset : V4NormalizedAsset?
  priv mut active_ticket : V4AssetTicket?
  priv mut active_checkpoint : V4StaticCheckpoint?
  priv mut live_ticket : V4AssetTicket?
  priv mut pending_activation : V4PreparedAssetPacket?
  priv mut last_refusal : V4RefusalDiagnostic?
  priv mut in_flight : Int
  priv mut next_request_gen : Int
  priv mut frame_index : Int
  priv cancelled_gens : Array[Int]
  priv mut stale_discarded_count : Int
}

///|
/// Creates a fresh asset loader session with no active asset yet.
pub fn V4AssetLoaderSession::new() -> V4AssetLoaderSession {
  {
    active_asset: None,
    active_ticket: None,
    active_checkpoint: None,
    live_ticket: None,
    pending_activation: None,
    last_refusal: None,
    in_flight: 0,
    next_request_gen: 1,
    frame_index: 0,
    cancelled_gens: [],
    stale_discarded_count: 0,
  }
}

///|
fn is_gen_cancelled(cancelled_gens : Array[Int], gen : Int) -> Bool {
  for i = 0; i < cancelled_gens.length(); i = i + 1 {
    if cancelled_gens[i] == gen {
      return true
    }
  }
  false
}

///|
/// Submits a new worker decode ticket using `@proofs.v3_worker_admit` bounded slot admission (`SWB4-046`).
/// Supersedes any previous in-flight target ticket without disturbing the live asset or checkpoint.
pub fn V4AssetLoaderSession::submit_ticket(
  self : V4AssetLoaderSession,
  scene_revision : Int,
  clip_id : String,
  artifact_digest : String,
) -> Result[V4AssetTicket, V4GlbError] {
  if scene_revision <= 0 || clip_id.is_empty() || artifact_digest.is_empty() {
    return Err(
      V4GlbError::InvalidManifest(
        "ticket requires positive scene_revision, clip_id, and artifact_digest",
      ),
    )
  }
  let (admitted, next_in_flight) = v4_worker_slot_admit(self.in_flight)
  if !admitted {
    return Err(V4GlbError::WorkerPoolSaturated(self.in_flight))
  }
  match self.active_ticket {
    Some(prev) =>
      if !is_gen_cancelled(self.cancelled_gens, prev.request_gen) {
        self.cancelled_gens.push(prev.request_gen)
      }
    None => ()
  }
  let ticket : V4AssetTicket = {
    scene_revision,
    clip_id,
    artifact_digest,
    request_gen: self.next_request_gen,
  }
  self.next_request_gen = self.next_request_gen + 1
  self.in_flight = next_in_flight
  self.active_ticket = Some(ticket)
  // Drop any staged packet belonging to an earlier superseded ticket
  self.pending_activation = None
  Ok(ticket)
}

///|
/// Cancels the current active decode ticket, preserving the live asset and checkpoint (`SWB4-046`).
pub fn V4AssetLoaderSession::cancel_active_ticket(
  self : V4AssetLoaderSession,
) -> Unit {
  match self.active_ticket {
    Some(t) => {
      if !is_gen_cancelled(self.cancelled_gens, t.request_gen) {
        self.cancelled_gens.push(t.request_gen)
      }
      self.active_ticket = None
      self.pending_activation = None
    }
    None => ()
  }
}

///|
fn tickets_match_exact(a : V4AssetTicket, b : V4AssetTicket) -> Bool {
  v4_worker_ticket_matches(
    a.scene_revision,
    a.request_gen,
    b.scene_revision,
    b.request_gen,
  ) &&
  a.clip_id == b.clip_id &&
  a.artifact_digest == b.artifact_digest
}

///|
/// Settles a completed worker-prepared packet on the main thread (`SWB4-046`).
/// Accepts ONLY an exact match to the current active uncancelled ticket with matching
/// arena generation and valid slice bounds; queues it for the next frame boundary
/// without prematurely mutating the live asset!
pub fn V4AssetLoaderSession::settle_prepared_reply(
  self : V4AssetLoaderSession,
  packet : V4PreparedAssetPacket,
  arena : @arena.StagingArena,
) -> V4LoaderSettlement {
  if self.in_flight > 0 {
    self.in_flight = self.in_flight - 1
  }
  if is_gen_cancelled(self.cancelled_gens, packet.ticket.request_gen) {
    self.stale_discarded_count = self.stale_discarded_count + 1
    return V4LoaderSettlement::DiscardedStaleReply(
      ticket=packet.ticket,
      reason="ticket generation \{packet.ticket.request_gen} was cancelled or superseded",
    )
  }
  match self.active_ticket {
    None => {
      self.stale_discarded_count = self.stale_discarded_count + 1
      return V4LoaderSettlement::DiscardedStaleReply(
        ticket=packet.ticket,
        reason="no active decode ticket",
      )
    }
    Some(cur) =>
      if !tickets_match_exact(cur, packet.ticket) {
        self.stale_discarded_count = self.stale_discarded_count + 1
        return V4LoaderSettlement::DiscardedStaleReply(
          ticket=packet.ticket,
          reason="reply ticket (rev=\{packet.ticket.scene_revision}, clip=\{packet.ticket.clip_id}, gen=\{packet.ticket.request_gen}) != active (rev=\{cur.scene_revision}, clip=\{cur.clip_id}, gen=\{cur.request_gen})",
        )
      }
  }
  if packet.arena_generation != arena.generation() {
    self.stale_discarded_count = self.stale_discarded_count + 1
    return V4LoaderSettlement::DiscardedStaleReply(
      ticket=packet.ticket,
      reason="arena generation mismatch (\{packet.arena_generation} != \{arena.generation()})",
    )
  }
  if !v4_staging_slice_fits(
      arena.capacity(),
      packet.layout.arena_offset,
      packet.layout.total_bytes,
      4,
    ) {
    let diag = classify_refusal(
      V4GlbError::StagingBoundsFailed("staged packet failed host slice bounds"),
    )
    self.last_refusal = Some(diag)
    return V4LoaderSettlement::RefusedPreservingActive(diag)
  }
  self.pending_activation = Some(packet)
  V4LoaderSettlement::StagedPendingActivation(packet.ticket)
}

///|
/// Settles a worker refusal for `ticket`, recording the structured diagnostic while
/// preserving the previous active asset and static checkpoint (`SWB4-046`, `SWB4-048`).
pub fn V4AssetLoaderSession::settle_worker_refusal(
  self : V4AssetLoaderSession,
  ticket : V4AssetTicket,
  refusal : V4RefusalDiagnostic,
) -> V4LoaderSettlement {
  if self.in_flight > 0 {
    self.in_flight = self.in_flight - 1
  }
  if is_gen_cancelled(self.cancelled_gens, ticket.request_gen) {
    self.stale_discarded_count = self.stale_discarded_count + 1
    return V4LoaderSettlement::DiscardedStaleReply(
      ticket~,
      reason="refusal for cancelled/superseded ticket gen \{ticket.request_gen}",
    )
  }
  match self.active_ticket {
    Some(cur) if tickets_match_exact(cur, ticket) => {
      self.last_refusal = Some(refusal)
      self.pending_activation = None
      V4LoaderSettlement::RefusedPreservingActive(refusal)
    }
    _ => {
      self.stale_discarded_count = self.stale_discarded_count + 1
      V4LoaderSettlement::DiscardedStaleReply(
        ticket~,
        reason="refusal does not match active ticket",
      )
    }
  }
}

///|
/// Atomically activates any validated staged packet at the next frame boundary (`SWB4-046`).
pub fn V4AssetLoaderSession::advance_frame_boundary(
  self : V4AssetLoaderSession,
) -> V4LoaderSettlement {
  self.frame_index = self.frame_index + 1
  match self.pending_activation {
    None => V4LoaderSettlement::NoPendingActivation(self.frame_index)
    Some(pkt) => {
      self.pending_activation = None
      match self.active_ticket {
        Some(cur) if tickets_match_exact(cur, pkt.ticket) &&
          !is_gen_cancelled(self.cancelled_gens, pkt.ticket.request_gen) => {
          self.active_asset = Some(pkt.asset)
          self.live_ticket = Some(pkt.ticket)
          self.last_refusal = None
          self.active_checkpoint = Some({
            scene_revision: pkt.ticket.scene_revision,
            clip_id: pkt.ticket.clip_id,
            artifact_digest: pkt.ticket.artifact_digest,
            node_count: pkt.asset.nodes.length(),
            triangle_count: pkt.asset.total_triangles,
            frame_index: self.frame_index,
            static_preview_label: "rev-\{pkt.ticket.scene_revision} / \{pkt.ticket.clip_id} (frame \{self.frame_index})",
          })
          V4LoaderSettlement::ActivatedAtFrameBoundary(
            ticket=pkt.ticket,
            frame_index=self.frame_index,
          )
        }
        _ => {
          self.stale_discarded_count = self.stale_discarded_count + 1
          V4LoaderSettlement::DiscardedStaleReply(
            ticket=pkt.ticket,
            reason="staged packet became stale before frame boundary",
          )
        }
      }
    }
  }
}

///|
/// Returns the currently live active asset (if any).
pub fn V4AssetLoaderSession::active_asset(
  self : V4AssetLoaderSession,
) -> V4NormalizedAsset? {
  self.active_asset
}

///|
/// Returns the currently live ticket (if any).
pub fn V4AssetLoaderSession::live_ticket(
  self : V4AssetLoaderSession,
) -> V4AssetTicket? {
  self.live_ticket
}

///|
/// Returns the last accepted static checkpoint (preserved across refusals).
pub fn V4AssetLoaderSession::active_checkpoint(
  self : V4AssetLoaderSession,
) -> V4StaticCheckpoint? {
  self.active_checkpoint
}

///|
/// Returns the most recent refusal diagnostic (if any).
pub fn V4AssetLoaderSession::last_refusal(
  self : V4AssetLoaderSession,
) -> V4RefusalDiagnostic? {
  self.last_refusal
}

///|
/// Returns the count of stale/cancelled worker replies cleanly discarded.
pub fn V4AssetLoaderSession::stale_discarded_count(
  self : V4AssetLoaderSession,
) -> Int {
  self.stale_discarded_count
}

///|
/// Returns current frame index.
pub fn V4AssetLoaderSession::frame_index(self : V4AssetLoaderSession) -> Int {
  self.frame_index
}

///|
/// Negative-control helper (`SWB4-046`): simulates a broken reducer mutant that
/// applies a stale worker reply directly onto `active_asset` without checking ticket identity.
pub fn V4AssetLoaderSession::settle_reply_stale_overwrite_mutant(
  self : V4AssetLoaderSession,
  packet : V4PreparedAssetPacket,
) -> Unit {
  self.active_asset = Some(packet.asset)
  self.live_ticket = Some(packet.ticket)
}

///|
/// Staging-control invariant checker (`SWB4-046`): detects any unintended mutation
/// of the active live asset after delivering a stale or cancelled worker reply.
pub fn audit_no_stale_active_mutation(
  expected_live_ticket : V4AssetTicket?,
  expected_live_digest : String?,
  session : V4AssetLoaderSession,
) -> Result[Unit, V4GlbError] {
  let actual_digest : String? = match session.active_asset() {
    Some(a) => Some(a.artifact_digest)
    None => None
  }
  if session.live_ticket() != expected_live_ticket ||
    actual_digest != expected_live_digest {
    return Err(
      V4GlbError::StaleTicket(
        "active asset was mutated by a stale or cancelled worker reply",
      ),
    )
  }
  Ok(())
}
