// Jenevelle v5 environment_publication model (SWB5-045, SWB5-046, SWB5-047).
// Covers: atomic complete baked environment publication matching the current
// generation key, deterministic analytic hemisphere fallback when no HDR bake is
// admitted, and pre-allocation byte-budget refusal.
// Out of scope: RGBE scanline math, GGX prefilter kernels, and GPU cube upload.
module environment_publication {
  var curGen: int
  var envSettled: bool
  // 0 = blank, 1 = analytic_hemisphere, 2 = baked_hdr
  var activeEnvKind: int
  var activeBakeGen: int
  var activeBakeComplete: bool
  var staleDeliveredRefused: bool
  var malformedHdrRefused: bool
  var allocatedBakeBytes: int
  var overBudgetRefused: bool

  action init = all {
    curGen' = 1,
    envSettled' = true,
    activeEnvKind' = 1,
    activeBakeGen' = 0,
    activeBakeComplete' = false,
    staleDeliveredRefused' = false,
    malformedHdrRefused' = false,
    allocatedBakeBytes' = 0,
    overBudgetRefused' = false,
  }

  action bootAbsentHdr = all {
    activeEnvKind != 2,
    curGen' = curGen,
    envSettled' = true,
    activeEnvKind' = 1,
    activeBakeGen' = 0,
    activeBakeComplete' = false,
    staleDeliveredRefused' = staleDeliveredRefused,
    malformedHdrRefused' = malformedHdrRefused,
    allocatedBakeBytes' = allocatedBakeBytes,
    overBudgetRefused' = overBudgetRefused,
  }

  action refuseMalformedHdr = all {
    activeEnvKind != 2,
    not(malformedHdrRefused),
    curGen' = curGen,
    envSettled' = envSettled,
    activeEnvKind' = activeEnvKind,
    activeBakeGen' = activeBakeGen,
    activeBakeComplete' = activeBakeComplete,
    staleDeliveredRefused' = staleDeliveredRefused,
    malformedHdrRefused' = true,
    allocatedBakeBytes' = allocatedBakeBytes,
    overBudgetRefused' = overBudgetRefused,
  }

  action admitInBudgetBake = all {
    allocatedBakeBytes == 0,
    curGen' = curGen,
    envSettled' = true,
    activeEnvKind' = 2,
    activeBakeGen' = curGen,
    activeBakeComplete' = true,
    staleDeliveredRefused' = staleDeliveredRefused,
    malformedHdrRefused' = malformedHdrRefused,
    allocatedBakeBytes' = 1024,
    overBudgetRefused' = overBudgetRefused,
  }

  action requestOverBudgetBake = {
    val requested = 1025
    val admit = requested <= 1025
    all {
      allocatedBakeBytes == 1024,
      not(overBudgetRefused),
      curGen' = curGen,
      envSettled' = envSettled,
      activeEnvKind' = activeEnvKind,
      activeBakeGen' = activeBakeGen,
      activeBakeComplete' = activeBakeComplete,
      staleDeliveredRefused' = staleDeliveredRefused,
      malformedHdrRefused' = malformedHdrRefused,
      allocatedBakeBytes' = if (admit) requested else allocatedBakeBytes,
      overBudgetRefused' = if (admit) overBudgetRefused else true,
    }
  }

  action advanceGenWithCompleteBake = all {
    activeEnvKind == 2,
    curGen < 3,
    curGen' = curGen + 1,
    envSettled' = true,
    activeEnvKind' = 2,
    activeBakeGen' = curGen + 1,
    activeBakeComplete' = true,
    staleDeliveredRefused' = staleDeliveredRefused,
    malformedHdrRefused' = malformedHdrRefused,
    allocatedBakeBytes' = allocatedBakeBytes,
    overBudgetRefused' = overBudgetRefused,
  }

  action deliverOlderBake = {
    val oldGen = 1
    val admit = oldGen == curGen
    all {
      activeEnvKind == 2,
      curGen >= 2,
      not(staleDeliveredRefused),
      curGen' = curGen,
      envSettled' = envSettled,
      activeEnvKind' = activeEnvKind,
      activeBakeGen' = if (admit) oldGen else activeBakeGen,
      activeBakeComplete' = activeBakeComplete,
      staleDeliveredRefused' = if (admit) staleDeliveredRefused else true,
      malformedHdrRefused' = malformedHdrRefused,
      allocatedBakeBytes' = allocatedBakeBytes,
      overBudgetRefused' = overBudgetRefused,
    }
  }

  action idle = all {
    curGen' = curGen,
    envSettled' = envSettled,
    activeEnvKind' = activeEnvKind,
    activeBakeGen' = activeBakeGen,
    activeBakeComplete' = activeBakeComplete,
    staleDeliveredRefused' = staleDeliveredRefused,
    malformedHdrRefused' = malformedHdrRefused,
    allocatedBakeBytes' = allocatedBakeBytes,
    overBudgetRefused' = overBudgetRefused,
  }

  action step = any {
    bootAbsentHdr,
    refuseMalformedHdr,
    admitInBudgetBake,
    requestOverBudgetBake,
    advanceGenWithCompleteBake,
    deliverOlderBake,
    idle,
  }

  val inv_active_environment_is_complete =
    (activeEnvKind == 2) implies (activeBakeGen == curGen and activeBakeComplete)

  val inv_absent_hdr_uses_analytic_environment =
    (envSettled and activeEnvKind != 2) implies (activeEnvKind == 1)

  val inv_oversized_environment_bake_is_refused =
    allocatedBakeBytes >= 0 and allocatedBakeBytes <= 1024

  val inv_all = and {
    inv_active_environment_is_complete,
    inv_absent_hdr_uses_analytic_environment,
    inv_oversized_environment_bake_is_refused,
  }

  val wit_environment_publication =
    malformedHdrRefused and
    overBudgetRefused and
    staleDeliveredRefused and
    activeEnvKind == 2 and
    curGen >= 2 and
    activeBakeGen == curGen and
    activeBakeComplete and
    allocatedBakeBytes == 1024

  val not_wit_environment_publication = not(wit_environment_publication)
}
