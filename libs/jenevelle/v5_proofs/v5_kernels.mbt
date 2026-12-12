///|
/// Formally verified pure production admission kernels for Jenevelle v5
/// (`libs/jenevelle/v5_proofs/v5_kernels.mbt`).
///
/// Discharged via `moon prove` under BOTH:
///   1. Default mathematical-Int prelude
///   2. 32-bit machine-Int prelude (`MOON_PROVE_PRELUDE_OVERRIDE=.../prelude_proof_machine_int`)
///
/// Every kernel is a total overflow-safe policy check designed for direct import
/// by production packages (`v5_shader`, `v5_lighting`, `v5_ibl`, `v5_postfx`,
/// `v5_lookdev`, `v5_webgpu_hw`, `v5_render`, `v5_browser`).
/// Each contract binds directly to the shared predicates in `v5_spec.mbtp`,
/// which also discharge positive and individual one-premise drop witnesses under
/// both preludes (`WD-SF-007`, `WD-SF-009`).

///|
/// `SWB5-011` / `SWB5-121` checked alignment rounding up to the least multiple
/// of `align` at least `value` that fits within `limit`.
/// Rejects negative `value`, non-positive `align`, negative `limit`, `value > limit`,
/// and any rounding that would exceed `limit` or wrap 32-bit signed integers.
pub fn align_up_checked(
  value : Int,
  align : Int,
  limit : Int,
) -> (Bool, Int) where {
  proof_ensure: res => {
    match res {
      (admit, aligned) =>
        if admit {
          align_up_valid(value, align, limit) &&
          align_up_result_valid(value, align, limit, aligned)
        } else {
          aligned == 0 && !align_up_valid(value, align, limit)
        }
    }
  },
} {
  if value < 0 || align <= 0 || limit < 0 || value > limit {
    proof_assert !align_up_valid(value, align, limit)
    (false, 0)
  } else {
    let rem = value % align
    proof_assert 0 <= rem
    proof_assert rem < align
    if rem == 0 {
      proof_assert align_up_valid(value, align, limit)
      proof_assert align_up_result_valid(value, align, limit, value)
      (true, value)
    } else {
      let pad = align - rem
      let headroom = limit - value
      proof_assert 1 <= pad
      proof_assert pad <= align
      if pad <= headroom {
        proof_assert value + pad <= limit
        let q = value / align
        proof_assert value == q * align + rem
        proof_assert value + pad == (q + 1) * align
        proof_assert (value + pad) % align == 0
        proof_assert align_up_valid(value, align, limit)
        proof_assert align_up_result_valid(value, align, limit, value + pad)
        (true, value + pad)
      } else {
        proof_assert !align_up_valid(value, align, limit)
        (false, 0)
      }
    }
  }
}

///|
/// `SWB5-011` / `SWB5-121` checked record-array byte offset calculation:
/// admits `base + index * stride` with full record length `record_len` fitting
/// inside `cap`, rejecting negative arguments, non-positive `record_len`,
/// overlapping strides (`stride < record_len`), out-of-bounds spans, and
/// 32-bit multiplication/addition wraparound.
pub fn checked_record_offset(
  base : Int,
  index : Int,
  stride : Int,
  record_len : Int,
  cap : Int,
) -> (Bool, Int) where {
  proof_ensure: res => {
    match res {
      (admit, offset) =>
        if admit {
          checked_record_offset_result_valid(
            base, index, stride, record_len, cap, offset,
          )
        } else {
          offset == 0 &&
          !checked_record_offset_valid(base, index, stride, record_len, cap)
        }
    }
  },
} {
  if base < 0 ||
    index < 0 ||
    record_len <= 0 ||
    stride < record_len ||
    cap < 0 ||
    base > cap {
    (false, 0)
  } else {
    let rem_after_base = cap - base
    if record_len > rem_after_base {
      (false, 0)
    } else {
      let avail_for_step = rem_after_base - record_len
      if index <= avail_for_step / stride {
        let step_bytes = index * stride
        (true, base + step_bytes)
      } else {
        (false, 0)
      }
    }
  }
}

///|
/// `SWB5-023` / `SWB5-027` / `SWB5-028` bounded write-slice ownership and
/// non-overlap gate. Requires positive active generation, matching current
/// ownership for both spans, positive lengths fitting within `cap` without
/// overflow, and strictly disjoint byte intervals `[offset_a, offset_a + len_a)`
/// and `[offset_b, offset_b + len_b)`.
pub fn owns_disjoint_slice(
  active_gen : Int,
  owner_a_gen : Int,
  owner_b_gen : Int,
  offset_a : Int,
  len_a : Int,
  offset_b : Int,
  len_b : Int,
  cap : Int,
) -> Bool where {
  proof_ensure: res =>
    res ==
    owns_disjoint_slice_spec(
      active_gen, owner_a_gen, owner_b_gen, offset_a, len_a, offset_b, len_b, cap,
    ),
} {
  if active_gen < 1 ||
    owner_a_gen != active_gen ||
    owner_b_gen != active_gen ||
    cap < 0 ||
    offset_a < 0 ||
    len_a < 1 ||
    offset_b < 0 ||
    len_b < 1 ||
    offset_a > cap ||
    offset_b > cap {
    false
  } else if len_a > cap - offset_a || len_b > cap - offset_b {
    false
  } else {
    let end_a = offset_a + len_a
    let end_b = offset_b + len_b
    end_a <= offset_b || end_b <= offset_a
  }
}

///|
/// `SWB5-023` / `SWB5-047` subtraction-based overflow-safe byte budget gate.
/// Accepts only nonnegative `used`, `requested`, and `limit` where the exact
/// sum `used + requested` fits within `limit` without 32-bit wraparound.
pub fn fits_byte_budget(used : Int, requested : Int, limit : Int) -> Bool where {
  proof_ensure: res => res == fits_byte_budget_spec(used, requested, limit),
} {
  if used < 0 || requested < 0 || limit < 0 || used > limit {
    false
  } else {
    requested <= limit - used
  }
}

///|
/// `SWB5-061` / `SWB5-062` / `SWB5-063` / `SWB5-072` linear HDR and post-graph
/// admission gate. Requires a supported target profile, current target
/// generation, strict pass ordering (`opaque < snapshot_resolve < foreground <
/// final_resolve < post`), MSAA final resolve and depth preservation when MSAA
/// is enabled, single-sample replay when SSAO is enabled, compatible completed
/// producers, acyclic edges, distinct write attachments, and zero read/write
/// feedback hazards.
pub fn graph_admissible(
  profile_supported : Bool,
  active_gen : Int,
  target_gen : Int,
  msaa_enabled : Bool,
  has_final_resolve : Bool,
  keeps_msaa_depth : Bool,
  ssao_enabled : Bool,
  ssao_single_sample_replay : Bool,
  opaque_order : Int,
  snapshot_resolve_order : Int,
  foreground_order : Int,
  final_resolve_order : Int,
  post_order : Int,
  producers_compatible : Bool,
  acyclic : Bool,
  distinct_write_attachments : Bool,
  has_rw_feedback : Bool,
) -> Bool where {
  proof_ensure: res =>
    res ==
    graph_admissible_spec(
      profile_supported, active_gen, target_gen, msaa_enabled, has_final_resolve,
      keeps_msaa_depth, ssao_enabled, ssao_single_sample_replay, opaque_order, snapshot_resolve_order,
      foreground_order, final_resolve_order, post_order, producers_compatible, acyclic,
      distinct_write_attachments, has_rw_feedback,
    ),
} {
  profile_supported &&
  active_gen >= 1 &&
  target_gen == active_gen &&
  0 <= opaque_order &&
  opaque_order < snapshot_resolve_order &&
  snapshot_resolve_order < foreground_order &&
  foreground_order < final_resolve_order &&
  final_resolve_order < post_order &&
  (!msaa_enabled || (has_final_resolve && keeps_msaa_depth)) &&
  (!ssao_enabled || ssao_single_sample_replay) &&
  producers_compatible &&
  acyclic &&
  distinct_write_attachments &&
  !has_rw_feedback
}

///|
/// `SWB5-068` exact normalized capture-identity pairing check for lookdev
/// comparisons. Requires valid normalized identifiers, a valid canonical
/// rational sample (`sample_num >= 0`, `sample_den >= 1`), and exact agreement
/// on asset, renderer profile, fixture/mask, clip, rational sample, scene setup
/// (camera/resolution/HDR/lighting/exposure), and color profile.
pub fn capture_identity_equal(
  lhs_asset_id : Int,
  lhs_profile_id : Int,
  lhs_fixture_id : Int,
  lhs_clip_id : Int,
  lhs_sample_num : Int,
  lhs_sample_den : Int,
  lhs_scene_setup_id : Int,
  lhs_color_profile_id : Int,
  rhs_asset_id : Int,
  rhs_profile_id : Int,
  rhs_fixture_id : Int,
  rhs_clip_id : Int,
  rhs_sample_num : Int,
  rhs_sample_den : Int,
  rhs_scene_setup_id : Int,
  rhs_color_profile_id : Int,
) -> Bool where {
  proof_ensure: res =>
    res ==
    capture_identity_equal_spec(
      lhs_asset_id, lhs_profile_id, lhs_fixture_id, lhs_clip_id, lhs_sample_num,
      lhs_sample_den, lhs_scene_setup_id, lhs_color_profile_id, rhs_asset_id, rhs_profile_id,
      rhs_fixture_id, rhs_clip_id, rhs_sample_num, rhs_sample_den, rhs_scene_setup_id,
      rhs_color_profile_id,
    ),
} {
  lhs_asset_id >= 1 &&
  lhs_profile_id >= 1 &&
  lhs_fixture_id >= 1 &&
  lhs_clip_id >= 0 &&
  lhs_sample_num >= 0 &&
  lhs_sample_den >= 1 &&
  lhs_scene_setup_id >= 1 &&
  lhs_color_profile_id >= 1 &&
  lhs_asset_id == rhs_asset_id &&
  lhs_profile_id == rhs_profile_id &&
  lhs_fixture_id == rhs_fixture_id &&
  lhs_clip_id == rhs_clip_id &&
  lhs_sample_num == rhs_sample_num &&
  lhs_sample_den == rhs_sample_den &&
  lhs_scene_setup_id == rhs_scene_setup_id &&
  lhs_color_profile_id == rhs_color_profile_id
}

///|
/// `SWB5-045` / `SWB5-072` / `SWB5-084` active device/resource generation gate.
/// Admits a handle only while `active_gen >= 1` and `handle_gen == active_gen`.
pub fn generation_equal(active_gen : Int, handle_gen : Int) -> Bool where {
  proof_ensure: res => res == generation_equal_spec(active_gen, handle_gen),
} {
  active_gen >= 1 && handle_gen == active_gen
}

///|
/// `SWB5-127` release evidence attachment and non-upgrade gate.
/// Scope codes: `1 = model`, `2 = implementation`, `3 = empirical`.
/// Verdict codes (10-value vocabulary):
///   `0 = proved`, `1 = passed`, `2 = failed`, `3 = disproved`,
///   `4 = counterexample`, `5 = timeout`, `6 = unknown`, `7 = unsupported`,
///   `8 = cancelled`, `9 = tool-error`.
/// Tier codes: `0 = L0`, `1 = L1`, `2 = L2`, `3 = L3`.
/// Requires current candidate tree match, exact scope match, valid and exact
/// observed verdict, non-upgraded tier (`claimed_tier <= observed_tier`), and
/// prohibits `proved` (`0`) below tier `L2`.
pub fn can_attach_evidence(
  candidate_tree_id : Int,
  receipt_tree_id : Int,
  expected_scope : Int,
  receipt_scope : Int,
  observed_verdict : Int,
  claimed_verdict : Int,
  observed_tier : Int,
  claimed_tier : Int,
) -> Bool where {
  proof_ensure: res =>
    res ==
    can_attach_evidence_spec(
      candidate_tree_id, receipt_tree_id, expected_scope, receipt_scope, observed_verdict,
      claimed_verdict, observed_tier, claimed_tier,
    ),
} {
  candidate_tree_id >= 1 &&
  receipt_tree_id == candidate_tree_id &&
  expected_scope >= 1 &&
  expected_scope <= 3 &&
  receipt_scope == expected_scope &&
  observed_verdict >= 0 &&
  observed_verdict <= 9 &&
  claimed_verdict == observed_verdict &&
  observed_tier >= 0 &&
  observed_tier <= 3 &&
  claimed_tier >= 0 &&
  claimed_tier <= observed_tier &&
  (claimed_verdict != 0 || observed_tier >= 2)
}
