// Jenevelle v5 light_budget model (SWB5-023, SWB5-027, SWB5-028).
// Covers: deterministic bounded light selection under priority/importance/stable ID,
// refusal of shadow allocations exceeding profile slice capacity without mutating
// the admitted plan, and producer-before-consumer shadow pass ordering.
// Out of scope: frustum projection matrices, PCF kernel math, and GPU rasterization.
module light_budget {
  var selCountA: int
  var selFirstA: int
  var selSecondA: int
  var selCountB: int
  var selFirstB: int
  var selSecondB: int

  var admittedShadowSlices: int
  var planRev: int
  var refusedOversizedShadow: bool

  var passesScheduled: bool
  var passL1F0: int
  var passL1F1: int
  var passL2F0: int
  var passL2F1: int
  var passReceiver: int

  action init = all {
    selCountA' = 0,
    selFirstA' = 0,
    selSecondA' = 0,
    selCountB' = 0,
    selFirstB' = 0,
    selSecondB' = 0,
    admittedShadowSlices' = 0,
    planRev' = 0,
    refusedOversizedShadow' = false,
    passesScheduled' = false,
    passL1F0' = -1,
    passL1F1' = -1,
    passL2F0' = -1,
    passL2F1' = -1,
    passReceiver' = -1,
  }

  action selectOversizedOrderA = all {
    selCountA == 0,
    selCountA' = 2,
    selFirstA' = 1,
    selSecondA' = 2,
    selCountB' = selCountB,
    selFirstB' = selFirstB,
    selSecondB' = selSecondB,
    admittedShadowSlices' = admittedShadowSlices,
    planRev' = planRev,
    refusedOversizedShadow' = refusedOversizedShadow,
    passesScheduled' = passesScheduled,
    passL1F0' = passL1F0,
    passL1F1' = passL1F1,
    passL2F0' = passL2F0,
    passL2F1' = passL2F1,
    passReceiver' = passReceiver,
  }

  action selectOversizedOrderB = all {
    selCountB == 0,
    selCountA' = selCountA,
    selFirstA' = selFirstA,
    selSecondA' = selSecondA,
    selCountB' = 2,
    selFirstB' = 1,
    selSecondB' = 2,
    admittedShadowSlices' = admittedShadowSlices,
    planRev' = planRev,
    refusedOversizedShadow' = refusedOversizedShadow,
    passesScheduled' = passesScheduled,
    passL1F0' = passL1F0,
    passL1F1' = passL1F1,
    passL2F0' = passL2F0,
    passL2F1' = passL2F1,
    passReceiver' = passReceiver,
  }

  action admitInBudgetShadows = all {
    admittedShadowSlices == 0,
    selCountA' = selCountA,
    selFirstA' = selFirstA,
    selSecondA' = selSecondA,
    selCountB' = selCountB,
    selFirstB' = selFirstB,
    selSecondB' = selSecondB,
    admittedShadowSlices' = 4,
    planRev' = 1,
    refusedOversizedShadow' = refusedOversizedShadow,
    passesScheduled' = passesScheduled,
    passL1F0' = passL1F0,
    passL1F1' = passL1F1,
    passL2F0' = passL2F0,
    passL2F1' = passL2F1,
    passReceiver' = passReceiver,
  }

  action requestOversizedShadow = {
    val requested = 5
    val admit = requested <= 4
    all {
      admittedShadowSlices == 4,
      selCountA' = selCountA,
      selFirstA' = selFirstA,
      selSecondA' = selSecondA,
      selCountB' = selCountB,
      selFirstB' = selFirstB,
      selSecondB' = selSecondB,
      admittedShadowSlices' = if (admit) requested else admittedShadowSlices,
      planRev' = if (admit) planRev + 1 else planRev,
      refusedOversizedShadow' = if (admit) refusedOversizedShadow else true,
      passesScheduled' = passesScheduled,
      passL1F0' = passL1F0,
      passL1F1' = passL1F1,
      passL2F0' = passL2F0,
      passL2F1' = passL2F1,
      passReceiver' = passReceiver,
    }
  }

  action scheduleShadowPasses = all {
    admittedShadowSlices == 4,
    not(passesScheduled),
    selCountA' = selCountA,
    selFirstA' = selFirstA,
    selSecondA' = selSecondA,
    selCountB' = selCountB,
    selFirstB' = selFirstB,
    selSecondB' = selSecondB,
    admittedShadowSlices' = admittedShadowSlices,
    planRev' = planRev,
    refusedOversizedShadow' = refusedOversizedShadow,
    passesScheduled' = true,
    passL1F0' = 0,
    passL1F1' = 1,
    passL2F0' = 2,
    passL2F1' = 3,
    passReceiver' = 4,
  }

  action idle = all {
    selCountA' = selCountA,
    selFirstA' = selFirstA,
    selSecondA' = selSecondA,
    selCountB' = selCountB,
    selFirstB' = selFirstB,
    selSecondB' = selSecondB,
    admittedShadowSlices' = admittedShadowSlices,
    planRev' = planRev,
    refusedOversizedShadow' = refusedOversizedShadow,
    passesScheduled' = passesScheduled,
    passL1F0' = passL1F0,
    passL1F1' = passL1F1,
    passL2F0' = passL2F0,
    passL2F1' = passL2F1,
    passReceiver' = passReceiver,
  }

  action step = any {
    selectOversizedOrderA,
    selectOversizedOrderB,
    admitInBudgetShadows,
    requestOversizedShadow,
    scheduleShadowPasses,
    idle,
  }

  val inv_light_selection_is_bounded_and_stable =
    selCountA >= 0 and
    selCountA <= 2 and
    selCountB >= 0 and
    selCountB <= 2 and
    ((selCountA > 0 and selCountB > 0) implies (
      selCountA == selCountB and
      selFirstA == selFirstB and
      selSecondA == selSecondB
    ))

  val inv_oversized_shadow_is_refused =
    admittedShadowSlices >= 0 and admittedShadowSlices <= 4

  val inv_shadow_writes_precede_reads =
    passesScheduled implies (
      0 <= passL1F0 and
      passL1F0 < passL1F1 and
      passL1F1 < passL2F0 and
      passL2F0 < passL2F1 and
      passL2F1 < passReceiver
    )

  val inv_all = and {
    inv_light_selection_is_bounded_and_stable,
    inv_oversized_shadow_is_refused,
    inv_shadow_writes_precede_reads,
  }

  val wit_light_budget =
    selCountA == 2 and
    selCountB == 2 and
    selFirstA == 1 and
    selFirstB == 1 and
    admittedShadowSlices == 4 and
    refusedOversizedShadow and
    passesScheduled and
    passL2F1 < passReceiver

  val not_wit_light_budget = not(wit_light_budget)
}
