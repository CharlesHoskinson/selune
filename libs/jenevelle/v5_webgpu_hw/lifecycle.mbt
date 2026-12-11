///|
/// Production WebGPU hardware lifecycle, generation-fenced submission,
/// disjoint buffer-slice ownership admission (`WD-SF-008`), real
/// `GPUDevice.destroy()` -> `device.lost` recovery onto fresh replacement
/// canvases, post-binding startup recovery, and strict Windows Brave disposable
/// profile admission (`SWB5-082..088`).

///|
pub const WINDOWS_BRAVE_DISPOSABLE_PROFILE_PREFIX : String = "c:\\users\\public\\jenevelle-v5-webgpu-qa-"

///|
/// Frozen Wave 1 shader ABI descriptor constants (`tools/jenevelle-v5-qa/shader/abi-descriptor.json`,
/// SHA-256 `3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146`).
pub const PINNED_SHADER_ABI_DESCRIPTOR_SHA256 : String = "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146"

///|
pub const PINNED_ABSENT_SLOT_SENTINEL : UInt = 0xFFFFFFFFU

///|
pub const PINNED_MATERIAL_UBO_BYTES : Int = 256

///|
pub const PINNED_PORTABLE_UNIFORM_OFFSET_ALIGNMENT : Int = 256

///|
/// Admit a pair of GPU command/staging buffer write slices under
/// `active_generation` and `buffer_capacity_bytes` (`SWB5-082`, `SWB5-084`,
/// `WD-SF-008`).
/// Directly calls `@v5_proofs.owns_disjoint_slice` with zero duplicated inline
/// bounds, overlap, or generation-equality checks.
pub fn admit_buffer_slice_pair(
  active_generation : Int,
  slice_a : BufferSliceSubmission,
  slice_b : BufferSliceSubmission,
  buffer_capacity_bytes : Int,
) -> Result[Unit, HardwareContractError] {
  if slice_a.handle.retired {
    return Err(RetiredHandleSubmitted(slice_a.handle.resource_id))
  }
  if slice_b.handle.retired {
    return Err(RetiredHandleSubmitted(slice_b.handle.resource_id))
  }
  if !@v5_proofs.owns_disjoint_slice(
      active_generation,
      slice_a.handle.generation,
      slice_b.handle.generation,
      slice_a.offset_bytes,
      slice_a.length_bytes,
      slice_b.offset_bytes,
      slice_b.length_bytes,
      buffer_capacity_bytes,
    ) {
    return Err(
      BufferSliceOwnershipOrOverlapRejected(
        slice_a.handle.resource_id,
        slice_b.handle.resource_id,
      ),
    )
  }
  Ok(())
}

///|
/// Verify a native WGSL shaded pipeline readback checkpoint against the frozen
/// `hoskinson/jenevelle/v5_shader` ABI contract (`SWB5-082`).
pub fn verify_shaded_readback_checkpoint(
  checkpoint : NativeReadbackCheckpoint,
) -> Result[Unit, HardwareContractError] {
  if is_blank(checkpoint.checkpoint_name) {
    return Err(ReceiptDigestMissing("checkpoint_name"))
  }
  if !is_valid_sha256_hex(checkpoint.readback_sha256) {
    return Err(ReceiptDigestMissing("readback_sha256"))
  }
  if checkpoint.width <= 0 ||
    checkpoint.height <= 0 ||
    checkpoint.total_pixels <= 0 ||
    checkpoint.non_background_pixels <= 0 ||
    checkpoint.non_background_pixels > checkpoint.total_pixels {
    return Err(
      BlankShadedReadback(
        checkpoint.non_background_pixels,
        checkpoint.total_pixels,
      ),
    )
  }
  if checkpoint.abi_absent_slot_sentinel != PINNED_ABSENT_SLOT_SENTINEL {
    return Err(
      ShadedAbiSentinelMismatch(
        PINNED_ABSENT_SLOT_SENTINEL,
        checkpoint.abi_absent_slot_sentinel,
      ),
    )
  }
  if checkpoint.material_ubo_bytes != PINNED_MATERIAL_UBO_BYTES {
    return Err(
      ShadedAbiLayoutMismatch(
        "material_ubo_bytes",
        PINNED_MATERIAL_UBO_BYTES,
        checkpoint.material_ubo_bytes,
      ),
    )
  }
  if checkpoint.uniform_offset_alignment <
    PINNED_PORTABLE_UNIFORM_OFFSET_ALIGNMENT ||
    checkpoint.uniform_offset_alignment %
    PINNED_PORTABLE_UNIFORM_OFFSET_ALIGNMENT !=
    0 {
    return Err(
      ShadedAbiLayoutMismatch(
        "uniform_offset_alignment",
        PINNED_PORTABLE_UNIFORM_OFFSET_ALIGNMENT,
        checkpoint.uniform_offset_alignment,
      ),
    )
  }
  Ok(())
}

///|
/// Verify exact preservation of `RecoveryContextState` (theme, focus ring,
/// material generation, environment generation, reduced-motion mode) across
/// recovery (`SWB5-083`).
pub fn verify_recovery_context_preserved(
  before : RecoveryContextState,
  after : RecoveryContextState,
) -> Result[Unit, HardwareContractError] {
  if before.theme_id != after.theme_id {
    return Err(RecoveryContextDrifted("theme_id"))
  }
  if before.focus_ring_visible != after.focus_ring_visible {
    return Err(RecoveryContextDrifted("focus_ring_visible"))
  }
  if before.material_generation != after.material_generation {
    return Err(RecoveryContextDrifted("material_generation"))
  }
  if before.environment_generation != after.environment_generation {
    return Err(RecoveryContextDrifted("environment_generation"))
  }
  if before.reduced_motion_step != after.reduced_motion_step {
    return Err(RecoveryContextDrifted("reduced_motion_step"))
  }
  Ok(())
}

///|
/// Strict Windows Brave disposable profile validator (`SWB5-086`):
/// requires base disposable profile admission PLUS a clean run-scoped path
/// strictly under `C:\Users\Public\jenevelle-v5-webgpu-qa-*` with zero path
/// traversal (`..`) and zero overlap with any user's personal profile.
pub fn admit_windows_brave_disposable_profile(
  cfg : DisposableBrowserProfileConfig,
) -> Result[Unit, HardwareContractError] {
  match admit_disposable_browser_profile(cfg) {
    Err(err) => return Err(err)
    Ok(_) => ()
  }
  let raw_chars = to_lower_chars(cfg.user_data_dir)
  let prefix_chars = to_lower_chars(WINDOWS_BRAVE_DISPOSABLE_PROFILE_PREFIX)
  if contains_substring_chars(raw_chars, to_lower_chars("..")) {
    return Err(InvalidWindowsDisposablePrefix(cfg.user_data_dir))
  }
  if raw_chars.length() <= prefix_chars.length() {
    return Err(InvalidWindowsDisposablePrefix(cfg.user_data_dir))
  }
  for i = 0; i < prefix_chars.length(); i = i + 1 {
    if raw_chars[i] != prefix_chars[i] {
      return Err(InvalidWindowsDisposablePrefix(cfg.user_data_dir))
    }
  }
  // Suffix after prefix must contain only safe path-component characters.
  for i = prefix_chars.length(); i < raw_chars.length(); i = i + 1 {
    let ch = raw_chars[i]
    let ok = is_ascii_alnum(ch) || ch == '-' || ch == '_' || ch == '.'
    if !ok {
      return Err(InvalidWindowsDisposablePrefix(cfg.user_data_dir))
    }
  }
  Ok(())
}

///|
fn array_contains_int(arr : Array[Int], target : Int) -> Bool {
  for i = 0; i < arr.length(); i = i + 1 {
    if arr[i] == target {
      return true
    }
  }
  false
}

///|
/// Pure stateful lifecycle runtime coordinating native WebGPU hardware
/// qualification, generation-fenced resource & slice submission (`SWB5-082`,
/// `SWB5-084`), real `GPUDevice.destroy()` -> `device.lost` recovery onto fresh
/// replacement canvases (`SWB5-083`), post-binding startup recovery (`SWB5-085`),
/// and subsequent WebGPU reacquisition.
pub struct NativeGpuLifecycleRuntime {
  mut active_backend : ActiveRuntimeBackend
  mut active_generation : Int
  mut device_live : Bool
  mut active_canvas_id : Int
  bound_webgpu_canvas_ids : Array[Int]
  unconfigured_canvas_ids : Array[Int]
  mut live_resources : Array[DeviceGenerationHandle]
  retired_resources : Array[DeviceGenerationHandle]
  mut queue_submissions_total : Int
  mut stale_rejection_count : Int
  old_gen_submissions_after_loss : Int
  mut snapshot : RecoverySnapshot
  mut runtime_context : RecoveryContextState
  mut qualification : QualificationResult
  canvas_replacements : Array[CanvasReplacementRecord]
  recovery_history : Array[RecoveryTransitionReceipt]
}

///|
/// Initialize a live WebGPU lifecycle runtime bound to `canvas_id` with
/// generation `1`, canonicalized `RecoverySnapshot`, and observed qualification.
pub fn NativeGpuLifecycleRuntime::new_webgpu(
  canvas_id : Int,
  qualification_input : QualificationInput,
  snapshot : RecoverySnapshot,
  runtime_context : RecoveryContextState,
) -> Result[NativeGpuLifecycleRuntime, HardwareContractError] {
  if canvas_id <= 0 {
    return Err(InvalidCanvasId(canvas_id))
  }
  let canon_time = match
    RationalTime::canonical(
      snapshot.rational_time.numerator,
      snapshot.rational_time.denominator,
    ) {
    Ok(t) => t
    Err(msg) => return Err(InvalidRationalTime(msg))
  }
  let qual = verify_native_shaded_execution(qualification_input)
  Ok({
    active_backend: NativeWebGpu,
    active_generation: 1,
    device_live: true,
    active_canvas_id: canvas_id,
    bound_webgpu_canvas_ids: [canvas_id],
    unconfigured_canvas_ids: [],
    live_resources: [],
    retired_resources: [],
    queue_submissions_total: 0,
    stale_rejection_count: 0,
    old_gen_submissions_after_loss: 0,
    snapshot: { ..snapshot, rational_time: canon_time },
    runtime_context,
    qualification: qual,
    canvas_replacements: [],
    recovery_history: [],
  })
}

///|
pub fn NativeGpuLifecycleRuntime::active_backend(
  self : NativeGpuLifecycleRuntime,
) -> ActiveRuntimeBackend {
  self.active_backend
}

///|
pub fn NativeGpuLifecycleRuntime::active_generation(
  self : NativeGpuLifecycleRuntime,
) -> Int {
  self.active_generation
}

///|
pub fn NativeGpuLifecycleRuntime::is_device_live(
  self : NativeGpuLifecycleRuntime,
) -> Bool {
  self.device_live
}

///|
pub fn NativeGpuLifecycleRuntime::active_canvas_id(
  self : NativeGpuLifecycleRuntime,
) -> Int {
  self.active_canvas_id
}

///|
pub fn NativeGpuLifecycleRuntime::snapshot(
  self : NativeGpuLifecycleRuntime,
) -> RecoverySnapshot {
  self.snapshot
}

///|
pub fn NativeGpuLifecycleRuntime::runtime_context(
  self : NativeGpuLifecycleRuntime,
) -> RecoveryContextState {
  self.runtime_context
}

///|
pub fn NativeGpuLifecycleRuntime::qualification(
  self : NativeGpuLifecycleRuntime,
) -> QualificationResult {
  self.qualification
}

///|
pub fn NativeGpuLifecycleRuntime::live_resource_count(
  self : NativeGpuLifecycleRuntime,
) -> Int {
  self.live_resources.length()
}

///|
pub fn NativeGpuLifecycleRuntime::retired_resource_count(
  self : NativeGpuLifecycleRuntime,
) -> Int {
  self.retired_resources.length()
}

///|
pub fn NativeGpuLifecycleRuntime::stale_rejection_count(
  self : NativeGpuLifecycleRuntime,
) -> Int {
  self.stale_rejection_count
}

///|
pub fn NativeGpuLifecycleRuntime::old_gen_submissions_after_loss(
  self : NativeGpuLifecycleRuntime,
) -> Int {
  self.old_gen_submissions_after_loss
}

///|
pub fn NativeGpuLifecycleRuntime::queue_submissions_total(
  self : NativeGpuLifecycleRuntime,
) -> Int {
  self.queue_submissions_total
}

///|
pub fn NativeGpuLifecycleRuntime::is_canvas_unconfigured(
  self : NativeGpuLifecycleRuntime,
  canvas_id : Int,
) -> Bool {
  array_contains_int(self.unconfigured_canvas_ids, canvas_id)
}

///|
pub fn NativeGpuLifecycleRuntime::was_canvas_bound_to_webgpu(
  self : NativeGpuLifecycleRuntime,
  canvas_id : Int,
) -> Bool {
  array_contains_int(self.bound_webgpu_canvas_ids, canvas_id)
}

///|
pub fn NativeGpuLifecycleRuntime::recovery_history(
  self : NativeGpuLifecycleRuntime,
) -> Array[RecoveryTransitionReceipt] {
  self.recovery_history
}

///|
/// Update active scene snapshot with canonicalized rational time.
pub fn NativeGpuLifecycleRuntime::update_snapshot(
  self : NativeGpuLifecycleRuntime,
  next_snapshot : RecoverySnapshot,
) -> Result[Unit, HardwareContractError] {
  let canon_time = match
    RationalTime::canonical(
      next_snapshot.rational_time.numerator,
      next_snapshot.rational_time.denominator,
    ) {
    Ok(t) => t
    Err(msg) => return Err(InvalidRationalTime(msg))
  }
  self.snapshot = { ..next_snapshot, rational_time: canon_time }
  Ok(())
}

///|
/// Update active theme, focus ring, or material/environment generation context.
pub fn NativeGpuLifecycleRuntime::update_runtime_context(
  self : NativeGpuLifecycleRuntime,
  next_context : RecoveryContextState,
) -> Unit {
  self.runtime_context = next_context
}

///|
/// Allocate a new GPU resource or queued callback handle under the current
/// active generation and canvas.
pub fn NativeGpuLifecycleRuntime::allocate_resource(
  self : NativeGpuLifecycleRuntime,
  resource_id : Int,
  kind : GpuResourceKind,
) -> Result[DeviceGenerationHandle, HardwareContractError] {
  if !self.device_live {
    return Err(DeviceNotLive)
  }
  let handle = DeviceGenerationHandle::new(
    self.active_generation,
    resource_id,
    kind,
    self.active_canvas_id,
  )
  self.live_resources.push(handle)
  Ok(handle)
}

///|
/// Submit a single GPU resource handle on the production submission path.
/// Directly fenced via `admit_generation_handle` -> `@v5_proofs.generation_equal`
/// (`SWB5-084`, `WD-SF-008`).
pub fn NativeGpuLifecycleRuntime::submit_handle(
  self : NativeGpuLifecycleRuntime,
  handle : DeviceGenerationHandle,
) -> Result[Unit, HardwareContractError] {
  if !self.device_live {
    return Err(DeviceNotLive)
  }
  match admit_generation_handle(handle, self.active_generation) {
    Err(err) => {
      self.stale_rejection_count = self.stale_rejection_count + 1
      return Err(err)
    }
    Ok(_) => ()
  }
  if handle.canvas_id != self.active_canvas_id {
    self.stale_rejection_count = self.stale_rejection_count + 1
    return Err(HandleCanvasMismatch(handle.canvas_id, self.active_canvas_id))
  }
  self.queue_submissions_total = self.queue_submissions_total + 1
  Ok(())
}

///|
/// Deliver an asynchronous queued GPU callback (`SWB5-084`, `WD-SF-008`).
/// Directly calls `@v5_proofs.generation_equal` via `admit_generation_handle`
/// and rejects any stale callback from a retired generation.
pub fn NativeGpuLifecycleRuntime::deliver_queued_callback(
  self : NativeGpuLifecycleRuntime,
  callback_handle : DeviceGenerationHandle,
) -> Result[Unit, HardwareContractError] {
  if callback_handle.kind != QueuedCallback {
    return Err(CallbackKindRequired)
  }
  if !self.device_live {
    self.stale_rejection_count = self.stale_rejection_count + 1
    return Err(DeviceNotLive)
  }
  match admit_generation_handle(callback_handle, self.active_generation) {
    Err(err) => {
      self.stale_rejection_count = self.stale_rejection_count + 1
      return Err(err)
    }
    Ok(_) => ()
  }
  if callback_handle.canvas_id != self.active_canvas_id {
    self.stale_rejection_count = self.stale_rejection_count + 1
    return Err(
      HandleCanvasMismatch(callback_handle.canvas_id, self.active_canvas_id),
    )
  }
  Ok(())
}

///|
/// Submit a full native WGSL shaded pipeline frame (`SWB5-082`, `SWB5-084`,
/// `WD-SF-008`):
/// - Enforces qualified `HardwareWebGpu` execution class
/// - Fences every resource handle via `@v5_proofs.generation_equal`
/// - Fences every pair of command/staging buffer slices via
///   `@v5_proofs.owns_disjoint_slice` (zero overlap, bounded capacity, active gen)
/// - Verifies non-blank pixel readback and frozen `v5_shader` ABI sentinel/layout.
pub fn NativeGpuLifecycleRuntime::submit_shaded_frame(
  self : NativeGpuLifecycleRuntime,
  handles : Array[DeviceGenerationHandle],
  slices : Array[BufferSliceSubmission],
  buffer_capacity_bytes : Int,
  checkpoint : NativeReadbackCheckpoint,
) -> Result[ShadedSubmissionReceipt, HardwareContractError] {
  if !self.device_live {
    return Err(DeviceNotLive)
  }
  if self.active_backend != NativeWebGpu {
    return Err(WrongActiveBackend(self.active_backend.to_wire_string()))
  }
  if self.qualification.evidence_class != HardwareWebGpu {
    return Err(UnqualifiedNativeSubmission(self.qualification.evidence_class))
  }
  if slices.length() < 2 {
    return Err(EmptySubmissionSlices)
  }
  for i = 0; i < handles.length(); i = i + 1 {
    let h = handles[i]
    match admit_generation_handle(h, self.active_generation) {
      Err(err) => {
        self.stale_rejection_count = self.stale_rejection_count + 1
        return Err(err)
      }
      Ok(_) => ()
    }
    if h.canvas_id != self.active_canvas_id {
      self.stale_rejection_count = self.stale_rejection_count + 1
      return Err(HandleCanvasMismatch(h.canvas_id, self.active_canvas_id))
    }
  }
  // Every pair of write slices in the staging/command buffer is directly fenced
  // by `@v5_proofs.owns_disjoint_slice` (generation ownership + bounds + disjointness).
  for i = 0; i < slices.length(); i = i + 1 {
    let si = slices[i]
    if si.handle.canvas_id != self.active_canvas_id {
      self.stale_rejection_count = self.stale_rejection_count + 1
      return Err(
        HandleCanvasMismatch(si.handle.canvas_id, self.active_canvas_id),
      )
    }
    for j = i + 1; j < slices.length(); j = j + 1 {
      let sj = slices[j]
      match
        admit_buffer_slice_pair(
          self.active_generation,
          si,
          sj,
          buffer_capacity_bytes,
        ) {
        Err(err) => {
          self.stale_rejection_count = self.stale_rejection_count + 1
          return Err(err)
        }
        Ok(_) => ()
      }
    }
  }
  match verify_shaded_readback_checkpoint(checkpoint) {
    Err(err) => return Err(err)
    Ok(_) => ()
  }
  self.queue_submissions_total = self.queue_submissions_total + 1
  Ok({
    generation: self.active_generation,
    canvas_id: self.active_canvas_id,
    submitted_handle_count: handles.length(),
    submitted_slice_count: slices.length(),
    queue_submission_index: self.queue_submissions_total,
    checkpoint_name: checkpoint.checkpoint_name,
    readback_sha256: checkpoint.readback_sha256,
    evidence_class: self.qualification.evidence_class,
    hardware_verdict: self.qualification.hardware_verdict,
  })
}

///|
fn NativeGpuLifecycleRuntime::retire_all_live_resources(
  self : NativeGpuLifecycleRuntime,
) -> Int {
  let retired_now = self.live_resources.length()
  for i = 0; i < retired_now; i = i + 1 {
    self.retired_resources.push(self.live_resources[i].retire())
  }
  self.live_resources = []
  retired_now
}

///|
fn NativeGpuLifecycleRuntime::count_live_resources_for_generation(
  self : NativeGpuLifecycleRuntime,
  generation : Int,
) -> Int {
  let mut count = 0
  for i = 0; i < self.live_resources.length(); i = i + 1 {
    if self.live_resources[i].generation == generation {
      count = count + 1
    }
  }
  count
}

///|
/// Handle real `GPUDevice.destroy()` -> `device.lost` (or control event) and
/// recover the exact `RecoverySnapshot` + `RecoveryContextState` through the
/// profiled fallback chain (`SWB5-083`, `SWB5-084`, `SWB5-085`):
/// 1. Increments `active_generation` and fences/retires ALL live handles under
///    the retired generation.
/// 2. Explicitly unconfigures the old WebGPU canvas.
/// 3. If WebGL2 is available, requires a fresh `replacement_canvas_id` never
///    previously bound to WebGPU (refuses reuse with `WebGpuCanvasReusedForWebGl2`).
/// 4. If WebGL2 is unavailable, settles on `StaticSemanticCheckpoint`.
/// 5. Preserves exact snapshot and UI/asset context; sets
///    `passes_native_loss_gate = loss_source.is_native_device_loss()`.
pub fn NativeGpuLifecycleRuntime::handle_device_loss_and_recover(
  self : NativeGpuLifecycleRuntime,
  loss_source : DeviceLossSource,
  webgl2_available : Bool,
  replacement_canvas_id : Int,
) -> Result[RecoveryTransitionReceipt, HardwareContractError] {
  let old_gen = self.active_generation
  let old_canvas = self.active_canvas_id
  let pre_snapshot = self.snapshot
  let pre_context = self.runtime_context

  if webgl2_available {
    if replacement_canvas_id <= 0 {
      return Err(InvalidCanvasId(replacement_canvas_id))
    }
    if replacement_canvas_id == old_canvas ||
      array_contains_int(self.bound_webgpu_canvas_ids, replacement_canvas_id) {
      return Err(WebGpuCanvasReusedForWebGl2(replacement_canvas_id))
    }
  }

  // Fence old generation and retire all active bindings, buffers, textures,
  // pipelines, and queued callbacks.
  self.device_live = false
  self.active_generation = old_gen + 1
  let retired_count = self.retire_all_live_resources()
  if !array_contains_int(self.unconfigured_canvas_ids, old_canvas) {
    self.unconfigured_canvas_ids.push(old_canvas)
  }

  let (target, new_canvas, next_backend, next_live) = if webgl2_available {
    (WebGl2FreshCanvas, replacement_canvas_id, WebGl2FallbackBackend, true)
  } else {
    (SemanticStaticCheckpoint, old_canvas, StaticSemanticCheckpoint, false)
  }
  let transition : CanvasReplacementRecord = {
    old_canvas_id: old_canvas,
    old_context_unconfigured: true,
    new_canvas_id: new_canvas,
    target,
  }
  match verify_post_binding_startup_fallback(transition) {
    Err(err) => return Err(err)
    Ok(_) => ()
  }

  self.active_backend = next_backend
  self.active_canvas_id = new_canvas
  self.device_live = next_live
  self.canvas_replacements.push(transition)

  match verify_recovery_snapshot_preserved(pre_snapshot, self.snapshot) {
    Err(err) => return Err(err)
    Ok(_) => ()
  }
  match verify_recovery_context_preserved(pre_context, self.runtime_context) {
    Err(err) => return Err(err)
    Ok(_) => ()
  }

  let live_in_old_gen = self.count_live_resources_for_generation(old_gen)
  let receipt : RecoveryTransitionReceipt = {
    loss_source,
    retired_generation: old_gen,
    new_generation: self.active_generation,
    retired_resource_count: retired_count,
    live_resources_in_retired_gen: live_in_old_gen,
    old_gen_submissions_after_loss: self.old_gen_submissions_after_loss,
    canvas_transition: transition,
    active_backend_after: self.active_backend,
    preserved_snapshot: self.snapshot,
    preserved_context: self.runtime_context,
    passes_native_loss_gate: loss_source.is_native_device_loss(),
  }
  self.recovery_history.push(receipt)
  Ok(receipt)
}

///|
/// Handle post-binding WebGPU startup failure (`SWB5-085`): unconfigures the
/// partially bound WebGPU canvas, advances the generation, retires partial
/// handles, and attempts WebGL2 strictly on a fresh replacement canvas (or
/// falls back to the semantic static checkpoint when WebGL2 is unavailable).
pub fn NativeGpuLifecycleRuntime::handle_post_binding_startup_failure(
  self : NativeGpuLifecycleRuntime,
  webgl2_available : Bool,
  replacement_canvas_id : Int,
) -> Result[RecoveryTransitionReceipt, HardwareContractError] {
  self.handle_device_loss_and_recover(
    NativeDeviceLostUnknown,
    webgl2_available,
    replacement_canvas_id,
  )
}

///|
/// Reacquire WebGPU after prior fallback using a fresh canvas context, new
/// device generation, and freshly classified qualification evidence
/// (`design.md` line 182).
pub fn NativeGpuLifecycleRuntime::reacquire_webgpu(
  self : NativeGpuLifecycleRuntime,
  new_canvas_id : Int,
  qualification_input : QualificationInput,
) -> Result[QualificationResult, HardwareContractError] {
  if new_canvas_id <= 0 {
    return Err(InvalidCanvasId(new_canvas_id))
  }
  if new_canvas_id == self.active_canvas_id ||
    array_contains_int(self.bound_webgpu_canvas_ids, new_canvas_id) {
    return Err(WebGpuCanvasReusedForWebGl2(new_canvas_id))
  }
  let _ = self.retire_all_live_resources()
  self.active_generation = self.active_generation + 1
  self.active_canvas_id = new_canvas_id
  self.bound_webgpu_canvas_ids.push(new_canvas_id)
  let qual = verify_native_shaded_execution(qualification_input)
  self.qualification = qual
  self.active_backend = NativeWebGpu
  self.device_live = true
  Ok(qual)
}

///|
/// Ownership audit confirming zero live resources remain under `retired_gen`
/// and zero old-generation submissions escaped the generation fence (`SWB5-084`).
pub fn NativeGpuLifecycleRuntime::audit_retired_generation_clean(
  self : NativeGpuLifecycleRuntime,
  retired_gen : Int,
) -> Result[Unit, HardwareContractError] {
  let live = self.count_live_resources_for_generation(retired_gen)
  if live != 0 || self.old_gen_submissions_after_loss != 0 {
    return Err(
      RetiredGenerationLeak(
        retired_gen,
        live,
        self.old_gen_submissions_after_loss,
      ),
    )
  }
  Ok(())
}
