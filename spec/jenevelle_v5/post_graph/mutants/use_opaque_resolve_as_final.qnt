// Jenevelle v5 post_graph model (SWB5-061, SWB5-062, SWB5-063, SWB5-072).
// Covers: capability-gated HDR/degraded profile selection, MSAA opaque snapshot +
// single-sample SSAO replay + foreground depth preservation + final resolve order,
// refusal of unresolved/cyclic/feedback graphs, and size/device-generation-bound targets.
// Out of scope: bloom pyramid kernels, tonemapper curves, and GPU shader execution.
module post_graph {
  var capRenderable: bool
  var capFilterable: bool
  var capResolvable: bool
  var capFboComplete: bool
  // 1 = hdr_full, 2 = degraded_ldr
  var selectedProfile: int
  var observedDegrade: bool

  var msaaEnabled: bool
  var opaqueResolved: bool
  var ssaoSingleSampleReplayed: bool
  var foregroundKeptMsaaDepth: bool
  var finalResolved: bool
  // 0 = none, 1 = opaque_snapshot, 2 = final_resolve
  var postReadTarget: int

  var activeGraphAcyclic: bool
  var activeGraphReadsResolved: bool
  var activeGraphHasFeedback: bool
  var feedbackRefused: bool

  var curSizeGen: int
  var curDevGen: int
  var activeTargetSizeGen: int
  var activeTargetDevGen: int
  var activeTargetComplete: bool
  var staleTargetRefused: bool

  action init = all {
    capRenderable' = true,
    capFilterable' = true,
    capResolvable' = true,
    capFboComplete' = true,
    selectedProfile' = 1,
    observedDegrade' = false,
    msaaEnabled' = true,
    opaqueResolved' = false,
    ssaoSingleSampleReplayed' = false,
    foregroundKeptMsaaDepth' = false,
    finalResolved' = false,
    postReadTarget' = 0,
    activeGraphAcyclic' = true,
    activeGraphReadsResolved' = true,
    activeGraphHasFeedback' = false,
    feedbackRefused' = false,
    curSizeGen' = 1,
    curDevGen' = 1,
    activeTargetSizeGen' = 1,
    activeTargetDevGen' = 1,
    activeTargetComplete' = true,
    staleTargetRefused' = false,
  }

  action degradeOnMissingRenderable = {
    val nextRenderable = false
    val hdrOk = nextRenderable and capFilterable and capResolvable and capFboComplete
    all {
      capRenderable,
      capRenderable' = nextRenderable,
      capFilterable' = capFilterable,
      capResolvable' = capResolvable,
      capFboComplete' = capFboComplete,
      selectedProfile' = if (hdrOk) 1 else 2,
      observedDegrade' = true,
      msaaEnabled' = msaaEnabled,
      opaqueResolved' = opaqueResolved,
      ssaoSingleSampleReplayed' = ssaoSingleSampleReplayed,
      foregroundKeptMsaaDepth' = foregroundKeptMsaaDepth,
      finalResolved' = finalResolved,
      postReadTarget' = postReadTarget,
      activeGraphAcyclic' = activeGraphAcyclic,
      activeGraphReadsResolved' = activeGraphReadsResolved,
      activeGraphHasFeedback' = activeGraphHasFeedback,
      feedbackRefused' = feedbackRefused,
      curSizeGen' = curSizeGen,
      curDevGen' = curDevGen,
      activeTargetSizeGen' = activeTargetSizeGen,
      activeTargetDevGen' = activeTargetDevGen,
      activeTargetComplete' = activeTargetComplete,
      staleTargetRefused' = staleTargetRefused,
    }
  }

  action resolveOpaqueSnapshot = all {
    not(opaqueResolved),
    capRenderable' = capRenderable,
    capFilterable' = capFilterable,
    capResolvable' = capResolvable,
    capFboComplete' = capFboComplete,
    selectedProfile' = selectedProfile,
    observedDegrade' = observedDegrade,
    msaaEnabled' = msaaEnabled,
    opaqueResolved' = true,
    ssaoSingleSampleReplayed' = ssaoSingleSampleReplayed,
    foregroundKeptMsaaDepth' = foregroundKeptMsaaDepth,
    finalResolved' = finalResolved,
    postReadTarget' = postReadTarget,
    activeGraphAcyclic' = activeGraphAcyclic,
    activeGraphReadsResolved' = activeGraphReadsResolved,
    activeGraphHasFeedback' = activeGraphHasFeedback,
    feedbackRefused' = feedbackRefused,
    curSizeGen' = curSizeGen,
    curDevGen' = curDevGen,
    activeTargetSizeGen' = activeTargetSizeGen,
    activeTargetDevGen' = activeTargetDevGen,
    activeTargetComplete' = activeTargetComplete,
    staleTargetRefused' = staleTargetRefused,
  }

  action replaySsaoAndDrawForeground = all {
    opaqueResolved,
    not(foregroundKeptMsaaDepth),
    capRenderable' = capRenderable,
    capFilterable' = capFilterable,
    capResolvable' = capResolvable,
    capFboComplete' = capFboComplete,
    selectedProfile' = selectedProfile,
    observedDegrade' = observedDegrade,
    msaaEnabled' = msaaEnabled,
    opaqueResolved' = opaqueResolved,
    ssaoSingleSampleReplayed' = true,
    foregroundKeptMsaaDepth' = true,
    finalResolved' = finalResolved,
    postReadTarget' = postReadTarget,
    activeGraphAcyclic' = activeGraphAcyclic,
    activeGraphReadsResolved' = activeGraphReadsResolved,
    activeGraphHasFeedback' = activeGraphHasFeedback,
    feedbackRefused' = feedbackRefused,
    curSizeGen' = curSizeGen,
    curDevGen' = curDevGen,
    activeTargetSizeGen' = activeTargetSizeGen,
    activeTargetDevGen' = activeTargetDevGen,
    activeTargetComplete' = activeTargetComplete,
    staleTargetRefused' = staleTargetRefused,
  }

  action resolveFinalAndRunPost = all {
    foregroundKeptMsaaDepth,
    ssaoSingleSampleReplayed,
    not(finalResolved),
    capRenderable' = capRenderable,
    capFilterable' = capFilterable,
    capResolvable' = capResolvable,
    capFboComplete' = capFboComplete,
    selectedProfile' = selectedProfile,
    observedDegrade' = observedDegrade,
    msaaEnabled' = msaaEnabled,
    opaqueResolved' = opaqueResolved,
    ssaoSingleSampleReplayed' = ssaoSingleSampleReplayed,
    foregroundKeptMsaaDepth' = foregroundKeptMsaaDepth,
    finalResolved' = false,
    postReadTarget' = 1,
    activeGraphAcyclic' = activeGraphAcyclic,
    activeGraphReadsResolved' = activeGraphReadsResolved,
    activeGraphHasFeedback' = activeGraphHasFeedback,
    feedbackRefused' = feedbackRefused,
    curSizeGen' = curSizeGen,
    curDevGen' = curDevGen,
    activeTargetSizeGen' = activeTargetSizeGen,
    activeTargetDevGen' = activeTargetDevGen,
    activeTargetComplete' = activeTargetComplete,
    staleTargetRefused' = staleTargetRefused,
  }

  action attemptFeedbackEdge = {
    val candidateHasFeedback = true
    val admit = not(candidateHasFeedback)
    all {
      not(feedbackRefused),
      capRenderable' = capRenderable,
      capFilterable' = capFilterable,
      capResolvable' = capResolvable,
      capFboComplete' = capFboComplete,
      selectedProfile' = selectedProfile,
      observedDegrade' = observedDegrade,
      msaaEnabled' = msaaEnabled,
      opaqueResolved' = opaqueResolved,
      ssaoSingleSampleReplayed' = ssaoSingleSampleReplayed,
      foregroundKeptMsaaDepth' = foregroundKeptMsaaDepth,
      finalResolved' = finalResolved,
      postReadTarget' = postReadTarget,
      activeGraphAcyclic' = activeGraphAcyclic,
      activeGraphReadsResolved' = activeGraphReadsResolved,
      activeGraphHasFeedback' = if (admit) candidateHasFeedback else activeGraphHasFeedback,
      feedbackRefused' = if (admit) feedbackRefused else true,
      curSizeGen' = curSizeGen,
      curDevGen' = curDevGen,
      activeTargetSizeGen' = activeTargetSizeGen,
      activeTargetDevGen' = activeTargetDevGen,
      activeTargetComplete' = activeTargetComplete,
      staleTargetRefused' = staleTargetRefused,
    }
  }

  action resizeAndInstallTargets = all {
    curSizeGen < 3,
    capRenderable' = capRenderable,
    capFilterable' = capFilterable,
    capResolvable' = capResolvable,
    capFboComplete' = capFboComplete,
    selectedProfile' = selectedProfile,
    observedDegrade' = observedDegrade,
    msaaEnabled' = msaaEnabled,
    opaqueResolved' = opaqueResolved,
    ssaoSingleSampleReplayed' = ssaoSingleSampleReplayed,
    foregroundKeptMsaaDepth' = foregroundKeptMsaaDepth,
    finalResolved' = finalResolved,
    postReadTarget' = postReadTarget,
    activeGraphAcyclic' = activeGraphAcyclic,
    activeGraphReadsResolved' = activeGraphReadsResolved,
    activeGraphHasFeedback' = activeGraphHasFeedback,
    feedbackRefused' = feedbackRefused,
    curSizeGen' = curSizeGen + 1,
    curDevGen' = curDevGen,
    activeTargetSizeGen' = curSizeGen + 1,
    activeTargetDevGen' = curDevGen,
    activeTargetComplete' = true,
    staleTargetRefused' = staleTargetRefused,
  }

  action deliverStaleTargetSet = {
    val lateSizeGen = 1
    val admit = lateSizeGen == curSizeGen
    all {
      curSizeGen >= 2,
      not(staleTargetRefused),
      capRenderable' = capRenderable,
      capFilterable' = capFilterable,
      capResolvable' = capResolvable,
      capFboComplete' = capFboComplete,
      selectedProfile' = selectedProfile,
      observedDegrade' = observedDegrade,
      msaaEnabled' = msaaEnabled,
      opaqueResolved' = opaqueResolved,
      ssaoSingleSampleReplayed' = ssaoSingleSampleReplayed,
      foregroundKeptMsaaDepth' = foregroundKeptMsaaDepth,
      finalResolved' = finalResolved,
      postReadTarget' = postReadTarget,
      activeGraphAcyclic' = activeGraphAcyclic,
      activeGraphReadsResolved' = activeGraphReadsResolved,
      activeGraphHasFeedback' = activeGraphHasFeedback,
      feedbackRefused' = feedbackRefused,
      curSizeGen' = curSizeGen,
      curDevGen' = curDevGen,
      activeTargetSizeGen' = if (admit) lateSizeGen else activeTargetSizeGen,
      activeTargetDevGen' = activeTargetDevGen,
      activeTargetComplete' = activeTargetComplete,
      staleTargetRefused' = if (admit) staleTargetRefused else true,
    }
  }

  action idle = all {
    capRenderable' = capRenderable,
    capFilterable' = capFilterable,
    capResolvable' = capResolvable,
    capFboComplete' = capFboComplete,
    selectedProfile' = selectedProfile,
    observedDegrade' = observedDegrade,
    msaaEnabled' = msaaEnabled,
    opaqueResolved' = opaqueResolved,
    ssaoSingleSampleReplayed' = ssaoSingleSampleReplayed,
    foregroundKeptMsaaDepth' = foregroundKeptMsaaDepth,
    finalResolved' = finalResolved,
    postReadTarget' = postReadTarget,
    activeGraphAcyclic' = activeGraphAcyclic,
    activeGraphReadsResolved' = activeGraphReadsResolved,
    activeGraphHasFeedback' = activeGraphHasFeedback,
    feedbackRefused' = feedbackRefused,
    curSizeGen' = curSizeGen,
    curDevGen' = curDevGen,
    activeTargetSizeGen' = activeTargetSizeGen,
    activeTargetDevGen' = activeTargetDevGen,
    activeTargetComplete' = activeTargetComplete,
    staleTargetRefused' = staleTargetRefused,
  }

  action step = any {
    degradeOnMissingRenderable,
    resolveOpaqueSnapshot,
    replaySsaoAndDrawForeground,
    resolveFinalAndRunPost,
    attemptFeedbackEdge,
    resizeAndInstallTargets,
    deliverStaleTargetSet,
    idle,
  }

  val inv_selected_profile_is_supported =
    (selectedProfile == 1) implies (
      capRenderable and capFilterable and capResolvable and capFboComplete
    )

  val inv_post_reads_final_resolve =
    (msaaEnabled and postReadTarget > 0) implies (
      postReadTarget == 2 and
      finalResolved and
      foregroundKeptMsaaDepth and
      ssaoSingleSampleReplayed
    )

  val inv_graph_refuses_invalid_edges =
    activeGraphAcyclic and
    activeGraphReadsResolved and
    not(activeGraphHasFeedback)

  val inv_targets_share_generation =
    activeTargetComplete and
    activeTargetSizeGen == curSizeGen and
    activeTargetDevGen == curDevGen

  val inv_all = and {
    inv_selected_profile_is_supported,
    inv_post_reads_final_resolve,
    inv_graph_refuses_invalid_edges,
    inv_targets_share_generation,
  }

  val wit_post_graph =
    observedDegrade and
    selectedProfile == 2 and
    postReadTarget == 2 and
    finalResolved and
    ssaoSingleSampleReplayed and
    feedbackRefused and
    curSizeGen >= 2 and
    staleTargetRefused and
    activeTargetSizeGen == curSizeGen

  val not_wit_post_graph = not(wit_post_graph)
}
