// Single-fault mutant for SWB6-031 (Qualified backend fallback selection)
// Fault: omits software-adapter exclusion in WebGPU qualification, accepting a
// software rasterizer WebGPU adapter instead of falling back to WebGL2.

module mut_swb6_031 {
  import renderer_lifecycle_core.* from "../renderer_lifecycle"

  var backend: BackendState

  // FAULT: omits not(p.webgpuSoftwareAdapter) check
  pure def selectBackendAllowSoftware(s: BackendState, p: HostProbe): BackendState =
    if (p.webgpuAvailable and p.webgpuDeviceOk) {
      {
        ...s,
        probed: true,
        probe: p,
        selected: BackendWebGPU,
        reason: ReasonNone,
        qualifiedHardwareEvidence: true,
      }
    } else {
      selectBackendValid(s, p)
    }

  action init: bool = backend' = initBackendState

  action step: bool = {
    nondet idx = hostProbeCatalog.keys().oneOf()
    backend' = selectBackendAllowSoftware(backend, hostProbeCatalog.get(idx))
  }

  val inv_swb6_031: bool = inv_swb6_031_ok(backend)
}
