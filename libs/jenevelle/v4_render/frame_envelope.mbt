///|
/// Atomic frame upload envelope (`SWB4-023`) and hidden GPU resource generation
/// enforcement (`SWB4-040`). Reuses v3 `@webgl2.WebGL2Port` / `GpuHandle` checks.

///|
#derive(Eq, Debug)
pub(all) struct BufferSpan {
  dest_buffer_id : Int
  handle_gen : Int
  arena_offset : Int
  byte_len : Int
  align : Int
  dest_offset : Int
}

///|
#derive(Eq, Debug)
pub(all) struct DrawCommand {
  pipeline_id : Int
  vertex_buffer_id : Int
  index_buffer_id : Int
  handle_gen : Int
  element_count : Int
  instance_count : Int
}

///|
#derive(Eq, Debug)
pub(all) struct FrameEnvelope {
  scene_revision : Int
  frame_index : Int
  renderer_gen : Int
  arena_gen : Int
  view_gen : Int
  spans : Array[BufferSpan]
  draw_cmds : Array[DrawCommand]
}

///|
#derive(Eq, Debug)
pub(all) struct HostUploadBatch {
  scene_revision : Int
  frame_index : Int
  renderer_gen : Int
  arena_gen : Int
  view_gen : Int
  writes : Array[BufferSpan]
  draw_cmds : Array[DrawCommand]
}

///|
/// Separate counters for host boundary crossings vs individual `writeBuffer`
/// destination writes (`SWB4-023`, Phase 0 decision contract).
#derive(Eq, Debug)
pub(all) struct UploadInstrumentation {
  mut frames_submitted : Int
  mut host_boundary_crossings : Int
  mut destination_writes : Int
  mut draws_executed : Int
  mut batches_refused : Int
  mut stale_handle_refusals : Int
  mut device_mutations : Int
}

///|
pub fn UploadInstrumentation::empty() -> UploadInstrumentation {
  {
    frames_submitted: 0,
    host_boundary_crossings: 0,
    destination_writes: 0,
    draws_executed: 0,
    batches_refused: 0,
    stale_handle_refusals: 0,
    device_mutations: 0,
  }
}

///|
/// Exported pure predicate (for N04 formal alignment, `SWB4-040`):
/// Admits a GPU resource handle / command batch only when device is live,
/// envelope validation succeeded, and `handle_gen == active_gen`.
/// Delegates to dual-prelude proved `@v4_proofs.v4_handle_generation_admit`.
pub fn check_handle_generation_admit(
  active_gen : Int,
  handle_gen : Int,
  device_live : Bool,
  envelope_ok : Bool,
) -> Bool {
  if active_gen < 0 ||
    active_gen > 1000000 ||
    handle_gen < 0 ||
    handle_gen > 1000000 {
    return false
  }
  @v4_proofs.v4_handle_generation_admit(
    active_gen,
    handle_gen,
    if device_live { 1 } else { 0 },
    if envelope_ok { 1 } else { 0 },
  )
}

///|
/// Verifies that the instrumented bridge stays within the 1-host-crossing-per-frame
/// bound (`SWB4-023`). Catches per-object upload dispatch mutants!
pub fn check_single_host_batch_bound(
  stats : UploadInstrumentation,
) -> Result[Unit, RenderError] {
  if stats.host_boundary_crossings > stats.frames_submitted {
    Err(
      HostCrossingBoundExceeded(
        crossings=stats.host_boundary_crossings,
        frames=stats.frames_submitted,
      ),
    )
  } else {
    Ok(())
  }
}

///|
/// Atomically validates an entire `FrameEnvelope` BEFORE any GPU upload or draw
/// command is dispatched (`SWB4-022`, `SWB4-023`, `SWB4-040`).
pub fn validate_frame_envelope(
  envelope : FrameEnvelope,
  active_renderer_gen : Int,
  active_arena_gen : Int,
  active_view_gen : Int,
  arena_capacity : Int,
  device_live : Bool,
  max_spans? : Int = V4_MAX_SPANS_PER_FRAME,
  max_draws? : Int = V4_MAX_DRAWS_PER_FRAME,
) -> Result[HostUploadBatch, RenderError] {
  if !device_live {
    return Err(DeviceNotLive)
  }
  if !check_handle_generation_admit(
      active_renderer_gen,
      envelope.renderer_gen,
      device_live,
      true,
    ) {
    return Err(
      StaleRendererGeneration(
        expected=active_renderer_gen,
        actual=envelope.renderer_gen,
      ),
    )
  }
  if envelope.arena_gen != active_arena_gen {
    return Err(
      StaleArenaGeneration(
        expected=active_arena_gen,
        actual=envelope.arena_gen,
      ),
    )
  }
  if envelope.view_gen != active_view_gen {
    return Err(
      StaleViewGeneration(expected=active_view_gen, actual=envelope.view_gen),
    )
  }
  if envelope.spans.length() > max_spans {
    return Err(
      EnvelopeLimitExceeded(
        kind="spans",
        count=envelope.spans.length(),
        limit=max_spans,
      ),
    )
  }
  if envelope.draw_cmds.length() > max_draws {
    return Err(
      EnvelopeLimitExceeded(
        kind="draw_cmds",
        count=envelope.draw_cmds.length(),
        limit=max_draws,
      ),
    )
  }
  for i = 0; i < envelope.spans.length(); i = i + 1 {
    let sp = envelope.spans[i]
    if !check_handle_generation_admit(
        active_renderer_gen,
        sp.handle_gen,
        device_live,
        true,
      ) {
      return Err(
        StaleRendererGeneration(
          expected=active_renderer_gen,
          actual=sp.handle_gen,
        ),
      )
    }
    if sp.align < 1 || sp.align > 65536 || sp.arena_offset % sp.align != 0 {
      return Err(SliceMisaligned(offset=sp.arena_offset, align=sp.align))
    }
    if !check_slice_bounds_aligned(
        arena_capacity,
        sp.arena_offset,
        sp.byte_len,
        sp.align,
      ) {
      return Err(
        SliceOutOfBounds(
          offset=sp.arena_offset,
          byte_len=sp.byte_len,
          capacity=arena_capacity,
        ),
      )
    }
    if sp.dest_offset < 0 || sp.dest_offset % sp.align != 0 {
      return Err(SliceMisaligned(offset=sp.dest_offset, align=sp.align))
    }
  }
  for i = 0; i < envelope.draw_cmds.length(); i = i + 1 {
    let cmd = envelope.draw_cmds[i]
    if !check_handle_generation_admit(
        active_renderer_gen,
        cmd.handle_gen,
        device_live,
        true,
      ) {
      return Err(
        StaleRendererGeneration(
          expected=active_renderer_gen,
          actual=cmd.handle_gen,
        ),
      )
    }
    if cmd.element_count <= 0 || cmd.instance_count <= 0 {
      return Err(
        InvalidDrawCommand("element_count and instance_count must be positive"),
      )
    }
  }
  Ok({
    scene_revision: envelope.scene_revision,
    frame_index: envelope.frame_index,
    renderer_gen: envelope.renderer_gen,
    arena_gen: envelope.arena_gen,
    view_gen: envelope.view_gen,
    writes: envelope.spans,
    draw_cmds: envelope.draw_cmds,
  })
}

///|
/// Instrumented single-envelope frame bridge (`SWB4-023`, `SWB4-040`).
/// Emits ONE host upload batch per uploaded frame carrying all destination writes.
pub struct RenderBridge {
  mut active_renderer_gen : Int
  mut device_live : Bool
  stats : UploadInstrumentation
  submitted_batches : Array[HostUploadBatch]
}

///|
pub fn RenderBridge::new(initial_renderer_gen? : Int = 1) -> RenderBridge {
  {
    active_renderer_gen: initial_renderer_gen,
    device_live: true,
    stats: UploadInstrumentation::empty(),
    submitted_batches: [],
  }
}

///|
pub fn RenderBridge::active_renderer_gen(self : RenderBridge) -> Int {
  self.active_renderer_gen
}

///|
pub fn RenderBridge::is_device_live(self : RenderBridge) -> Bool {
  self.device_live
}

///|
pub fn RenderBridge::stats(self : RenderBridge) -> UploadInstrumentation {
  self.stats
}

///|
pub fn RenderBridge::submitted_batches(
  self : RenderBridge,
) -> Array[HostUploadBatch] {
  self.submitted_batches
}

///|
/// Retires all current GPU handles on context loss by advancing `active_renderer_gen`.
pub fn RenderBridge::retire_on_context_loss(self : RenderBridge) -> Int {
  self.device_live = false
  self.active_renderer_gen = self.active_renderer_gen + 1
  self.active_renderer_gen
}

///|
/// Restores a live device on a fresh `active_renderer_gen` (guaranteeing pre-loss
/// handles cannot mutate the replacement context).
pub fn RenderBridge::restore_device(self : RenderBridge) -> Int {
  self.active_renderer_gen = self.active_renderer_gen + 1
  self.device_live = true
  self.active_renderer_gen
}

///|
/// Validates and dispatches one atomic `FrameEnvelope` across ONE host boundary crossing.
pub fn RenderBridge::submit_frame(
  self : RenderBridge,
  envelope : FrameEnvelope,
  arena : FencedStagingArena,
) -> Result[HostUploadBatch, RenderError] {
  match
    validate_frame_envelope(
      envelope,
      self.active_renderer_gen,
      arena.arena_gen(),
      arena.view_gen(),
      arena.capacity(),
      self.device_live,
    ) {
    Err(err) => {
      self.stats.batches_refused = self.stats.batches_refused + 1
      match err {
        StaleRendererGeneration(_) =>
          self.stats.stale_handle_refusals = self.stats.stale_handle_refusals + 1
        _ => ()
      }
      Err(err)
    }
    Ok(batch) => {
      // Exactly ONE host boundary crossing carries all declared destination writes.
      self.stats.frames_submitted = self.stats.frames_submitted + 1
      self.stats.host_boundary_crossings = self.stats.host_boundary_crossings + 1
      self.stats.destination_writes = self.stats.destination_writes +
        batch.writes.length()
      self.stats.draws_executed = self.stats.draws_executed +
        batch.draw_cmds.length()
      self.stats.device_mutations = self.stats.device_mutations + 1
      self.submitted_batches.push(batch)
      Ok(batch)
    }
  }
}

///|
/// Negative-control mutant (`SWB4-023`): dispatches one host crossing per span
/// (per-object upload anti-pattern). `check_single_host_batch_bound` MUST reject it.
pub fn RenderBridge::submit_frame_per_object_mutant(
  self : RenderBridge,
  envelope : FrameEnvelope,
  arena : FencedStagingArena,
) -> Result[HostUploadBatch, RenderError] {
  match
    validate_frame_envelope(
      envelope,
      self.active_renderer_gen,
      arena.arena_gen(),
      arena.view_gen(),
      arena.capacity(),
      self.device_live,
    ) {
    Err(err) => {
      self.stats.batches_refused = self.stats.batches_refused + 1
      Err(err)
    }
    Ok(batch) => {
      self.stats.frames_submitted = self.stats.frames_submitted + 1
      // Mutant bug: crosses the host boundary once per destination write!
      let crossings = if batch.writes.length() > 0 {
        batch.writes.length()
      } else {
        1
      }
      self.stats.host_boundary_crossings = self.stats.host_boundary_crossings +
        crossings
      self.stats.destination_writes = self.stats.destination_writes +
        batch.writes.length()
      self.stats.draws_executed = self.stats.draws_executed +
        batch.draw_cmds.length()
      self.stats.device_mutations = self.stats.device_mutations + crossings
      self.submitted_batches.push(batch)
      Ok(batch)
    }
  }
}

///|
/// Submits an admitted batch to a frozen v3 `@webgl2.WebGL2Port` fallback backend
/// (`SWB4-025`, `SWB4-040`), refusing stale `GpuHandle.ctx_gen` before any mutation.
pub fn[P : @webgl2.WebGL2Port] submit_webgl2_draw_checked(
  port : P,
  program : @webgl2.GpuHandle,
  vao : @webgl2.GpuHandle,
  vertex_count : Int,
  instance_count : Int,
) -> Result[Unit, RenderError] {
  let active_gen = port.context_generation()
  let live = !port.is_context_lost()
  if !live {
    return Err(DeviceNotLive)
  }
  if !check_handle_generation_admit(active_gen, program.ctx_gen, live, true) {
    return Err(
      StaleRendererGeneration(expected=active_gen, actual=program.ctx_gen),
    )
  }
  if !check_handle_generation_admit(active_gen, vao.ctx_gen, live, true) {
    return Err(StaleRendererGeneration(expected=active_gen, actual=vao.ctx_gen))
  }
  match
    port.draw_arrays_instanced(
      vao,
      program,
      @webgl2.GL_TRIANGLES,
      0,
      vertex_count,
      instance_count,
    ) {
    Ok(_) => Ok(())
    Err(e) => Err(WebGL2Error(e))
  }
}
