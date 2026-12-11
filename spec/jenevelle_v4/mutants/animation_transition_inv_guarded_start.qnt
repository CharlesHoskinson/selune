// Jenevelle v4 AnimationTransitionModel (SWB4-004).
// Covers: guarded transition entry and bounded monotonic blend schedule completion.
// Out of scope: quaternion slerp arithmetic and vertex skinning deformation.
module animation_transition {
  pure val defect = 1
  pure val BLEND_STEPS = 4

  type AnimState = {
    activeClip: int,
    guardOpen: bool,
    blending: bool,
    blendStep: int,
    startedWithGuard: bool,
    reachedFullSchedule: bool
  }

  var s: AnimState

  action init = s' = {
    activeClip: 0,
    guardOpen: false,
    blending: false,
    blendStep: 0,
    startedWithGuard: false,
    reachedFullSchedule: false
  }

  action openGuard = all {
    not(s.guardOpen),
    s' = s.with("guardOpen", true)
  }

  action closeGuard = all {
    s.guardOpen,
    s' = s.with("guardOpen", false)
  }

  // Safe mode requires s.guardOpen before entering blend; defect == 1 omits guard check.
  action startTransition = all {
    s.activeClip == 0,
    not(s.blending),
    if (defect == 1) true else s.guardOpen,
    s' = s.with("blending", true)
          .with("blendStep", 0)
          .with("startedWithGuard", s.guardOpen)
          .with("reachedFullSchedule", false)
  }

  action advanceBlend = all {
    s.blending,
    s.blendStep < BLEND_STEPS,
    s' = s.with("blendStep", s.blendStep + 1)
  }

  // Safe mode requires s.blendStep == BLEND_STEPS; defect == 2 completes early.
  action completeTransition = all {
    s.blending,
    if (defect == 2) true else (s.blendStep == BLEND_STEPS),
    s' = s.with("activeClip", 1)
          .with("blending", false)
          .with("reachedFullSchedule", s.blendStep == BLEND_STEPS)
  }

  action resetToIdle = all {
    s.activeClip == 1,
    not(s.blending),
    s' = s.with("activeClip", 0)
          .with("blendStep", 0)
          .with("startedWithGuard", false)
          .with("reachedFullSchedule", false)
  }

  action idle = s' = s

  action step = any {
    openGuard,
    closeGuard,
    startTransition,
    advanceBlend,
    completeTransition,
    resetToIdle,
    idle
  }

  val inv_guarded_start = (s.blending or s.activeClip == 1) implies s.startedWithGuard
  val inv_blend_schedule = (s.blendStep >= 0 and s.blendStep <= BLEND_STEPS) and ((s.activeClip == 1) implies s.reachedFullSchedule)
  val inv_all = and { inv_guarded_start, inv_blend_schedule }
  val wit_transition_completed = s.activeClip == 1 and s.startedWithGuard and s.reachedFullSchedule
  val not_wit_transition_completed = not(wit_transition_completed)
}
