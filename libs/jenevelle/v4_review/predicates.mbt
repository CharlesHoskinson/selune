///|
/// Pure side-effect-free formal predicates exported for N04 (`libs/jenevelle/v4_proofs`,
/// `spec/jenevelle_v4/MotionReviewModel`, `ReviewIdentityModel`, `ReviewGateModel`,
/// and `spec/JenevelleV4Kernels.lean`).
///
/// All integer-encoded predicates use explicit 0/1 flags and bounded 32-bit `Int`
/// stage/verdict codes so dual-prelude `moon prove` and Lean 4 refinement proofs
/// bind directly to production calls.

///|
/// Upper bound of 32-bit signed integer used for overflow checks.
pub let int32_max_i64 : Int64 = 2147483647L

///|
/// Lower bound of 32-bit signed integer used for overflow checks.
pub let int32_min_i64 : Int64 = -2147483648L

///|
/// Pure predicate (`SWB4-121`, `SWB4-127`): validates rational frame rate `num / den`.
pub fn v4_rational_rate_valid(rate_num : Int, rate_den : Int) -> Bool {
  rate_num > 0 && rate_den > 0
}

///|
/// Pure predicate (`SWB4-127`): validates that `frame_index` lies inside `[0, frame_count)`.
pub fn v4_sample_in_interval(frame_index : Int, frame_count : Int) -> Bool {
  frame_count > 0 && frame_index >= 0 && frame_index < frame_count
}

///|
/// Pure predicate (`SWB4-121`, `SWB4-127`): validates frame index, clip interval,
/// positive rational rate, and overflow-free numerator multiplication `frame_index * rate_den`.
pub fn v4_rational_valid(
  frame_index : Int,
  frame_count : Int,
  rate_num : Int,
  rate_den : Int,
) -> Bool {
  if !v4_sample_in_interval(frame_index, frame_count) {
    return false
  }
  if !v4_rational_rate_valid(rate_num, rate_den) {
    return false
  }
  let num_prod = frame_index.to_int64() * rate_den.to_int64()
  num_prod >= 0L && num_prod <= int32_max_i64
}

///|
/// Pure predicate (`SWB4-121`): exact rational equality `num_a / den_a == num_b / den_b`
/// without floating-point rounding.
pub fn v4_rational_time_equal(
  num_a : Int,
  den_a : Int,
  num_b : Int,
  den_b : Int,
) -> Bool {
  if den_a <= 0 || den_b <= 0 {
    return false
  }
  num_a.to_int64() * den_b.to_int64() == num_b.to_int64() * den_a.to_int64()
}

///|
/// Pure predicate (`SWB4-121`): exact Blender <-> Browser capture key equivalence
/// over integer identity handles and rational frame clocks.
pub fn v4_capture_key_matches(
  rev_a : Int,
  art_a : Int,
  clip_a : Int,
  frame_a : Int,
  rate_num_a : Int,
  rate_den_a : Int,
  rev_b : Int,
  art_b : Int,
  clip_b : Int,
  frame_b : Int,
  rate_num_b : Int,
  rate_den_b : Int,
) -> Bool {
  rev_a == rev_b &&
  art_a == art_b &&
  clip_a == clip_b &&
  frame_a == frame_b &&
  frame_a >= 0 &&
  v4_rational_rate_valid(rate_num_a, rate_den_a) &&
  v4_rational_rate_valid(rate_num_b, rate_den_b) &&
  v4_rational_time_equal(rate_num_a, rate_den_a, rate_num_b, rate_den_b)
}

///|
/// Pure predicate (`SWB4-123`, `ReviewIdentityModel`): checks all five review
/// identity fields (scene revision, artifact digest, clip ID, rational sample clock,
/// and criteria version) against the active revision.
pub fn v4_review_matches(
  active_rev : Int,
  active_art : Int,
  active_clip : Int,
  active_rate_num : Int,
  active_rate_den : Int,
  active_criteria : Int,
  ev_rev : Int,
  ev_art : Int,
  ev_clip : Int,
  ev_rate_num : Int,
  ev_rate_den : Int,
  ev_criteria : Int,
) -> Bool {
  active_rev == ev_rev &&
  active_art == ev_art &&
  active_clip == ev_clip &&
  active_criteria == ev_criteria &&
  v4_rational_rate_valid(active_rate_num, active_rate_den) &&
  v4_rational_rate_valid(ev_rate_num, ev_rate_den) &&
  v4_rational_time_equal(
    active_rate_num, active_rate_den, ev_rate_num, ev_rate_den,
  )
}

///|
/// Pure predicate (`SWB4-123`): checks domain string/rate identity fields against `ReviewContext`.
pub fn v4_review_identity_strings_match(
  ctx : ReviewContext,
  scene_revision : String,
  artifact_digest : String,
  clip_id : String,
  sample_clock : RationalRate,
  criteria_version : String,
) -> Bool {
  ctx.scene_revision == scene_revision &&
  ctx.artifact_digest == artifact_digest &&
  ctx.clip_id == clip_id &&
  ctx.criteria_version == criteria_version &&
  v4_rational_rate_valid(ctx.rate.num, ctx.rate.den) &&
  v4_rational_rate_valid(sample_clock.num, sample_clock.den) &&
  v4_rational_time_equal(
    ctx.rate.num,
    ctx.rate.den,
    sample_clock.num,
    sample_clock.den,
  )
}

///|
/// Canonical integer stage code for formal models (`0=Draft, 1=BlockingApproved,
/// 2=SplineApproved, 3=PolishApproved`).
pub fn v4_stage_code(stage : ReviewStage) -> Int {
  match stage {
    Draft => 0
    BlockingApproved => 1
    SplineApproved => 2
    PolishApproved => 3
  }
}

///|
/// Inverse mapping from canonical stage code to `ReviewStage`.
pub fn v4_stage_from_code(code : Int) -> ReviewStage? {
  match code {
    0 => Some(Draft)
    1 => Some(BlockingApproved)
    2 => Some(SplineApproved)
    3 => Some(PolishApproved)
    _ => None
  }
}

///|
/// Pure predicate (`SWB4-124`, `ReviewGateModel`): single-step forward stage
/// progression guard. Refuses stage skips, missing/stale evidence, failing or
/// inconclusive metrics, missing checklist, and non-human or missing approval.
pub fn v4_stage_step_valid(
  current_stage : Int,
  target_stage : Int,
  evidence_matches : Int,
  metrics_passed : Int,
  checklist_present : Int,
  human_approved : Int,
) -> Bool {
  current_stage >= 0 &&
  current_stage < 3 &&
  target_stage == current_stage + 1 &&
  evidence_matches == 1 &&
  metrics_passed == 1 &&
  checklist_present == 1 &&
  human_approved == 1
}

///|
/// Pure predicate (`SWB4-124`): valid rejection/reopen regression to an earlier stage.
pub fn v4_stage_reopen_valid(current_stage : Int, target_stage : Int) -> Bool {
  current_stage > 0 &&
  current_stage <= 3 &&
  target_stage >= 0 &&
  target_stage < current_stage
}

///|
/// Pure predicate (`SWB4-124`): revision bump resets stage to `Draft` (`0`) and
/// clears prior-revision approvals.
pub fn v4_revision_bump_resets(
  old_rev : Int,
  new_rev : Int,
  next_stage : Int,
  cleared_approvals : Int,
) -> Bool {
  new_rev > old_rev && next_stage == 0 && cleared_approvals == 1
}

///|
/// Pure predicate (`SWB4-126`): final artistic approval requires `PolishApproved`
/// (`3`), matching revision identity, passing metrics, explicit human actor,
/// non-empty actor ID, and both Blender and browser capture digests.
pub fn v4_human_final_approval_valid(
  stage : Int,
  evidence_matches : Int,
  metrics_passed : Int,
  actor_is_human : Int,
  actor_nonempty : Int,
  blender_digest_nonempty : Int,
  browser_digest_nonempty : Int,
) -> Bool {
  stage == 3 &&
  evidence_matches == 1 &&
  metrics_passed == 1 &&
  actor_is_human == 1 &&
  actor_nonempty == 1 &&
  blender_digest_nonempty == 1 &&
  browser_digest_nonempty == 1
}

///|
/// Pure predicate (`SWB4-125`, 10-value evidence lattice): true strictly for
/// `0` (`proved`) or `1` (`passed`); false for all other codes (`2..9` or invalid).
pub fn v4_verdict_is_pass_code(verdict_code : Int) -> Bool {
  verdict_code == 0 || verdict_code == 1
}

///|
/// Pure predicate (`SWB4-126`): only explicit `Human` actors satisfy human sign-off.
pub fn v4_actor_is_human(kind : ActorKind) -> Bool {
  match kind {
    Human => true
    VisionModel | AutomatedBot => false
  }
}
