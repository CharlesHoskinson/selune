// Jenevelle v5 progressive_startup model (SWB5-123).
// Covers: semantic checkpoint delivery in the first response and ordering of
// deferred GPU/shader/WASM heavy work strictly after semantic paint and control hydration.
// Out of scope: Brotli bundle byte counts (measured L0 in SWB5-124) and CSS tokens.
module progressive_startup {
  var checkpointServed: bool
  var semanticPainted: bool
  var controlsHydrated: bool
  var deferredShaderTriggered: bool
  var heavyWorkStarted: bool

  action init = all {
    checkpointServed' = true,
    semanticPainted' = false,
    controlsHydrated' = false,
    deferredShaderTriggered' = false,
    heavyWorkStarted' = false,
  }

  action paintSemantic = all {
    checkpointServed,
    not(semanticPainted),
    checkpointServed' = checkpointServed,
    semanticPainted' = true,
    controlsHydrated' = controlsHydrated,
    deferredShaderTriggered' = deferredShaderTriggered,
    heavyWorkStarted' = heavyWorkStarted,
  }

  action hydrateControls = all {
    semanticPainted,
    not(controlsHydrated),
    checkpointServed' = checkpointServed,
    semanticPainted' = semanticPainted,
    controlsHydrated' = true,
    deferredShaderTriggered' = deferredShaderTriggered,
    heavyWorkStarted' = heavyWorkStarted,
  }

  action triggerDeferredShader = all {
    checkpointServed,
    semanticPainted,
    controlsHydrated,
    not(deferredShaderTriggered),
    checkpointServed' = checkpointServed,
    semanticPainted' = semanticPainted,
    controlsHydrated' = controlsHydrated,
    deferredShaderTriggered' = true,
    heavyWorkStarted' = true,
  }

  action idle = all {
    checkpointServed' = checkpointServed,
    semanticPainted' = semanticPainted,
    controlsHydrated' = controlsHydrated,
    deferredShaderTriggered' = deferredShaderTriggered,
    heavyWorkStarted' = heavyWorkStarted,
  }

  action step = any {
    paintSemantic,
    hydrateControls,
    triggerDeferredShader,
    idle,
  }

  val inv_gpu_work_follows_hydration =
    checkpointServed and
    ((deferredShaderTriggered or heavyWorkStarted) implies (semanticPainted and controlsHydrated))

  val inv_all = inv_gpu_work_follows_hydration

  val wit_progressive_startup =
    checkpointServed and
    semanticPainted and
    controlsHydrated and
    deferredShaderTriggered and
    heavyWorkStarted

  val not_wit_progressive_startup = not(wit_progressive_startup)
}
