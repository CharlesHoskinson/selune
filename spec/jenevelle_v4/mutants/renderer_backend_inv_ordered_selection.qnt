// Jenevelle v4 RendererBackendModel (SWB4-025).
// Covers: ordered fallback availability relation (WebGPU -> WebGL2 -> StaticStep)
// and static fallback checkpoint/reason readiness.
// Out of scope: GPU adapter probing APIs and actual shader compilation.
module renderer_backend {
  pure val defect = 1

  // Backend codes: 0 = Uninitialized, 1 = WebGPU, 2 = WebGL2, 3 = StaticStep
  type BackendState = {
    webgpuAvail: bool,
    webgl2Avail: bool,
    started: bool,
    selected: int,
    staticCheckpointReady: bool,
    fallbackReasonRecorded: bool,
    everUsedWebGL2: bool
  }

  var s: BackendState

  pure def orderedChoice(wgpu: bool, wgl2: bool): int =
    if (wgpu) 1 else if (wgl2) 2 else 3

  action init = s' = {
    webgpuAvail: true,
    webgl2Avail: true,
    started: false,
    selected: 0,
    staticCheckpointReady: true,
    fallbackReasonRecorded: false,
    everUsedWebGL2: false
  }

  action probeWebGL2Only = all {
    not(s.started),
    s' = s.with("webgpuAvail", false).with("webgl2Avail", true)
  }

  action probeNoGpu = all {
    not(s.started),
    s' = s.with("webgpuAvail", false).with("webgl2Avail", false)
  }

  action startRenderer = all {
    not(s.started),
    val sel = if (defect == 1 and s.webgpuAvail and s.webgl2Avail) 2 else orderedChoice(s.webgpuAvail, s.webgl2Avail)
    val reasonOk = if (sel == 3) (defect != 2) else false
    val ckptOk = if (sel == 3) (defect != 2) else true
    s' = s.with("started", true)
          .with("selected", sel)
          .with("fallbackReasonRecorded", reasonOk)
          .with("staticCheckpointReady", ckptOk)
          .with("everUsedWebGL2", s.everUsedWebGL2 or sel == 2)
  }

  action degradeWebGPU = all {
    s.started,
    s.webgpuAvail,
    val sel = orderedChoice(false, s.webgl2Avail)
    val reasonOk = if (sel == 3) (defect != 2) else false
    val ckptOk = if (sel == 3) (defect != 2) else true
    s' = s.with("webgpuAvail", false)
          .with("selected", sel)
          .with("fallbackReasonRecorded", reasonOk)
          .with("staticCheckpointReady", ckptOk)
          .with("everUsedWebGL2", s.everUsedWebGL2 or sel == 2)
  }

  action degradeWebGL2 = all {
    s.started,
    s.webgl2Avail,
    val sel = orderedChoice(s.webgpuAvail, false)
    val reasonOk = if (sel == 3) (defect != 2) else false
    val ckptOk = if (sel == 3) (defect != 2) else true
    s' = s.with("webgl2Avail", false)
          .with("selected", sel)
          .with("fallbackReasonRecorded", reasonOk)
          .with("staticCheckpointReady", ckptOk)
  }

  action idle = s' = s

  action step = any {
    probeWebGL2Only,
    probeNoGpu,
    startRenderer,
    degradeWebGPU,
    degradeWebGL2,
    idle
  }

  val inv_ordered_selection = s.started implies (s.selected == orderedChoice(s.webgpuAvail, s.webgl2Avail))
  val inv_static_fallback_ready = (s.started and s.selected == 3) implies (s.staticCheckpointReady and s.fallbackReasonRecorded)
  val inv_all = and { inv_ordered_selection, inv_static_fallback_ready }
  val wit_fallback_chain = s.started and s.selected == 3 and s.everUsedWebGL2 and s.staticCheckpointReady and s.fallbackReasonRecorded
  val not_wit_fallback_chain = not(wit_fallback_chain)
}
