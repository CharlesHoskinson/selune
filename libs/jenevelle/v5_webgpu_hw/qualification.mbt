///|
/// Pure hardware evidence classification, verbatim browser `adapter.info`
/// preservation (`SPEC-R1-C01`), generation handle fencing, recovery snapshot
/// verification, startup canvas-replacement enforcement, and disposable browser
/// profile admission (`SWB5-081..088`, `SWB5-104`).

///|
fn is_ascii_whitespace(ch : Char) -> Bool {
  ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r'
}

///|
fn is_blank(s : String) -> Bool {
  for ch in s {
    if !is_ascii_whitespace(ch) {
      return false
    }
  }
  true
}

///|
fn ascii_lower_char(ch : Char) -> Char {
  let code = ch.to_int()
  if code >= 'A'.to_int() && code <= 'Z'.to_int() {
    Int::unsafe_to_char(code + 32)
  } else {
    ch
  }
}

///|
fn is_ascii_alnum(ch : Char) -> Bool {
  let code = ch.to_int()
  (code >= 'a'.to_int() && code <= 'z'.to_int()) ||
  (code >= 'A'.to_int() && code <= 'Z'.to_int()) ||
  (code >= '0'.to_int() && code <= '9'.to_int())
}

///|
fn to_lower_chars(s : String) -> Array[Char] {
  let out : Array[Char] = []
  for ch in s {
    out.push(ascii_lower_char(ch))
  }
  out
}

///|
fn contains_substring_chars(
  haystack : Array[Char],
  needle : Array[Char],
) -> Bool {
  let hlen = haystack.length()
  let nlen = needle.length()
  if nlen == 0 {
    return true
  }
  if nlen > hlen {
    return false
  }
  for i = 0; i <= hlen - nlen; i = i + 1 {
    let mut matched = true
    for j = 0; j < nlen; j = j + 1 {
      if haystack[i + j] != needle[j] {
        matched = false
        break
      }
    }
    if matched {
      return true
    }
  }
  false
}

///|
fn contains_word_chars(haystack : Array[Char], needle : Array[Char]) -> Bool {
  let hlen = haystack.length()
  let nlen = needle.length()
  if nlen == 0 || nlen > hlen {
    return false
  }
  for i = 0; i <= hlen - nlen; i = i + 1 {
    let mut matched = true
    for j = 0; j < nlen; j = j + 1 {
      if haystack[i + j] != needle[j] {
        matched = false
        break
      }
    }
    if matched {
      let left_ok = i == 0 || !is_ascii_alnum(haystack[i - 1])
      let right_ok = i + nlen == hlen || !is_ascii_alnum(haystack[i + nlen])
      if left_ok && right_ok {
        return true
      }
    }
  }
  false
}

///|
fn is_valid_sha256_hex(hex : String) -> Bool {
  let mut count = 0
  for ch in hex {
    let code = ch.to_int()
    let is_hex = (code >= '0'.to_int() && code <= '9'.to_int()) ||
      (code >= 'a'.to_int() && code <= 'f'.to_int())
    if !is_hex {
      return false
    }
    count = count + 1
  }
  count == 64
}

///|
/// Detect known software WebGPU / rasterizer signatures (case-insensitive)
/// including `SwiftShader`, `llvmpipe`, `lavapipe`, `softpipe`, `WARP`,
/// `Microsoft Basic Render`, `swrast`, and generic software renderer tags.
pub fn detect_software_renderer_token(text : String) -> String? {
  if is_blank(text) {
    return None
  }
  let hay = to_lower_chars(text)
  let substring_tokens : Array[String] = [
    "swiftshader", "llvmpipe", "lavapipe", "softpipe", "microsoft basic render",
    "basic render driver", "swrast", "software rasterizer", "software renderer",
  ]
  for i = 0; i < substring_tokens.length(); i = i + 1 {
    let tok = substring_tokens[i]
    if contains_substring_chars(hay, to_lower_chars(tok)) {
      return Some(tok)
    }
  }
  if contains_word_chars(hay, to_lower_chars("warp")) {
    return Some("warp")
  }
  None
}

///|
/// Inspect all 4 verbatim browser `adapter.info` fields for known software
/// renderers without mutating or normalizing any field.
pub fn detect_software_renderer_in_adapter(
  adapter : AdapterObservation,
) -> String? {
  let fields : Array[String] = [
    adapter.vendor,
    adapter.architecture,
    adapter.device,
    adapter.description,
  ]
  for i = 0; i < fields.length(); i = i + 1 {
    match detect_software_renderer_token(fields[i]) {
      Some(tok) => return Some(tok)
      None => ()
    }
  }
  None
}

///|
/// Inspect the separate host/provider graphics corroboration record for known
/// software renderers.
pub fn detect_software_renderer_in_graphics(
  graphics : HostGraphicsRecord,
) -> String? {
  let fields : Array[String] = [
    graphics.gpu_model,
    graphics.driver,
    graphics.graphics_backend,
  ]
  for i = 0; i < fields.length(); i = i + 1 {
    match detect_software_renderer_token(fields[i]) {
      Some(tok) => return Some(tok)
      None => ()
    }
  }
  None
}

///|
fn make_result(
  evidence_class : HardwareEvidenceClass,
  primary_reason : QualificationReason,
  failed_conditions : Array[QualificationReason],
  input : QualificationInput,
  corroborated_graphics : HostGraphicsRecord?,
) -> QualificationResult {
  {
    evidence_class,
    hardware_verdict: evidence_class.native_hardware_verdict(),
    primary_reason,
    failed_conditions,
    observed_adapter: input.adapter,
    corroborated_graphics,
  }
}

///|
/// Pure hardware evidence classifier enforcing all 4 normative conditions
/// (`SWB5-081`, `SWB5-088`, `SWB5-104`, `SPEC-R1-C01`):
///
/// 1. Non-null adapter AND observed `is_fallback_adapter == Some(false)`
///    (missing fallback observation is missing evidence; `Some(true)` is software).
/// 2. Nonempty browser `adapter.info.vendor` AND `adapter.info.architecture`
///    (empty `device` and `description` are valid and preserved verbatim).
/// 3. Real `GPUDevice` with successful native WGSL submissions and readbacks.
/// 4. Trusted host or provider `HostGraphicsRecord` tied to the same execution
///    corroborating nonempty GPU model, driver, and graphics backend.
///
/// Known software renderers (`SwiftShader`, `llvmpipe`, `WARP`, etc.) are always
/// classified as `SoftwareWebGpu` even when `isFallbackAdapter == false` and
/// WGSL submissions/readbacks succeed.
pub fn classify_hardware_evidence(
  input : QualificationInput,
) -> QualificationResult {
  // Forced WebGL2 mode settles from live WebGL2 pixels and never earns native hardware pass.
  if input.requested_mode == ForcedWebGl2Mode {
    if input.webgl2.context_acquired && input.webgl2.live_pixels_verified {
      return make_result(
        WebGl2Fallback,
        LiveWebGl2FallbackObserved,
        [],
        input,
        input.host_graphics,
      )
    }
    return make_result(
      InconclusiveUnknown,
      ForcedWebGl2MissingLivePixels,
      [ForcedWebGl2MissingLivePixels],
      input,
      input.host_graphics,
    )
  }

  // Known software renderer check takes precedence over `isFallbackAdapter == false`
  // and over usable WebGPU pixels.
  if input.adapter.adapter_present {
    match detect_software_renderer_in_adapter(input.adapter) {
      Some(tok) => {
        let reason = SoftwareRendererObserved(tok)
        return make_result(
          SoftwareWebGpu,
          reason,
          [reason],
          input,
          input.host_graphics,
        )
      }
      None => ()
    }
    match input.host_graphics {
      Some(rec) =>
        match detect_software_renderer_in_graphics(rec) {
          Some(tok) => {
            let reason = SoftwareRendererObserved(tok)
            return make_result(
              SoftwareWebGpu,
              reason,
              [reason],
              input,
              input.host_graphics,
            )
          }
          None => ()
        }
      None => ()
    }
    match input.adapter.is_fallback_adapter {
      Some(true) =>
        return make_result(
          SoftwareWebGpu,
          FallbackAdapterFlagSet,
          [FallbackAdapterFlagSet],
          input,
          input.host_graphics,
        )
      _ => ()
    }
  }

  // Live WebGL2 fallback when WebGPU is absent or did not execute on a real GPUDevice.
  let webgpu_not_executed = !input.adapter.has_gpu_api ||
    !input.adapter.adapter_present ||
    (
      !input.wgsl_execution.real_gpu_device &&
      input.wgsl_execution.wgsl_submissions_succeeded == 0
    )
  if webgpu_not_executed &&
    input.webgl2.context_acquired &&
    input.webgl2.live_pixels_verified {
    return make_result(
      WebGl2Fallback,
      LiveWebGl2FallbackObserved,
      [],
      input,
      input.host_graphics,
    )
  }

  // Explicit WebGPU unavailability without live WebGL2.
  if !input.adapter.has_gpu_api ||
    !input.adapter.adapter_present ||
    input.webgpu_explicitly_unsupported {
    return make_result(
      Unsupported,
      WebGpuApiOrAdapterUnavailable,
      [WebGpuApiOrAdapterUnavailable],
      input,
      input.host_graphics,
    )
  }

  // Evaluate all 4 strict conditions for `HardwareWebGpu`.
  let failures : Array[QualificationReason] = []

  // Condition 1: observed `isFallbackAdapter == false` (missing is inconclusive).
  match input.adapter.is_fallback_adapter {
    Some(false) => ()
    Some(true) => failures.push(FallbackAdapterFlagSet)
    None => failures.push(MissingFallbackObservation)
  }

  // Condition 2: nonempty `vendor` and `architecture`.
  // Per SPEC-R1-C01, empty `device` and `description` are explicitly valid.
  if is_blank(input.adapter.vendor) {
    failures.push(EmptyAdapterVendor)
  }
  if is_blank(input.adapter.architecture) {
    failures.push(EmptyAdapterArchitecture)
  }

  // Condition 3: real GPUDevice with successful native WGSL submissions and readbacks.
  if !input.wgsl_execution.real_gpu_device {
    failures.push(MissingRealGpuDevice)
  }
  if input.wgsl_execution.wgsl_submissions_succeeded <= 0 {
    failures.push(NoNativeWgslSubmissions)
  }
  if input.wgsl_execution.readbacks_succeeded <= 0 {
    failures.push(NoNativeReadbacks)
  }

  // Condition 4: trusted host/provider graphics record tied to the same execution.
  let mut trusted_record : HostGraphicsRecord? = None
  match input.host_graphics {
    None => failures.push(MissingHostGraphicsRecord)
    Some(rec) => {
      let mut rec_ok = true
      if !rec.source.is_trusted_corroboration() {
        failures.push(UncorroboratedGraphicsSource)
        rec_ok = false
      }
      if is_blank(input.execution_id) ||
        is_blank(rec.execution_id) ||
        rec.execution_id != input.execution_id {
        failures.push(ExecutionIdentityMismatch)
        rec_ok = false
      }
      if is_blank(rec.gpu_model) {
        failures.push(IncompleteHostGraphicsRecord("gpu_model"))
        rec_ok = false
      }
      if is_blank(rec.driver) {
        failures.push(IncompleteHostGraphicsRecord("driver"))
        rec_ok = false
      }
      if is_blank(rec.graphics_backend) {
        failures.push(IncompleteHostGraphicsRecord("graphics_backend"))
        rec_ok = false
      }
      if rec_ok {
        trusted_record = Some(rec)
      }
    }
  }

  if failures.length() == 0 {
    make_result(
      HardwareWebGpu,
      QualifiedHardwareWebGpu,
      [],
      input,
      trusted_record,
    )
  } else {
    make_result(
      InconclusiveUnknown,
      failures[0],
      failures,
      input,
      trusted_record,
    )
  }
}

///|
/// Verify full native shaded WGSL pipeline execution (`SWB5-082`) on top of
/// `SWB5-081` hardware qualification: requires verified PBR, shadow, and post
/// WGSL passes in addition to all 4 qualification conditions.
pub fn verify_native_shaded_execution(
  input : QualificationInput,
) -> QualificationResult {
  let base = classify_hardware_evidence(input)
  if base.evidence_class != HardwareWebGpu {
    return base
  }
  let missing_passes : Array[QualificationReason] = []
  if !input.wgsl_execution.pbr_pass_verified {
    missing_passes.push(MissingShadedPipelinePass("pbr"))
  }
  if !input.wgsl_execution.shadow_pass_verified {
    missing_passes.push(MissingShadedPipelinePass("shadow"))
  }
  if !input.wgsl_execution.post_pass_verified {
    missing_passes.push(MissingShadedPipelinePass("post"))
  }
  if missing_passes.length() == 0 {
    base
  } else {
    make_result(
      InconclusiveUnknown,
      missing_passes[0],
      missing_passes,
      input,
      base.corroborated_graphics,
    )
  }
}

///|
/// Verify that all 4 raw browser `adapter.info` fields (`vendor`, `architecture`,
/// `device`, `description`) and `is_fallback_adapter` were recorded verbatim
/// without normalization or substitution from `HostGraphicsRecord`
/// (`SPEC-R1-C01`, `SWB5-087`).
pub fn verify_adapter_fields_verbatim(
  raw_observed : AdapterObservation,
  recorded : AdapterObservation,
  host_graphics : HostGraphicsRecord?,
) -> Result[Unit, HardwareContractError] {
  if recorded.is_fallback_adapter != raw_observed.is_fallback_adapter {
    return Err(FallbackFlagMismatch)
  }
  // Explicitly catch any normalizer that fills empty browser `device` or
  // `description` strings (e.g. from HostGraphicsRecord).
  if raw_observed.device == "" && recorded.device != "" {
    return Err(NormalizedBrowserFieldDetected("device"))
  }
  if raw_observed.description == "" && recorded.description != "" {
    return Err(NormalizedBrowserFieldDetected("description"))
  }
  match host_graphics {
    Some(rec) => {
      if raw_observed.device != recorded.device &&
        (
          recorded.device == rec.gpu_model ||
          recorded.device == rec.graphics_backend ||
          recorded.device == rec.driver
        ) {
        return Err(NormalizedBrowserFieldDetected("device"))
      }
      if raw_observed.description != recorded.description &&
        (
          recorded.description == rec.gpu_model ||
          recorded.description == rec.graphics_backend ||
          recorded.description == rec.driver
        ) {
        return Err(NormalizedBrowserFieldDetected("description"))
      }
    }
    None => ()
  }
  if recorded.vendor != raw_observed.vendor {
    return Err(VerbatimAdapterFieldMismatch("vendor"))
  }
  if recorded.architecture != raw_observed.architecture {
    return Err(VerbatimAdapterFieldMismatch("architecture"))
  }
  if recorded.device != raw_observed.device {
    return Err(VerbatimAdapterFieldMismatch("device"))
  }
  if recorded.description != raw_observed.description {
    return Err(VerbatimAdapterFieldMismatch("description"))
  }
  Ok(())
}

///|
/// Refuse any attempt to upgrade software WebGPU, WebGL2 fallback, inconclusive,
/// or unsupported observations into a native hardware pass, or to promote L0
/// empirical evidence to `proved` (`SWB5-088`, L0-L3 lattice).
pub fn verify_no_evidence_upgrade(
  evidence_class : HardwareEvidenceClass,
  claimed_hardware_verdict : EvidenceVerdict,
) -> Result[Unit, HardwareContractError] {
  if claimed_hardware_verdict == Proved {
    return Err(
      EvidenceUpgradeRejected(
        "empirical L0 hardware observation cannot claim proved",
      ),
    )
  }
  if claimed_hardware_verdict == Passed && evidence_class != HardwareWebGpu {
    return Err(
      EvidenceUpgradeRejected(
        "cannot upgrade \{evidence_class.to_wire_string()} to native hardware passed",
      ),
    )
  }
  Ok(())
}

///|
/// Admit a `DeviceGenerationHandle` only when it is unretired and its
/// generation matches `active_generation` (`SWB5-084`, `WD-SF-008`).
/// Directly delegates generation equality to `v5_proofs::generation_equal` with
/// zero duplicated inline generation checks.
pub fn admit_generation_handle(
  handle : DeviceGenerationHandle,
  active_generation : Int,
) -> Result[Unit, HardwareContractError] {
  if handle.retired {
    return Err(RetiredHandleSubmitted(handle.resource_id))
  }
  if !@v5_proofs.generation_equal(active_generation, handle.generation) {
    return Err(StaleDeviceGeneration(handle.generation, active_generation))
  }
  Ok(())
}

///|
/// Verify exact preservation of `RecoverySnapshot` across real device loss:
/// scene, clip, canonical rational time, frame index, selected bone, camera,
/// and focus element (`SWB5-083`).
pub fn verify_recovery_snapshot_preserved(
  before : RecoverySnapshot,
  after : RecoverySnapshot,
) -> Result[Unit, HardwareContractError] {
  let before_t = match
    RationalTime::canonical(
      before.rational_time.numerator,
      before.rational_time.denominator,
    ) {
    Ok(t) => t
    Err(msg) => return Err(InvalidRationalTime(msg))
  }
  let after_t = match
    RationalTime::canonical(
      after.rational_time.numerator,
      after.rational_time.denominator,
    ) {
    Ok(t) => t
    Err(msg) => return Err(InvalidRationalTime(msg))
  }
  if before.scene_id != after.scene_id ||
    before.scene_revision != after.scene_revision {
    return Err(RecoverySnapshotDrifted("scene"))
  }
  if before.clip_id != after.clip_id {
    return Err(RecoverySnapshotDrifted("clip"))
  }
  if before_t != after_t || before.frame_index != after.frame_index {
    return Err(RecoverySnapshotDrifted("rational_time"))
  }
  if before.selected_bone != after.selected_bone {
    return Err(RecoverySnapshotDrifted("bone"))
  }
  if before.camera != after.camera {
    return Err(RecoverySnapshotDrifted("camera"))
  }
  if before.focus_element_id != after.focus_element_id {
    return Err(RecoverySnapshotDrifted("focus"))
  }
  Ok(())
}

///|
/// Verify post-binding startup recovery canvas replacement (`SWB5-085`):
/// old WebGPU context must be unconfigured and WebGL2 must bind a fresh canvas.
pub fn verify_post_binding_startup_fallback(
  transition : CanvasReplacementRecord,
) -> Result[Unit, HardwareContractError] {
  if !transition.old_context_unconfigured {
    return Err(OldWebGpuContextNotUnconfigured(transition.old_canvas_id))
  }
  if transition.target == WebGl2FreshCanvas &&
    (
      transition.new_canvas_id <= 0 ||
      transition.new_canvas_id == transition.old_canvas_id
    ) {
    return Err(WebGpuCanvasReusedForWebGl2(transition.old_canvas_id))
  }
  Ok(())
}

///|
/// Verify complete native `device.destroy()` / `device.lost` recovery evidence
/// (`SWB5-083`, `SWB5-084`, `SWB5-085`).
pub fn verify_native_loss_recovery(
  loss_source : DeviceLossSource,
  canvas_transition : CanvasReplacementRecord,
  before : RecoverySnapshot,
  after : RecoverySnapshot,
  old_gen_submissions : Int,
  old_gen_live_resources : Int,
) -> Result[Unit, HardwareContractError] {
  if !loss_source.is_native_device_loss() {
    return Err(SyntheticLossRejectedForNativeGate)
  }
  match verify_post_binding_startup_fallback(canvas_transition) {
    Err(err) => return Err(err)
    Ok(_) => ()
  }
  if old_gen_submissions != 0 || old_gen_live_resources != 0 {
    return Err(StaleDeviceGeneration(old_gen_submissions, old_gen_live_resources))
  }
  verify_recovery_snapshot_preserved(before, after)
}

///|
/// Admit an isolated Windows/Linux browser launch configuration only when a
/// disposable temporary `--user-data-dir` is supplied and never touches the
/// owner's personal browser profile (`SWB5-086`).
pub fn admit_disposable_browser_profile(
  cfg : DisposableBrowserProfileConfig,
) -> Result[Unit, HardwareContractError] {
  if is_blank(cfg.browser_executable) {
    return Err(MissingBrowserExecutable)
  }
  if is_blank(cfg.user_data_dir) {
    return Err(MissingDisposableUserDataDir)
  }
  if !cfg.is_disposable_temp_dir {
    return Err(NonDisposableUserDataDir(cfg.user_data_dir))
  }
  let normalized = to_lower_chars(cfg.user_data_dir)
  let forbidden_segments : Array[String] = [
    "appdata/local/bravesoftware/brave-browser/user data",
    "appdata\\local\\bravesoftware\\brave-browser\\user data",
    "appdata/local/google/chrome/user data",
    "appdata\\local\\google\\chrome\\user data",
    ".config/bravesoftware",
    ".config/google-chrome",
  ]
  for i = 0; i < forbidden_segments.length(); i = i + 1 {
    let seg = forbidden_segments[i]
    if contains_substring_chars(normalized, to_lower_chars(seg)) {
      return Err(PersonalBrowserProfileForbidden(cfg.user_data_dir))
    }
  }
  Ok(())
}

///|
/// Verify receipt identity binding (`SWB5-087`, `SWB5-088`, `WD-SF-004`):
/// candidate tree match, valid 64-hex SHA-256 artifact digests, verbatim
/// browser adapter fields, and non-upgraded native hardware verdict.
pub fn verify_native_run_receipt_binding(
  expected_tree : String,
  receipt_tree : String,
  fixture_sha256 : String,
  build_sha256 : String,
  screenshot_sha256 : String,
  raw_adapter : AdapterObservation,
  recorded_adapter : AdapterObservation,
  host_graphics : HostGraphicsRecord?,
  evidence_class : HardwareEvidenceClass,
  claimed_verdict : EvidenceVerdict,
) -> Result[Unit, HardwareContractError] {
  if is_blank(expected_tree) ||
    is_blank(receipt_tree) ||
    expected_tree != receipt_tree {
    return Err(ReceiptTreeMismatch(expected_tree, receipt_tree))
  }
  if !is_valid_sha256_hex(fixture_sha256) {
    return Err(ReceiptDigestMissing("fixture_sha256"))
  }
  if !is_valid_sha256_hex(build_sha256) {
    return Err(ReceiptDigestMissing("build_sha256"))
  }
  if !is_valid_sha256_hex(screenshot_sha256) {
    return Err(ReceiptDigestMissing("screenshot_sha256"))
  }
  match
    verify_adapter_fields_verbatim(raw_adapter, recorded_adapter, host_graphics) {
    Err(err) => return Err(err)
    Ok(_) => ()
  }
  verify_no_evidence_upgrade(evidence_class, claimed_verdict)
}
