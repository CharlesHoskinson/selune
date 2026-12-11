///|
/// Whitebox positive and negative control test suite for
/// `hoskinson/jenevelle/v5_webgpu_hw` (`SWB5-081..088`, `SWB5-104`, `SPEC-R1-C01`).

///|
fn make_blackwell_host_graphics(
  execution_id? : String = "exec-win11-brave-001",
  source? : GraphicsCorroborationSource = NativeHostProbe,
) -> HostGraphicsRecord {
  HostGraphicsRecord::new(
    source,
    execution_id,
    "NVIDIA GeForce RTX 5090",
    "572.83",
    "D3D12",
  )
}

///|
fn make_apple_metal3_host_graphics(
  execution_id? : String = "exec-macos-chrome-001",
  source? : GraphicsCorroborationSource = CloudProviderGraphicsRecord,
) -> HostGraphicsRecord {
  HostGraphicsRecord::new(
    source,
    execution_id,
    "Apple M3 Max",
    "macOS 15.3 Metal 3",
    "Metal",
  )
}

///|
fn make_valid_blackwell_input(
  execution_id? : String = "exec-win11-brave-001",
) -> QualificationInput {
  {
    execution_id,
    requested_mode: HardwareWebGpuMode,
    adapter: AdapterObservation::nvidia_blackwell_chromium158(),
    wgsl_execution: NativeWgslExecutionEvidence::shaded_complete(),
    webgl2: WebGl2Observation::none(),
    host_graphics: Some(make_blackwell_host_graphics(execution_id~)),
    webgpu_explicitly_unsupported: false,
  }
}

///|
test "SWB5-081: positive corroborated NVIDIA Blackwell and Apple Metal-3 with empty device/description (SPEC-R1-C01)" {
  // 1. Observed Chromium 158 NVIDIA Blackwell shape: empty device and description.
  let nv_input = make_valid_blackwell_input()
  let nv_res = classify_hardware_evidence(nv_input)
  assert_eq(nv_res.evidence_class, HardwareWebGpu)
  assert_eq(nv_res.evidence_class.to_wire_string(), "hardware_webgpu")
  assert_eq(nv_res.evidence_class.is_qualified_hardware(), true)
  assert_eq(nv_res.hardware_verdict, Passed)
  assert_eq(nv_res.primary_reason, QualifiedHardwareWebGpu)
  assert_eq(nv_res.failed_conditions.length(), 0)
  // Verbatim preservation of all 4 browser adapter.info fields including empty strings.
  assert_eq(nv_res.observed_adapter.vendor, "nvidia")
  assert_eq(nv_res.observed_adapter.architecture, "blackwell")
  assert_eq(nv_res.observed_adapter.device, "")
  assert_eq(nv_res.observed_adapter.description, "")
  assert_eq(nv_res.observed_adapter.is_fallback_adapter, Some(false))

  // 2. Observed Chromium 158 macOS Apple Metal-3 shape via cloud provider corroboration.
  let apple_input : QualificationInput = {
    execution_id: "exec-macos-chrome-001",
    requested_mode: PreferredWebGpuMode,
    adapter: AdapterObservation::apple_metal3_chromium158(),
    wgsl_execution: NativeWgslExecutionEvidence::shaded_complete(
      submissions=2,
      readbacks=2,
    ),
    webgl2: WebGl2Observation::none(),
    host_graphics: Some(make_apple_metal3_host_graphics()),
    webgpu_explicitly_unsupported: false,
  }
  let apple_res = classify_hardware_evidence(apple_input)
  assert_eq(apple_res.evidence_class, HardwareWebGpu)
  assert_eq(apple_res.hardware_verdict, Passed)
  assert_eq(apple_res.observed_adapter.vendor, "apple")
  assert_eq(apple_res.observed_adapter.architecture, "metal-3")
  assert_eq(apple_res.observed_adapter.device, "")
  assert_eq(apple_res.observed_adapter.description, "")

  // 3. Live WebGL2 fallback when WebGPU adapter is unavailable.
  let gl_input : QualificationInput = {
    execution_id: "exec-win11-gl-001",
    requested_mode: PreferredWebGpuMode,
    adapter: AdapterObservation::unavailable(has_gpu_api=true),
    wgsl_execution: NativeWgslExecutionEvidence::none(),
    webgl2: WebGl2Observation::live(),
    host_graphics: None,
    webgpu_explicitly_unsupported: false,
  }
  let gl_res = classify_hardware_evidence(gl_input)
  assert_eq(gl_res.evidence_class, WebGl2Fallback)
  assert_eq(gl_res.evidence_class.to_wire_string(), "webgl2_fallback")
  assert_eq(gl_res.hardware_verdict, Unknown)

  // 4. Forced WebGL2 mode with live pixels classifies WebGl2Fallback even if adapter present.
  let forced_gl_input : QualificationInput = {
    ..make_valid_blackwell_input(execution_id="exec-forced-gl-001"),
    requested_mode: ForcedWebGl2Mode,
    wgsl_execution: NativeWgslExecutionEvidence::none(),
    webgl2: WebGl2Observation::live(),
  }
  let forced_gl_res = classify_hardware_evidence(forced_gl_input)
  assert_eq(forced_gl_res.evidence_class, WebGl2Fallback)
  assert_eq(forced_gl_res.hardware_verdict, Unknown)

  // 5. Explicit unavailability without WebGL2 classifies Unsupported.
  let unsup_input : QualificationInput = {
    execution_id: "exec-no-gpu-001",
    requested_mode: HardwareWebGpuMode,
    adapter: AdapterObservation::unavailable(has_gpu_api=false),
    wgsl_execution: NativeWgslExecutionEvidence::none(),
    webgl2: WebGl2Observation::none(),
    host_graphics: None,
    webgpu_explicitly_unsupported: true,
  }
  let unsup_res = classify_hardware_evidence(unsup_input)
  assert_eq(unsup_res.evidence_class, Unsupported)
  assert_eq(unsup_res.hardware_verdict, Unsupported)
}

///|
test "SWB5-081: negative software renderers rejected even with isFallbackAdapter=false and WGSL pixels" {
  // 1. SwiftShader with isFallbackAdapter == false and successful WGSL readbacks.
  let swift_adapter = AdapterObservation::new(
    true,
    true,
    Some(false),
    "google",
    "swiftshader",
    "",
    "SwiftShader Device (Subzero)",
  )
  let swift_res = classify_hardware_evidence({
    ..make_valid_blackwell_input(execution_id="exec-swift-001"),
    adapter: swift_adapter,
    host_graphics: Some(
      make_blackwell_host_graphics(execution_id="exec-swift-001"),
    ),
  })
  assert_eq(swift_res.evidence_class, SoftwareWebGpu)
  assert_eq(swift_res.evidence_class.to_wire_string(), "software_webgpu")
  assert_eq(swift_res.hardware_verdict, Unknown)
  assert_eq(swift_res.primary_reason, SoftwareRendererObserved("swiftshader"))

  // 2. llvmpipe with isFallbackAdapter == false.
  let llvm_adapter = AdapterObservation::new(
    true,
    true,
    Some(false),
    "mesa",
    "llvmpipe",
    "llvmpipe (LLVM 19.1.0, 256 bits)",
    "",
  )
  let llvm_res = classify_hardware_evidence({
    ..make_valid_blackwell_input(execution_id="exec-llvm-001"),
    adapter: llvm_adapter,
    host_graphics: Some(
      make_blackwell_host_graphics(execution_id="exec-llvm-001"),
    ),
  })
  assert_eq(llvm_res.evidence_class, SoftwareWebGpu)
  assert_eq(llvm_res.primary_reason, SoftwareRendererObserved("llvmpipe"))

  // 3. Windows WARP with isFallbackAdapter == false.
  let warp_adapter = AdapterObservation::new(
    true,
    true,
    Some(false),
    "microsoft",
    "d3d12",
    "",
    "D3D12 WARP Adapter",
  )
  let warp_res = classify_hardware_evidence({
    ..make_valid_blackwell_input(execution_id="exec-warp-001"),
    adapter: warp_adapter,
    host_graphics: Some(
      make_blackwell_host_graphics(execution_id="exec-warp-001"),
    ),
  })
  assert_eq(warp_res.evidence_class, SoftwareWebGpu)
  assert_eq(warp_res.primary_reason, SoftwareRendererObserved("warp"))

  // 4. Host graphics record exposes SwiftShader even if browser fields look hardware.
  let host_sw_res = classify_hardware_evidence({
    ..make_valid_blackwell_input(execution_id="exec-host-sw-001"),
    host_graphics: Some(
      HostGraphicsRecord::new(
        NativeHostProbe,
        "exec-host-sw-001",
        "Google SwiftShader",
        "5.0.0",
        "Vulkan",
      ),
    ),
  })
  assert_eq(host_sw_res.evidence_class, SoftwareWebGpu)
  assert_eq(host_sw_res.primary_reason, SoftwareRendererObserved("swiftshader"))

  // 5. Fallback flag true is always SoftwareWebGpu.
  let fb_true_res = classify_hardware_evidence({
    ..make_valid_blackwell_input(execution_id="exec-fb-true-001"),
    adapter: {
      ..AdapterObservation::nvidia_blackwell_chromium158(),
      is_fallback_adapter: Some(true),
    },
    host_graphics: Some(
      make_blackwell_host_graphics(execution_id="exec-fb-true-001"),
    ),
  })
  assert_eq(fb_true_res.evidence_class, SoftwareWebGpu)
  assert_eq(fb_true_res.primary_reason, FallbackAdapterFlagSet)
}

///|
test "SWB5-081: negative missing vendor, architecture, fallback flag, WGSL, or corroboration cannot qualify" {
  // 1. Uncorroborated (host_graphics == None).
  let no_gfx = classify_hardware_evidence({
    ..make_valid_blackwell_input(),
    host_graphics: None,
  })
  assert_eq(no_gfx.evidence_class, InconclusiveUnknown)
  assert_eq(no_gfx.hardware_verdict, Unknown)
  assert_eq(no_gfx.primary_reason, MissingHostGraphicsRecord)

  // 2. Requested capability flag copied as graphics record (SWB5-104 negative control).
  let req_only = classify_hardware_evidence({
    ..make_valid_blackwell_input(),
    host_graphics: Some(
      make_blackwell_host_graphics(source=RequestedCapabilityOnly),
    ),
  })
  assert_eq(req_only.evidence_class, InconclusiveUnknown)
  assert_eq(req_only.primary_reason, UncorroboratedGraphicsSource)

  // 3. Host graphics missing driver or backend.
  let no_driver = classify_hardware_evidence({
    ..make_valid_blackwell_input(),
    host_graphics: Some({
      ..make_blackwell_host_graphics(),
      driver: "   ",
    }),
  })
  assert_eq(no_driver.evidence_class, InconclusiveUnknown)
  assert_eq(no_driver.primary_reason, IncompleteHostGraphicsRecord("driver"))

  let no_backend = classify_hardware_evidence({
    ..make_valid_blackwell_input(),
    host_graphics: Some({
      ..make_blackwell_host_graphics(),
      graphics_backend: "",
    }),
  })
  assert_eq(no_backend.evidence_class, InconclusiveUnknown)
  assert_eq(
    no_backend.primary_reason,
    IncompleteHostGraphicsRecord("graphics_backend"),
  )

  // 4. Execution identity mismatch between run and graphics record.
  let mismatch_id = classify_hardware_evidence({
    ..make_valid_blackwell_input(execution_id="exec-run-A"),
    host_graphics: Some(
      make_blackwell_host_graphics(execution_id="exec-run-B"),
    ),
  })
  assert_eq(mismatch_id.evidence_class, InconclusiveUnknown)
  assert_eq(mismatch_id.primary_reason, ExecutionIdentityMismatch)

  // 5. Empty vendor and empty architecture.
  let empty_vendor = classify_hardware_evidence({
    ..make_valid_blackwell_input(),
    adapter: { ..AdapterObservation::nvidia_blackwell_chromium158(), vendor: "" },
  })
  assert_eq(empty_vendor.evidence_class, InconclusiveUnknown)
  assert_eq(empty_vendor.primary_reason, EmptyAdapterVendor)

  let empty_arch = classify_hardware_evidence({
    ..make_valid_blackwell_input(),
    adapter: {
      ..AdapterObservation::nvidia_blackwell_chromium158(),
      architecture: " ",
    },
  })
  assert_eq(empty_arch.evidence_class, InconclusiveUnknown)
  assert_eq(empty_arch.primary_reason, EmptyAdapterArchitecture)

  // 6. Missing isFallbackAdapter observation (None) treated as missing evidence.
  let missing_fb = classify_hardware_evidence({
    ..make_valid_blackwell_input(),
    adapter: {
      ..AdapterObservation::nvidia_blackwell_chromium158(),
      is_fallback_adapter: None,
    },
  })
  assert_eq(missing_fb.evidence_class, InconclusiveUnknown)
  assert_eq(missing_fb.primary_reason, MissingFallbackObservation)

  // 7. Missing real GPUDevice, zero WGSL submissions, or zero readbacks.
  let no_wgsl = classify_hardware_evidence({
    ..make_valid_blackwell_input(),
    wgsl_execution: {
      ..NativeWgslExecutionEvidence::shaded_complete(),
      wgsl_submissions_succeeded: 0,
    },
  })
  assert_eq(no_wgsl.evidence_class, InconclusiveUnknown)
  assert_eq(no_wgsl.primary_reason, NoNativeWgslSubmissions)

  let no_rb = classify_hardware_evidence({
    ..make_valid_blackwell_input(),
    wgsl_execution: {
      ..NativeWgslExecutionEvidence::shaded_complete(),
      readbacks_succeeded: 0,
    },
  })
  assert_eq(no_rb.evidence_class, InconclusiveUnknown)
  assert_eq(no_rb.primary_reason, NoNativeReadbacks)

  // 8. Forced WebGL2 without live pixels cannot settle WebGl2Fallback.
  let forced_no_px = classify_hardware_evidence({
    ..make_valid_blackwell_input(),
    requested_mode: ForcedWebGl2Mode,
    webgl2: {
      context_acquired: true,
      live_pixels_verified: false,
      renderer_string: "ANGLE",
    },
  })
  assert_eq(forced_no_px.evidence_class, InconclusiveUnknown)
  assert_eq(forced_no_px.primary_reason, ForcedWebGl2MissingLivePixels)
}

///|
test "SWB5-082: native shaded GPU pipeline verification positive and negative controls" {
  let ok_res = verify_native_shaded_execution(make_valid_blackwell_input())
  assert_eq(ok_res.evidence_class, HardwareWebGpu)
  assert_eq(ok_res.hardware_verdict, Passed)

  // Negative control: missing shadow pass fails shaded verification.
  let no_shadow = verify_native_shaded_execution({
    ..make_valid_blackwell_input(),
    wgsl_execution: {
      ..NativeWgslExecutionEvidence::shaded_complete(),
      shadow_pass_verified: false,
    },
  })
  assert_eq(no_shadow.evidence_class, InconclusiveUnknown)
  assert_eq(no_shadow.primary_reason, MissingShadedPipelinePass("shadow"))
}

///|
test "SWB5-083 and SWB5-085: real device loss recovery snapshot and fresh canvas controls" {
  let snap_before = RecoverySnapshot::pinned_asymmetric_rig()
  // Equivalent non-reduced rational time 12/24 canonicalizes to 1/2.
  let snap_after : RecoverySnapshot = {
    ..snap_before,
    rational_time: { numerator: 12, denominator: 24 },
  }
  let valid_transition : CanvasReplacementRecord = {
    old_canvas_id: 1,
    old_context_unconfigured: true,
    new_canvas_id: 2,
    target: WebGl2FreshCanvas,
  }
  assert_eq(
    verify_native_loss_recovery(
      NativeDeviceDestroyed,
      valid_transition,
      snap_before,
      snap_after,
      0,
      0,
    ),
    Ok(()),
  )

  // Negative control (SWB5-083): synthetic loss event cannot pass native loss gate.
  assert_eq(
    verify_native_loss_recovery(
      SyntheticControlEvent,
      valid_transition,
      snap_before,
      snap_after,
      0,
      0,
    ),
    Err(SyntheticLossRejectedForNativeGate),
  )

  // Negative control (SWB5-085): reusing the WebGPU-bound canvas for WebGL2 is rejected.
  let reused_canvas : CanvasReplacementRecord = {
    old_canvas_id: 1,
    old_context_unconfigured: true,
    new_canvas_id: 1,
    target: WebGl2FreshCanvas,
  }
  assert_eq(
    verify_post_binding_startup_fallback(reused_canvas),
    Err(WebGpuCanvasReusedForWebGl2(1)),
  )

  // Negative control (SWB5-085): failing to unconfigure old context is rejected.
  let unconfigured_false : CanvasReplacementRecord = {
    old_canvas_id: 1,
    old_context_unconfigured: false,
    new_canvas_id: 2,
    target: WebGl2FreshCanvas,
  }
  assert_eq(
    verify_post_binding_startup_fallback(unconfigured_false),
    Err(OldWebGpuContextNotUnconfigured(1)),
  )

  // Negative control (SWB5-083): snapshot clip drift is rejected.
  let drifted_clip : RecoverySnapshot = { ..snap_before, clip_id: "idle_00" }
  assert_eq(
    verify_recovery_snapshot_preserved(snap_before, drifted_clip),
    Err(RecoverySnapshotDrifted("clip")),
  )

  // Negative control (SWB5-083): non-zero old-generation submission after loss is rejected.
  assert_eq(
    verify_native_loss_recovery(
      NativeDeviceDestroyed,
      valid_transition,
      snap_before,
      snap_after,
      1,
      0,
    ),
    Err(StaleDeviceGeneration(1, 0)),
  )
}

///|
test "SWB5-084: device generation handle fencing positive and negative controls" {
  let current = DeviceGenerationHandle::new(2, 101, BindGroup, 1)
  assert_eq(admit_generation_handle(current, 2), Ok(()))

  // Stale handle from retired generation 1 refused when active generation is 2.
  let stale = DeviceGenerationHandle::new(1, 100, QueuedCallback, 1)
  assert_eq(admit_generation_handle(stale, 2), Err(StaleDeviceGeneration(1, 2)))

  // Explicitly retired handle refused even if generation matches.
  let retired = current.retire()
  assert_eq(admit_generation_handle(retired, 2), Err(RetiredHandleSubmitted(101)))
}

///|
test "SWB5-086: disposable Windows browser profile admission positive and negative controls" {
  let good_cfg : DisposableBrowserProfileConfig = {
    browser_executable: "C:\\Program Files\\BraveSoftware\\Brave-Browser\\Application\\brave.exe",
    user_data_dir: "C:\\Temp\\jenevelle-v5-run-001",
    is_disposable_temp_dir: true,
    run_id: "jenevelle-v5-impl-20261206",
  }
  assert_eq(admit_disposable_browser_profile(good_cfg), Ok(()))

  // Negative control: missing user-data-dir.
  assert_eq(
    admit_disposable_browser_profile({ ..good_cfg, user_data_dir: "" }),
    Err(MissingDisposableUserDataDir),
  )

  // Negative control: personal Brave Windows profile forbidden even if flagged disposable.
  let personal_path = "C:\\Users\\charl\\AppData\\Local\\BraveSoftware\\Brave-Browser\\User Data"
  assert_eq(
    admit_disposable_browser_profile({
      ..good_cfg,
      user_data_dir: personal_path,
    }),
    Err(PersonalBrowserProfileForbidden(personal_path)),
  )
}

///|
test "SWB5-087 and SWB5-088: verbatim empty field audit, receipt binding, and anti-upgrade controls" {
  let raw = AdapterObservation::nvidia_blackwell_chromium158()
  let gfx = Some(make_blackwell_host_graphics())
  let sha = "0e7a288494f2ccce5ea7ecc43308ddc86556efc6b1384e23a2b7ac414f055499"

  // Positive control: verbatim empty device/description + matching tree + valid digests.
  assert_eq(
    verify_native_run_receipt_binding(
      "7ecf85cad429c3ed63304690dc56358b718c51b5",
      "7ecf85cad429c3ed63304690dc56358b718c51b5",
      sha,
      sha,
      sha,
      raw,
      raw,
      gfx,
      HardwareWebGpu,
      Passed,
    ),
    Ok(()),
  )

  // Negative control (SWB5-087 / SPEC-R1-C01): normalizer filling empty browser device from HostGraphicsRecord.
  let normalized_device : AdapterObservation = {
    ..raw,
    device: "NVIDIA GeForce RTX 5090",
  }
  assert_eq(
    verify_adapter_fields_verbatim(raw, normalized_device, gfx),
    Err(NormalizedBrowserFieldDetected("device")),
  )

  // Negative control (SWB5-087 / SPEC-R1-C01): normalizer filling empty description from HostGraphicsRecord.
  let normalized_desc : AdapterObservation = {
    ..raw,
    description: "D3D12",
  }
  assert_eq(
    verify_adapter_fields_verbatim(raw, normalized_desc, gfx),
    Err(NormalizedBrowserFieldDetected("description")),
  )

  // Negative control (SWB5-087): copied receipt with stale candidate tree.
  assert_eq(
    verify_native_run_receipt_binding(
      "7ecf85cad429c3ed63304690dc56358b718c51b5",
      "0000000000000000000000000000000000000000",
      sha,
      sha,
      sha,
      raw,
      raw,
      gfx,
      HardwareWebGpu,
      Passed,
    ),
    Err(
      ReceiptTreeMismatch(
        "7ecf85cad429c3ed63304690dc56358b718c51b5",
        "0000000000000000000000000000000000000000",
      ),
    ),
  )

  // Negative control (SWB5-088): upgrading WebGL2 fallback or SoftwareWebGpu to native Passed is rejected.
  assert_eq(
    verify_no_evidence_upgrade(WebGl2Fallback, Passed),
    Err(
      EvidenceUpgradeRejected(
        "cannot upgrade webgl2_fallback to native hardware passed",
      ),
    ),
  )
  assert_eq(
    verify_no_evidence_upgrade(SoftwareWebGpu, Passed),
    Err(
      EvidenceUpgradeRejected(
        "cannot upgrade software_webgpu to native hardware passed",
      ),
    ),
  )
  assert_eq(
    verify_no_evidence_upgrade(InconclusiveUnknown, Passed),
    Err(
      EvidenceUpgradeRejected(
        "cannot upgrade unknown to native hardware passed",
      ),
    ),
  )
  assert_eq(
    verify_no_evidence_upgrade(Unsupported, Passed),
    Err(
      EvidenceUpgradeRejected(
        "cannot upgrade unsupported to native hardware passed",
      ),
    ),
  )
  // L0 empirical hardware run cannot claim `proved`.
  assert_eq(
    verify_no_evidence_upgrade(HardwareWebGpu, Proved),
    Err(
      EvidenceUpgradeRejected(
        "empirical L0 hardware observation cannot claim proved",
      ),
    ),
  )

  // Exact 10-value verdict vocabulary and 5-class hardware evidence round-trips.
  let verdicts : Array[EvidenceVerdict] = [
    Proved,
    Passed,
    Failed,
    Disproved,
    Counterexample,
    Timeout,
    Unknown,
    Unsupported,
    Cancelled,
    ToolError,
  ]
  assert_eq(verdicts.length(), 10)
  for i = 0; i < verdicts.length(); i = i + 1 {
    let v = verdicts[i]
    assert_eq(EvidenceVerdict::from_wire_string(v.to_wire_string()), Some(v))
  }
  let classes : Array[HardwareEvidenceClass] = [
    HardwareWebGpu,
    SoftwareWebGpu,
    WebGl2Fallback,
    InconclusiveUnknown,
    Unsupported,
  ]
  for i = 0; i < classes.length(); i = i + 1 {
    let c = classes[i]
    assert_eq(
      HardwareEvidenceClass::from_wire_string(c.to_wire_string()),
      Some(c),
    )
  }
}

///|
test "SWB5-081 and SWB5-083: zero false positives on hardware GPUs and full snapshot drift coverage" {
  // Real hardware GPU names must never trigger software renderer detection.
  assert_eq(detect_software_renderer_token("NVIDIA GeForce RTX 5090"), None)
  assert_eq(detect_software_renderer_token("Apple M3 Max"), None)
  assert_eq(detect_software_renderer_token("Intel Arc Graphics"), None)
  assert_eq(detect_software_renderer_token("AMD Radeon RX 7900 XTX"), None)
  assert_eq(detect_software_renderer_token("blackwell"), None)
  assert_eq(detect_software_renderer_token("metal-3"), None)
  assert_eq(detect_software_renderer_token("D3D12"), None)
  assert_eq(detect_software_renderer_token("Vulkan"), None)

  // Every field in RecoverySnapshot detects drift individually.
  let base = RecoverySnapshot::pinned_asymmetric_rig()
  assert_eq(
    verify_recovery_snapshot_preserved(base, { ..base, scene_id: "other" }),
    Err(RecoverySnapshotDrifted("scene")),
  )
  assert_eq(
    verify_recovery_snapshot_preserved(base, {
      ..base,
      rational_time: { numerator: 2, denominator: 3 },
    }),
    Err(RecoverySnapshotDrifted("rational_time")),
  )
  assert_eq(
    verify_recovery_snapshot_preserved(base, {
      ..base,
      rational_time: { numerator: 1, denominator: 0 },
    }),
    Err(InvalidRationalTime("rational time denominator must be positive")),
  )
  assert_eq(
    verify_recovery_snapshot_preserved(base, {
      ..base,
      selected_bone: "root",
    }),
    Err(RecoverySnapshotDrifted("bone")),
  )
  assert_eq(
    verify_recovery_snapshot_preserved(base, {
      ..base,
      camera: { ..base.camera, yaw_deg: 45 },
    }),
    Err(RecoverySnapshotDrifted("camera")),
  )
  assert_eq(
    verify_recovery_snapshot_preserved(base, {
      ..base,
      focus_element_id: "viewport-canvas",
    }),
    Err(RecoverySnapshotDrifted("focus")),
  )
}

///|
fn make_valid_shaded_checkpoint() -> NativeReadbackCheckpoint {
  {
    checkpoint_name: "pbr_shadow_post_main",
    width: 1280,
    height: 720,
    non_background_pixels: 446974,
    total_pixels: 447000,
    readback_sha256: "0e7a288494f2ccce5ea7ecc43308ddc86556efc6b1384e23a2b7ac414f055499",
    abi_absent_slot_sentinel: PINNED_ABSENT_SLOT_SENTINEL,
    material_ubo_bytes: PINNED_MATERIAL_UBO_BYTES,
    uniform_offset_alignment: PINNED_PORTABLE_UNIFORM_OFFSET_ALIGNMENT,
  }
}

///|
test "SWB5-082 and SWB5-084: native WGSL shaded submission via v5_proofs::generation_equal and v5_proofs::owns_disjoint_slice" {
  let rt = match
    NativeGpuLifecycleRuntime::new_webgpu(
      1,
      make_valid_blackwell_input(),
      RecoverySnapshot::pinned_asymmetric_rig(),
      RecoveryContextState::pinned_default(),
    ) {
    Ok(r) => r
    Err(_) => fail("expected live qualified WebGPU runtime")
  }
  assert_eq(rt.active_backend(), NativeWebGpu)
  assert_eq(rt.active_generation(), 1)
  assert_eq(rt.is_device_live(), true)

  let pbr_buf = match rt.allocate_resource(10, Buffer) {
    Ok(h) => h
    Err(_) => fail("allocate pbr buffer")
  }
  let shadow_buf = match rt.allocate_resource(11, Buffer) {
    Ok(h) => h
    Err(_) => fail("allocate shadow buffer")
  }
  let post_buf = match rt.allocate_resource(12, Buffer) {
    Ok(h) => h
    Err(_) => fail("allocate post buffer")
  }
  let pipeline = match rt.allocate_resource(13, RenderPipeline) {
    Ok(h) => h
    Err(_) => fail("allocate pipeline")
  }

  // Positive control: 3 strictly disjoint slices inside 1024-byte staging cap + valid ABI sentinel & pixels.
  let slices : Array[BufferSliceSubmission] = [
    BufferSliceSubmission::new(pbr_buf, 0, 256, "pbr_ubo"),
    BufferSliceSubmission::new(shadow_buf, 256, 256, "shadow_uniforms"),
    BufferSliceSubmission::new(post_buf, 512, 256, "post_params"),
  ]
  let receipt = match
    rt.submit_shaded_frame(
      [pipeline],
      slices,
      1024,
      make_valid_shaded_checkpoint(),
    ) {
    Ok(r) => r
    Err(_) => fail("expected qualified shaded submission to succeed")
  }
  assert_eq(receipt.generation, 1)
  assert_eq(receipt.canvas_id, 1)
  assert_eq(receipt.submitted_slice_count, 3)
  assert_eq(receipt.queue_submission_index, 1)
  assert_eq(receipt.evidence_class, HardwareWebGpu)
  assert_eq(receipt.hardware_verdict, Passed)

  // Negative control (WD-SF-008 owns_disjoint_slice): overlapping write slices [0, 256) and [255, 511) rejected.
  let overlap_slices : Array[BufferSliceSubmission] = [
    BufferSliceSubmission::new(pbr_buf, 0, 256, "pbr_ubo"),
    BufferSliceSubmission::new(shadow_buf, 255, 256, "shadow_overlap"),
  ]
  assert_eq(
    rt.submit_shaded_frame(
      [pipeline],
      overlap_slices,
      1024,
      make_valid_shaded_checkpoint(),
    ),
    Err(BufferSliceOwnershipOrOverlapRejected(10, 11)),
  )

  // Negative control (WD-SF-008 owns_disjoint_slice): slice exceeding staging buffer capacity rejected.
  let oob_slices : Array[BufferSliceSubmission] = [
    BufferSliceSubmission::new(pbr_buf, 0, 256, "pbr_ubo"),
    BufferSliceSubmission::new(shadow_buf, 800, 256, "shadow_oob"),
  ]
  assert_eq(
    rt.submit_shaded_frame(
      [pipeline],
      oob_slices,
      1024,
      make_valid_shaded_checkpoint(),
    ),
    Err(BufferSliceOwnershipOrOverlapRejected(10, 11)),
  )

  // Negative control (WD-SF-008 owns_disjoint_slice): stale-generation slice with matching canvas_id and retired=false.
  let stale_slice_handle = DeviceGenerationHandle::new(2, 99, Buffer, 1)
  let stale_slices : Array[BufferSliceSubmission] = [
    BufferSliceSubmission::new(pbr_buf, 0, 256, "pbr_ubo"),
    BufferSliceSubmission::new(stale_slice_handle, 256, 256, "stale_owner"),
  ]
  assert_eq(
    rt.submit_shaded_frame(
      [pipeline],
      stale_slices,
      1024,
      make_valid_shaded_checkpoint(),
    ),
    Err(BufferSliceOwnershipOrOverlapRejected(10, 99)),
  )

  // Negative control (SWB5-082): blank shaded output rejected.
  assert_eq(
    rt.submit_shaded_frame(
      [pipeline],
      slices,
      1024,
      { ..make_valid_shaded_checkpoint(), non_background_pixels: 0 },
    ),
    Err(BlankShadedReadback(0, 447000)),
  )

  // Negative control (SWB5-082): wrong ABI absent-slot sentinel rejected.
  assert_eq(
    rt.submit_shaded_frame(
      [pipeline],
      slices,
      1024,
      { ..make_valid_shaded_checkpoint(), abi_absent_slot_sentinel: 0U },
    ),
    Err(ShadedAbiSentinelMismatch(PINNED_ABSENT_SLOT_SENTINEL, 0U)),
  )

  // Negative control (SWB5-082): wrong Material UBO byte length rejected.
  assert_eq(
    rt.submit_shaded_frame(
      [pipeline],
      slices,
      1024,
      { ..make_valid_shaded_checkpoint(), material_ubo_bytes: 192 },
    ),
    Err(
      ShadedAbiLayoutMismatch(
        "material_ubo_bytes",
        PINNED_MATERIAL_UBO_BYTES,
        192,
      ),
    ),
  )

  // Negative control (SWB5-082): software WebGPU runtime refused on native shaded submission.
  let sw_rt = match
    NativeGpuLifecycleRuntime::new_webgpu(
      1,
      {
        ..make_valid_blackwell_input(execution_id="exec-sw-sub-001"),
        adapter: AdapterObservation::new(
          true,
          true,
          Some(false),
          "google",
          "swiftshader",
          "",
          "SwiftShader",
        ),
      },
      RecoverySnapshot::pinned_asymmetric_rig(),
      RecoveryContextState::pinned_default(),
    ) {
    Ok(r) => r
    Err(_) => fail("expected software runtime construction")
  }
  assert_eq(
    sw_rt.submit_shaded_frame(
      [pipeline],
      slices,
      1024,
      make_valid_shaded_checkpoint(),
    ),
    Err(UnqualifiedNativeSubmission(SoftwareWebGpu)),
  )
}

///|
test "SWB5-083, SWB5-084, SWB5-085: real device loss recovery, fresh canvas, stale callback fencing, and reacquisition" {
  let snap = RecoverySnapshot::pinned_asymmetric_rig()
  let ctx : RecoveryContextState = {
    theme_id: "celestial-vellum",
    focus_ring_visible: true,
    material_generation: 4,
    environment_generation: 2,
    reduced_motion_step: false,
  }
  let rt = match
    NativeGpuLifecycleRuntime::new_webgpu(
      1,
      make_valid_blackwell_input(),
      snap,
      ctx,
    ) {
    Ok(r) => r
    Err(_) => fail("new_webgpu failed")
  }
  let gen1_buf = match rt.allocate_resource(201, Buffer) {
    Ok(h) => h
    Err(_) => fail("allocate gen1_buf")
  }
  let gen1_cb = match rt.allocate_resource(202, QueuedCallback) {
    Ok(h) => h
    Err(_) => fail("allocate gen1_cb")
  }
  assert_eq(rt.live_resource_count(), 2)

  // Negative control (SWB5-083 / SWB5-085): refusing reuse of WebGPU-bound canvas 1 for WebGL2.
  assert_eq(
    rt.handle_device_loss_and_recover(NativeDeviceDestroyed, true, 1),
    Err(WebGpuCanvasReusedForWebGl2(1)),
  )
  // State unchanged on refused transition.
  assert_eq(rt.active_generation(), 1)
  assert_eq(rt.active_canvas_id(), 1)

  // Positive control (SWB5-083): real GPUDevice.destroy() -> device.lost recovers onto fresh canvas 2.
  let loss_receipt = match
    rt.handle_device_loss_and_recover(NativeDeviceDestroyed, true, 2) {
    Ok(r) => r
    Err(_) => fail("expected native loss recovery onto fresh canvas 2")
  }
  assert_eq(loss_receipt.retired_generation, 1)
  assert_eq(loss_receipt.new_generation, 2)
  assert_eq(loss_receipt.retired_resource_count, 2)
  assert_eq(loss_receipt.live_resources_in_retired_gen, 0)
  assert_eq(loss_receipt.old_gen_submissions_after_loss, 0)
  assert_eq(loss_receipt.canvas_transition.old_canvas_id, 1)
  assert_eq(loss_receipt.canvas_transition.old_context_unconfigured, true)
  assert_eq(loss_receipt.canvas_transition.new_canvas_id, 2)
  assert_eq(loss_receipt.canvas_transition.target, WebGl2FreshCanvas)
  assert_eq(loss_receipt.active_backend_after, WebGl2FallbackBackend)
  assert_eq(loss_receipt.preserved_snapshot, snap)
  assert_eq(loss_receipt.preserved_context, ctx)
  assert_eq(loss_receipt.passes_native_loss_gate, true)
  assert_eq(rt.is_canvas_unconfigured(1), true)
  assert_eq(rt.audit_retired_generation_clean(1), Ok(()))

  // Negative control (SWB5-084 / WD-SF-008 generation_equal):
  // Inject old-generation handle AND queued callback after loss -> refused!
  assert_eq(rt.submit_handle(gen1_buf), Err(StaleDeviceGeneration(1, 2)))
  assert_eq(
    rt.deliver_queued_callback(gen1_cb),
    Err(StaleDeviceGeneration(1, 2)),
  )
  // Also test stale generation with matching canvas_id=2 & retired=false so ONLY v5_proofs::generation_equal guards it.
  let stale_same_canvas_cb = DeviceGenerationHandle::new(
    1,
    203,
    QueuedCallback,
    2,
  )
  assert_eq(
    rt.deliver_queued_callback(stale_same_canvas_cb),
    Err(StaleDeviceGeneration(1, 2)),
  )
  assert_eq(rt.stale_rejection_count(), 3)

  // Current generation 2 callback on canvas 2 succeeds.
  let gen2_cb = match rt.allocate_resource(301, QueuedCallback) {
    Ok(h) => h
    Err(_) => fail("allocate gen2_cb")
  }
  assert_eq(rt.deliver_queued_callback(gen2_cb), Ok(()))

  // Subsequent WebGPU reacquisition uses fresh canvas 3 and advances to generation 3.
  let reacq = match rt.reacquire_webgpu(3, make_valid_blackwell_input()) {
    Ok(q) => q
    Err(_) => fail("reacquire_webgpu on fresh canvas 3")
  }
  assert_eq(reacq.evidence_class, HardwareWebGpu)
  assert_eq(rt.active_backend(), NativeWebGpu)
  assert_eq(rt.active_generation(), 3)
  assert_eq(rt.active_canvas_id(), 3)
  // Previously bound canvas 1 cannot be reused even after reacquisition.
  assert_eq(
    rt.handle_device_loss_and_recover(NativeDeviceDestroyed, true, 1),
    Err(WebGpuCanvasReusedForWebGl2(1)),
  )

  // Synthetic control event never passes native loss gate (`passes_native_loss_gate == false`).
  let syn_receipt = match
    rt.handle_device_loss_and_recover(SyntheticControlEvent, false, 0) {
    Ok(r) => r
    Err(_) => fail("static checkpoint fallback on synthetic control")
  }
  assert_eq(syn_receipt.active_backend_after, StaticSemanticCheckpoint)
  assert_eq(syn_receipt.passes_native_loss_gate, false)
  assert_eq(syn_receipt.preserved_snapshot, snap)
  assert_eq(syn_receipt.preserved_context, ctx)
}

///|
test "SWB5-085 and SWB5-086: post-binding startup recovery and strict Windows Brave disposable profile prefix" {
  let rt = match
    NativeGpuLifecycleRuntime::new_webgpu(
      1,
      make_valid_blackwell_input(),
      RecoverySnapshot::pinned_asymmetric_rig(),
      RecoveryContextState::pinned_default(),
    ) {
    Ok(r) => r
    Err(_) => fail("new_webgpu failed")
  }
  // Post-binding startup failure rejects old canvas reuse.
  assert_eq(
    rt.handle_post_binding_startup_failure(true, 1),
    Err(WebGpuCanvasReusedForWebGl2(1)),
  )
  // Post-binding startup failure succeeds onto fresh canvas 2 with old canvas unconfigured.
  let startup_rec = match rt.handle_post_binding_startup_failure(true, 2) {
    Ok(r) => r
    Err(_) => fail("post-binding startup fallback onto fresh canvas 2")
  }
  assert_eq(startup_rec.canvas_transition.old_canvas_id, 1)
  assert_eq(startup_rec.canvas_transition.old_context_unconfigured, true)
  assert_eq(startup_rec.canvas_transition.new_canvas_id, 2)
  assert_eq(startup_rec.active_backend_after, WebGl2FallbackBackend)

  // Strict SWB5-086 Windows Brave disposable profile prefix: C:\Users\Public\jenevelle-v5-webgpu-qa-*
  let strict_ok : DisposableBrowserProfileConfig = {
    browser_executable: "C:\\Program Files\\BraveSoftware\\Brave-Browser\\Application\\brave.exe",
    user_data_dir: "C:\\Users\\Public\\jenevelle-v5-webgpu-qa-20261207-001",
    is_disposable_temp_dir: true,
    run_id: "jenevelle-v5-impl-20261206",
  }
  assert_eq(admit_windows_brave_disposable_profile(strict_ok), Ok(()))

  // Negative controls: non-Public prefix, path traversal, empty suffix, and personal Brave profile.
  let wrong_prefix = "C:\\Temp\\jenevelle-v5-webgpu-qa-001"
  assert_eq(
    admit_windows_brave_disposable_profile({
      ..strict_ok,
      user_data_dir: wrong_prefix,
    }),
    Err(InvalidWindowsDisposablePrefix(wrong_prefix)),
  )
  let traversal = "C:\\Users\\Public\\jenevelle-v5-webgpu-qa-..\\charl"
  assert_eq(
    admit_windows_brave_disposable_profile({
      ..strict_ok,
      user_data_dir: traversal,
    }),
    Err(InvalidWindowsDisposablePrefix(traversal)),
  )
  let empty_suffix = "C:\\Users\\Public\\jenevelle-v5-webgpu-qa-"
  assert_eq(
    admit_windows_brave_disposable_profile({
      ..strict_ok,
      user_data_dir: empty_suffix,
    }),
    Err(InvalidWindowsDisposablePrefix(empty_suffix)),
  )
  let personal = "C:\\Users\\charl\\AppData\\Local\\BraveSoftware\\Brave-Browser\\User Data"
  assert_eq(
    admit_windows_brave_disposable_profile({
      ..strict_ok,
      user_data_dir: personal,
    }),
    Err(PersonalBrowserProfileForbidden(personal)),
  )
}
