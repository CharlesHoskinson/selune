// Jenevelle v5 gpu_lifecycle model (SWB5-083, SWB5-084, SWB5-085).
// Covers: snapshot-preserving native GPUDevice loss recovery through the first
// eligible fallback, generation-fenced handle submission rejecting stale callbacks,
// and replacement canvas allocation for WebGL2 after post-binding WebGPU startup failure.
// Out of scope: browser DOM layout, shader recompilation timing, and pixel readback.
module gpu_lifecycle {
  // 0 = unstarted, 1 = webgpu_bound, 2 = webgpu_startup_failed, 3 = webgl2_started
  var startupPhase: int
  var wgpuCanvasId: int
  var wglCanvasId: int

  // 1 = webgpu, 2 = webgl2, 3 = static_checkpoint
  var backend: int
  var deviceLive: bool
  var activeGen: int
  var activeScene: int
  var activeClip: int
  var activeTime: int
  var activeBone: int
  var activeCamera: int
  var activeFocus: int
  var snapScene: int
  var snapClip: int
  var snapTime: int
  var snapBone: int
  var snapCamera: int
  var snapFocus: int
  var recoveredViaWebgl2: bool

  var hasSubmission: bool
  var lastSubmitHandleGen: int
  var lastSubmitActiveGen: int
  var staleCallbackRefused: bool

  action init = all {
    startupPhase' = 0,
    wgpuCanvasId' = 0,
    wglCanvasId' = 0,
    backend' = 1,
    deviceLive' = true,
    activeGen' = 1,
    activeScene' = 1,
    activeClip' = 1,
    activeTime' = 0,
    activeBone' = 2,
    activeCamera' = 3,
    activeFocus' = 1,
    snapScene' = 1,
    snapClip' = 1,
    snapTime' = 0,
    snapBone' = 2,
    snapCamera' = 3,
    snapFocus' = 1,
    recoveredViaWebgl2' = false,
    hasSubmission' = false,
    lastSubmitHandleGen' = 0,
    lastSubmitActiveGen' = 0,
    staleCallbackRefused' = false,
  }

  action bindWebgpuStartup = all {
    startupPhase == 0,
    startupPhase' = 1,
    wgpuCanvasId' = 1,
    wglCanvasId' = wglCanvasId,
    backend' = backend,
    deviceLive' = deviceLive,
    activeGen' = activeGen,
    activeScene' = activeScene,
    activeClip' = activeClip,
    activeTime' = activeTime,
    activeBone' = activeBone,
    activeCamera' = activeCamera,
    activeFocus' = activeFocus,
    snapScene' = snapScene,
    snapClip' = snapClip,
    snapTime' = snapTime,
    snapBone' = snapBone,
    snapCamera' = snapCamera,
    snapFocus' = snapFocus,
    recoveredViaWebgl2' = recoveredViaWebgl2,
    hasSubmission' = hasSubmission,
    lastSubmitHandleGen' = lastSubmitHandleGen,
    lastSubmitActiveGen' = lastSubmitActiveGen,
    staleCallbackRefused' = staleCallbackRefused,
  }

  action injectWebgpuStartupFailure = all {
    startupPhase == 1,
    startupPhase' = 2,
    wgpuCanvasId' = wgpuCanvasId,
    wglCanvasId' = wglCanvasId,
    backend' = backend,
    deviceLive' = deviceLive,
    activeGen' = activeGen,
    activeScene' = activeScene,
    activeClip' = activeClip,
    activeTime' = activeTime,
    activeBone' = activeBone,
    activeCamera' = activeCamera,
    activeFocus' = activeFocus,
    snapScene' = snapScene,
    snapClip' = snapClip,
    snapTime' = snapTime,
    snapBone' = snapBone,
    snapCamera' = snapCamera,
    snapFocus' = snapFocus,
    recoveredViaWebgl2' = recoveredViaWebgl2,
    hasSubmission' = hasSubmission,
    lastSubmitHandleGen' = lastSubmitHandleGen,
    lastSubmitActiveGen' = lastSubmitActiveGen,
    staleCallbackRefused' = staleCallbackRefused,
  }

  action startupFallbackToWebgl2 = all {
    startupPhase == 2,
    startupPhase' = 3,
    wgpuCanvasId' = wgpuCanvasId,
    wglCanvasId' = wgpuCanvasId + 1,
    backend' = backend,
    deviceLive' = deviceLive,
    activeGen' = activeGen,
    activeScene' = activeScene,
    activeClip' = activeClip,
    activeTime' = activeTime,
    activeBone' = activeBone,
    activeCamera' = activeCamera,
    activeFocus' = activeFocus,
    snapScene' = snapScene,
    snapClip' = snapClip,
    snapTime' = snapTime,
    snapBone' = snapBone,
    snapCamera' = snapCamera,
    snapFocus' = snapFocus,
    recoveredViaWebgl2' = recoveredViaWebgl2,
    hasSubmission' = hasSubmission,
    lastSubmitHandleGen' = lastSubmitHandleGen,
    lastSubmitActiveGen' = lastSubmitActiveGen,
    staleCallbackRefused' = staleCallbackRefused,
  }

  action advancePlaybackSample = all {
    deviceLive,
    activeTime < 3,
    startupPhase' = startupPhase,
    wgpuCanvasId' = wgpuCanvasId,
    wglCanvasId' = wglCanvasId,
    backend' = backend,
    deviceLive' = deviceLive,
    activeGen' = activeGen,
    activeScene' = activeScene,
    activeClip' = activeClip,
    activeTime' = activeTime + 1,
    activeBone' = activeBone,
    activeCamera' = activeCamera,
    activeFocus' = activeFocus,
    snapScene' = snapScene,
    snapClip' = snapClip,
    snapTime' = activeTime + 1,
    snapBone' = snapBone,
    snapCamera' = snapCamera,
    snapFocus' = snapFocus,
    recoveredViaWebgl2' = recoveredViaWebgl2,
    hasSubmission' = hasSubmission,
    lastSubmitHandleGen' = lastSubmitHandleGen,
    lastSubmitActiveGen' = lastSubmitActiveGen,
    staleCallbackRefused' = staleCallbackRefused,
  }

  action observeNativeDeviceLoss = all {
    deviceLive,
    backend == 1,
    activeGen < 3,
    startupPhase' = startupPhase,
    wgpuCanvasId' = wgpuCanvasId,
    wglCanvasId' = wglCanvasId,
    backend' = backend,
    deviceLive' = false,
    activeGen' = activeGen + 1,
    activeScene' = activeScene,
    activeClip' = activeClip,
    activeTime' = activeTime,
    activeBone' = activeBone,
    activeCamera' = activeCamera,
    activeFocus' = activeFocus,
    snapScene' = snapScene,
    snapClip' = snapClip,
    snapTime' = snapTime,
    snapBone' = snapBone,
    snapCamera' = snapCamera,
    snapFocus' = snapFocus,
    recoveredViaWebgl2' = recoveredViaWebgl2,
    hasSubmission' = hasSubmission,
    lastSubmitHandleGen' = lastSubmitHandleGen,
    lastSubmitActiveGen' = lastSubmitActiveGen,
    staleCallbackRefused' = staleCallbackRefused,
  }

  action recoverViaWebgl2 = all {
    not(deviceLive),
    backend == 1,
    startupPhase' = startupPhase,
    wgpuCanvasId' = wgpuCanvasId,
    wglCanvasId' = wglCanvasId,
    backend' = 2,
    deviceLive' = true,
    activeGen' = activeGen,
    activeScene' = snapScene,
    activeClip' = snapClip,
    activeTime' = snapTime,
    activeBone' = snapBone,
    activeCamera' = snapCamera,
    activeFocus' = snapFocus,
    snapScene' = snapScene,
    snapClip' = snapClip,
    snapTime' = snapTime,
    snapBone' = snapBone,
    snapCamera' = snapCamera,
    snapFocus' = snapFocus,
    recoveredViaWebgl2' = true,
    hasSubmission' = hasSubmission,
    lastSubmitHandleGen' = lastSubmitHandleGen,
    lastSubmitActiveGen' = lastSubmitActiveGen,
    staleCallbackRefused' = staleCallbackRefused,
  }

  action submitCurrentHandle = all {
    deviceLive,
    startupPhase' = startupPhase,
    wgpuCanvasId' = wgpuCanvasId,
    wglCanvasId' = wglCanvasId,
    backend' = backend,
    deviceLive' = deviceLive,
    activeGen' = activeGen,
    activeScene' = activeScene,
    activeClip' = activeClip,
    activeTime' = activeTime,
    activeBone' = activeBone,
    activeCamera' = activeCamera,
    activeFocus' = activeFocus,
    snapScene' = snapScene,
    snapClip' = snapClip,
    snapTime' = snapTime,
    snapBone' = snapBone,
    snapCamera' = snapCamera,
    snapFocus' = snapFocus,
    recoveredViaWebgl2' = recoveredViaWebgl2,
    hasSubmission' = true,
    lastSubmitHandleGen' = activeGen,
    lastSubmitActiveGen' = activeGen,
    staleCallbackRefused' = staleCallbackRefused,
  }

  action deliverStaleCallback = {
    val cbGen = 1
    val admit = cbGen == activeGen
    all {
      activeGen >= 2,
      not(staleCallbackRefused),
      startupPhase' = startupPhase,
      wgpuCanvasId' = wgpuCanvasId,
      wglCanvasId' = wglCanvasId,
      backend' = backend,
      deviceLive' = deviceLive,
      activeGen' = activeGen,
      activeScene' = activeScene,
      activeClip' = activeClip,
      activeTime' = activeTime,
      activeBone' = activeBone,
      activeCamera' = activeCamera,
      activeFocus' = activeFocus,
      snapScene' = snapScene,
      snapClip' = snapClip,
      snapTime' = snapTime,
      snapBone' = snapBone,
      snapCamera' = snapCamera,
      snapFocus' = snapFocus,
      recoveredViaWebgl2' = recoveredViaWebgl2,
      hasSubmission' = if (admit) true else hasSubmission,
      lastSubmitHandleGen' = if (admit) cbGen else lastSubmitHandleGen,
      lastSubmitActiveGen' = if (admit) activeGen else lastSubmitActiveGen,
      staleCallbackRefused' = if (admit) staleCallbackRefused else true,
    }
  }

  action idle = all {
    startupPhase' = startupPhase,
    wgpuCanvasId' = wgpuCanvasId,
    wglCanvasId' = wglCanvasId,
    backend' = backend,
    deviceLive' = deviceLive,
    activeGen' = activeGen,
    activeScene' = activeScene,
    activeClip' = activeClip,
    activeTime' = activeTime,
    activeBone' = activeBone,
    activeCamera' = activeCamera,
    activeFocus' = activeFocus,
    snapScene' = snapScene,
    snapClip' = snapClip,
    snapTime' = snapTime,
    snapBone' = snapBone,
    snapCamera' = snapCamera,
    snapFocus' = snapFocus,
    recoveredViaWebgl2' = recoveredViaWebgl2,
    hasSubmission' = hasSubmission,
    lastSubmitHandleGen' = lastSubmitHandleGen,
    lastSubmitActiveGen' = lastSubmitActiveGen,
    staleCallbackRefused' = staleCallbackRefused,
  }

  action step = any {
    bindWebgpuStartup,
    injectWebgpuStartupFailure,
    startupFallbackToWebgl2,
    advancePlaybackSample,
    observeNativeDeviceLoss,
    recoverViaWebgl2,
    submitCurrentHandle,
    deliverStaleCallback,
    idle,
  }

  val inv_recovery_preserves_snapshot =
    activeScene == snapScene and
    activeClip == snapClip and
    activeTime == snapTime and
    activeBone == snapBone and
    activeCamera == snapCamera and
    activeFocus == snapFocus

  val inv_submitted_handles_are_current =
    hasSubmission implies (
      lastSubmitHandleGen == lastSubmitActiveGen and
      lastSubmitHandleGen >= 1
    )

  val inv_startup_fallback_replaces_bound_canvas =
    (startupPhase == 3 and wgpuCanvasId > 0) implies (
      wglCanvasId != wgpuCanvasId and wglCanvasId > 0
    )

  val inv_all = and {
    inv_recovery_preserves_snapshot,
    inv_submitted_handles_are_current,
    inv_startup_fallback_replaces_bound_canvas,
  }

  val wit_gpu_lifecycle =
    startupPhase == 3 and
    wglCanvasId != wgpuCanvasId and
    recoveredViaWebgl2 and
    activeTime >= 1 and
    activeClip == snapClip and
    staleCallbackRefused and
    hasSubmission and
    lastSubmitHandleGen == lastSubmitActiveGen

  val not_wit_gpu_lifecycle = not(wit_gpu_lifecycle)
}
