///|
/// Formally verified pure-Int arithmetic and state-transition kernels for
/// Jenevelle v4 (`libs/jenevelle/v4_proofs/v4_kernels.mbt`).
///
/// Discharged via `moon prove` under BOTH:
///   1. Default mathematical-Int prelude
///   2. 32-bit machine-Int prelude (`MOON_PROVE_PRELUDE_OVERRIDE=.../prelude_proof_machine_int`)
///
/// Boolean flags use bounded `Int` (`0` = false, `1` = true) so all verification
/// obligations stay in linear/machine-integer fragments across both preludes.
/// Each kernel establishes an L2 pure-function contract; wider protocol and
/// browser refinement obligations are tracked separately in `obligations_v4.mars`.

///|
/// `SWB4-001` scene graph parent-index validity (known parent or `-1` root, no self-loop).
pub fn v4_parent_valid(
  node_idx : Int,
  parent_idx : Int,
  node_count : Int,
) -> Bool where {
  proof_require: 1 <= node_count &&
  node_count <= 1000000 &&
  0 <= node_idx &&
  node_idx < node_count &&
  -1 <= parent_idx &&
  parent_idx <= 2147483647,
  proof_ensure: res =>
    res ==
    (
      parent_idx == -1 ||
      (0 <= parent_idx && parent_idx < node_count && parent_idx != node_idx)
    ),
} {
  parent_idx == -1 ||
  (0 <= parent_idx && parent_idx < node_count && parent_idx != node_idx)
}

///|
/// `SWB4-001` / `SWB4-002` topological order step validity ensuring parent-before-child
/// evaluation order and acyclicity (`parent_order == -1` for root or strictly less than `child_order`).
pub fn v4_topo_step_valid(
  parent_order : Int,
  child_order : Int,
  node_count : Int,
) -> Bool where {
  proof_require: 1 <= node_count &&
  node_count <= 1000000 &&
  -1 <= parent_order &&
  parent_order <= 2147483647 &&
  0 <= child_order &&
  child_order <= 2147483647,
  proof_ensure: res =>
    res ==
    (
      (parent_order == -1 && child_order < node_count) ||
      (
        0 <= parent_order &&
        parent_order < child_order &&
        child_order < node_count
      )
    ),
} {
  if parent_order == -1 {
    child_order < node_count
  } else {
    0 <= parent_order && parent_order < child_order && child_order < node_count
  }
}

///|
/// `SWB4-022` subtraction-based overflow-safe staging arena slice bounds and alignment check.
/// Never computes `offset + count`; checks `offset <= capacity && count <= capacity - offset`
/// together with `offset % align == 0`.
pub fn v4_slice_fits(
  capacity : Int,
  offset : Int,
  count : Int,
  align : Int,
) -> Bool where {
  proof_require: 0 <= capacity &&
  capacity <= 2147483647 &&
  0 <= offset &&
  offset <= 2147483647 &&
  0 <= count &&
  count <= 2147483647 &&
  1 <= align &&
  align <= 65536,
  proof_ensure: res =>
    if res {
      offset <= capacity && count <= capacity - offset && offset % align == 0
    } else {
      offset > capacity ||
      (offset <= capacity && count > capacity - offset) ||
      offset % align != 0
    },
} {
  offset <= capacity && count <= capacity - offset && offset % align == 0
}

///|
/// `SWB4-038` staging arena lease ownership fencing transition check.
/// `state`: `0 = Free`, `1 = ProducerWriting`, `2 = PublishedToConsumer`.
/// `action_kind`: `0 = BeginWrite`, `1 = Publish`, `2 = ProducerWrite`, `3 = ConsumerRetire`.
/// Guarantees published bytes (`state == 2`) are immutable until retired by the matching generation.
pub fn v4_lease_transition_ok(
  state : Int,
  arena_gen : Int,
  lease_gen : Int,
  action_kind : Int,
) -> (Bool, Int) where {
  proof_require: 0 <= state &&
  state <= 2 &&
  0 <= arena_gen &&
  arena_gen <= 1000000 &&
  -1 <= lease_gen &&
  lease_gen <= 1000000 &&
  0 <= action_kind &&
  action_kind <= 3,
  proof_ensure: res => {
    match res {
      (admit, next_state) =>
        0 <= next_state &&
        next_state <= 2 &&
        (if action_kind == 0 {
          if state == 0 {
            admit && next_state == 1
          } else {
            !admit && next_state == state
          }
        } else if action_kind == 1 {
          if state == 1 && lease_gen == arena_gen {
            admit && next_state == 2
          } else {
            !admit && next_state == state
          }
        } else if action_kind == 2 {
          if state == 1 && lease_gen == arena_gen {
            admit && next_state == 1
          } else {
            !admit && next_state == state
          }
        } else if state == 2 && lease_gen == arena_gen {
          admit && next_state == 0
        } else {
          !admit && next_state == state
        })
    }
  },
} {
  if action_kind == 0 {
    if state == 0 {
      (true, 1)
    } else {
      (false, state)
    }
  } else if action_kind == 1 {
    if state == 1 && lease_gen == arena_gen {
      (true, 2)
    } else {
      (false, state)
    }
  } else if action_kind == 2 {
    if state == 1 && lease_gen == arena_gen {
      (true, 1)
    } else {
      (false, state)
    }
  } else if state == 2 && lease_gen == arena_gen {
    (true, 0)
  } else {
    (false, state)
  }
}

///|
/// `SWB4-024` worker reply generation, scene revision, and cancellation admission check.
/// Returns `(admitted, next_outstanding)` keeping `0 <= next_outstanding <= 4`.
pub fn v4_worker_ticket_admit(
  active_gen : Int,
  active_rev : Int,
  reply_gen : Int,
  reply_rev : Int,
  cancelled : Int,
  outstanding : Int,
) -> (Bool, Int) where {
  proof_require: 0 <= active_gen &&
  active_gen <= 1000000 &&
  0 <= active_rev &&
  active_rev <= 1000000 &&
  0 <= reply_gen &&
  reply_gen <= 1000000 &&
  0 <= reply_rev &&
  reply_rev <= 1000000 &&
  0 <= cancelled &&
  cancelled <= 1 &&
  0 <= outstanding &&
  outstanding <= 4,
  proof_ensure: res => {
    match res {
      (admit, next_out) =>
        0 <= next_out &&
        next_out <= 4 &&
        (if reply_gen == active_gen &&
          reply_rev == active_rev &&
          cancelled == 0 &&
          outstanding > 0 {
          admit && next_out == outstanding - 1
        } else {
          !admit && next_out == outstanding
        })
    }
  },
} {
  if reply_gen == active_gen &&
    reply_rev == active_rev &&
    cancelled == 0 &&
    outstanding > 0 {
    (true, outstanding - 1)
  } else {
    (false, outstanding)
  }
}

///|
/// `SWB4-025` ordered renderer backend fallback selector (`1 = WebGPU`, `2 = WebGL2`, `3 = StaticStep`).
pub fn v4_backend_select(
  webgpu_avail : Int,
  webgl2_avail : Int,
) -> Int where {
  proof_require: 0 <= webgpu_avail &&
  webgpu_avail <= 1 &&
  0 <= webgl2_avail &&
  webgl2_avail <= 1,
  proof_ensure: res =>
    1 <= res &&
    res <= 3 &&
    (if webgpu_avail == 1 {
      res == 1
    } else if webgl2_avail == 1 {
      res == 2
    } else {
      res == 3
    }),
} {
  if webgpu_avail == 1 {
    1
  } else if webgl2_avail == 1 {
    2
  } else {
    3
  }
}

///|
/// `SWB4-040` renderer handle generation and envelope admission gate.
pub fn v4_handle_generation_admit(
  active_gen : Int,
  handle_gen : Int,
  device_live : Int,
  envelope_ok : Int,
) -> Bool where {
  proof_require: 0 <= active_gen &&
  active_gen <= 1000000 &&
  0 <= handle_gen &&
  handle_gen <= 1000000 &&
  0 <= device_live &&
  device_live <= 1 &&
  0 <= envelope_ok &&
  envelope_ok <= 1,
  proof_ensure: res =>
    res == (device_live == 1 && envelope_ok == 1 && handle_gen == active_gen),
} {
  device_live == 1 && envelope_ok == 1 && handle_gen == active_gen
}

///|
/// `SWB4-041` overflow-safe GLB 2.0 header and chunk layout admission.
/// Magic `0x46546C67` (`1179937895`), version `2`, 12-byte header + 8-byte JSON chunk header,
/// 4-byte aligned chunk lengths, optional BIN chunk checked via subtraction from `actual_len`.
pub fn v4_glb_header_valid(
  magic : Int,
  version : Int,
  total_len : Int,
  actual_len : Int,
  json_chunk_len : Int,
  has_bin_chunk : Int,
  bin_chunk_len : Int,
) -> Bool where {
  proof_require: 0 <= magic &&
  magic <= 2147483647 &&
  0 <= version &&
  version <= 1000 &&
  0 <= total_len &&
  total_len <= 2147483647 &&
  0 <= actual_len &&
  actual_len <= 2147483647 &&
  0 <= json_chunk_len &&
  json_chunk_len <= 2147483647 &&
  0 <= has_bin_chunk &&
  has_bin_chunk <= 1 &&
  0 <= bin_chunk_len &&
  bin_chunk_len <= 2147483647,
  proof_ensure: res =>
    if res {
      magic == 1179937895 &&
      version == 2 &&
      total_len == actual_len &&
      actual_len >= 20 &&
      json_chunk_len % 4 == 0 &&
      json_chunk_len <= actual_len - 20 &&
      (if has_bin_chunk == 0 {
        actual_len - 20 - json_chunk_len == 0
      } else {
        actual_len - 20 - json_chunk_len >= 8 &&
        bin_chunk_len % 4 == 0 &&
        bin_chunk_len == actual_len - 20 - json_chunk_len - 8
      })
    } else {
      magic != 1179937895 ||
      version != 2 ||
      total_len != actual_len ||
      actual_len < 20 ||
      json_chunk_len % 4 != 0 ||
      json_chunk_len > actual_len - 20 ||
      (if has_bin_chunk == 0 {
        actual_len - 20 - json_chunk_len != 0
      } else {
        actual_len - 20 - json_chunk_len < 8 ||
        bin_chunk_len % 4 != 0 ||
        bin_chunk_len != actual_len - 20 - json_chunk_len - 8
      })
    },
} {
  if magic != 1179937895 ||
    version != 2 ||
    total_len != actual_len ||
    actual_len < 20 {
    false
  } else if json_chunk_len % 4 != 0 || json_chunk_len > actual_len - 20 {
    false
  } else {
    let rem = actual_len - 20 - json_chunk_len
    if has_bin_chunk == 0 {
      rem == 0
    } else {
      rem >= 8 && bin_chunk_len % 4 == 0 && bin_chunk_len == rem - 8
    }
  }
}

///|
/// `SWB4-042` overflow-safe GLB accessor strided byte-span check inside `view_len`.
/// Uses subtraction and division (`count - 1 <= rem / stride`) so `(count - 1) * stride`
/// can never overflow 32-bit machine integers.
pub fn v4_accessor_span_fits(
  view_len : Int,
  offset : Int,
  count : Int,
  stride : Int,
  elem_size : Int,
) -> Bool where {
  proof_require: 0 <= view_len &&
  view_len <= 2147483647 &&
  0 <= offset &&
  offset <= 2147483647 &&
  0 <= count &&
  count <= 2147483647 &&
  0 <= stride &&
  stride <= 2147483647 &&
  0 <= elem_size &&
  elem_size <= 2147483647,
  proof_ensure: res =>
    if count == 0 {
      res == (offset <= view_len)
    } else if res {
      offset <= view_len &&
      elem_size <= view_len - offset &&
      (count == 1 ||
      (stride >= elem_size &&
      stride >= 1 &&
      count - 1 <= (view_len - offset - elem_size) / stride))
    } else {
      offset > view_len ||
      elem_size > view_len - offset ||
      (count > 1 &&
      (stride < elem_size ||
      stride < 1 ||
      count - 1 > (view_len - offset - elem_size) / stride))
    },
} {
  if count == 0 {
    offset <= view_len
  } else if offset > view_len {
    false
  } else if elem_size > view_len - offset {
    false
  } else if count == 1 {
    true
  } else {
    let rem = view_len - offset - elem_size
    stride >= elem_size && stride >= 1 && count - 1 <= rem / stride
  }
}

///|
/// `SWB4-121` / `SWB4-127` rational sample clock and clip interval admission.
pub fn v4_rational_valid(
  frame_index : Int,
  clip_start : Int,
  clip_end : Int,
  fps_num : Int,
  fps_den : Int,
) -> Bool where {
  proof_require: -2147483648 <= frame_index &&
  frame_index <= 2147483647 &&
  -2147483648 <= clip_start &&
  clip_start <= 2147483647 &&
  -2147483648 <= clip_end &&
  clip_end <= 2147483647 &&
  -2147483648 <= fps_num &&
  fps_num <= 2147483647 &&
  -2147483648 <= fps_den &&
  fps_den <= 2147483647,
  proof_ensure: res =>
    res ==
    (
      fps_num >= 1 &&
      fps_den >= 1 &&
      clip_start >= 0 &&
      clip_start <= clip_end &&
      clip_start <= frame_index &&
      frame_index <= clip_end
    ),
} {
  fps_num >= 1 &&
  fps_den >= 1 &&
  clip_start >= 0 &&
  clip_start <= clip_end &&
  clip_start <= frame_index &&
  frame_index <= clip_end
}

///|
/// `SWB4-123` / `SWB4-124` / `SWB4-126` review evidence identity binding and
/// stage-gate progression check (`stage`: `1 = Blocking`, `2 = Spline`, `3 = PolishApproved`).
pub fn v4_review_matches(
  cur_rev : Int,
  cur_clip : Int,
  cur_clock : Int,
  ev_rev : Int,
  ev_clip : Int,
  ev_clock : Int,
  target_stage : Int,
  has_metrics : Int,
  has_checklist : Int,
  has_human : Int,
) -> Bool where {
  proof_require: 0 <= cur_rev &&
  cur_rev <= 1000000 &&
  0 <= cur_clip &&
  cur_clip <= 1000000 &&
  0 <= cur_clock &&
  cur_clock <= 1000000 &&
  0 <= ev_rev &&
  ev_rev <= 1000000 &&
  0 <= ev_clip &&
  ev_clip <= 1000000 &&
  0 <= ev_clock &&
  ev_clock <= 1000000 &&
  1 <= target_stage &&
  target_stage <= 3 &&
  0 <= has_metrics &&
  has_metrics <= 1 &&
  0 <= has_checklist &&
  has_checklist <= 1 &&
  0 <= has_human &&
  has_human <= 1,
  proof_ensure: res =>
    if target_stage < 3 {
      res ==
      (
        ev_rev == cur_rev &&
        ev_clip == cur_clip &&
        ev_clock == cur_clock &&
        has_metrics == 1 &&
        has_checklist == 1
      )
    } else {
      res ==
      (
        ev_rev == cur_rev &&
        ev_clip == cur_clip &&
        ev_clock == cur_clock &&
        has_metrics == 1 &&
        has_checklist == 1 &&
        has_human == 1
      )
    },
} {
  if target_stage < 3 {
    ev_rev == cur_rev &&
    ev_clip == cur_clip &&
    ev_clock == cur_clock &&
    has_metrics == 1 &&
    has_checklist == 1
  } else {
    ev_rev == cur_rev &&
    ev_clip == cur_clip &&
    ev_clock == cur_clock &&
    has_metrics == 1 &&
    has_checklist == 1 &&
    has_human == 1
  }
}

///|
/// `SWB4-204` / `SWB4-206` Blender authoring attempt settlement gate.
/// Rejects cancelled epochs, superseded attempts, and duplicate terminal settlement.
pub fn v4_job_settle_valid(
  active_epoch : Int,
  active_attempt : Int,
  res_epoch : Int,
  res_attempt : Int,
  already_settled : Int,
) -> (Bool, Int) where {
  proof_require: 0 <= active_epoch &&
  active_epoch <= 1000000 &&
  1 <= active_attempt &&
  active_attempt <= 1000000 &&
  0 <= res_epoch &&
  res_epoch <= 1000000 &&
  1 <= res_attempt &&
  res_attempt <= 1000000 &&
  0 <= already_settled &&
  already_settled <= 1,
  proof_ensure: res => {
    match res {
      (admit, next_settled) =>
        0 <= next_settled &&
        next_settled <= 1 &&
        (if already_settled == 0 &&
          res_epoch == active_epoch &&
          res_attempt == active_attempt {
          admit && next_settled == 1
        } else {
          !admit && next_settled == already_settled
        })
    }
  },
} {
  if already_settled == 0 &&
    res_epoch == active_epoch &&
    res_attempt == active_attempt {
    (true, 1)
  } else {
    (false, already_settled)
  }
}

///|
/// `SWB4-241` / `SWB4-242` / `SWB4-246` atomic compare-and-swap revision publication
/// and validated rollback advance. Guarantees single-step monotonic advance up to `ceiling`.
pub fn v4_publish_cas_valid(
  active_rev : Int,
  ceiling : Int,
  expected_base : Int,
  staged_verified : Int,
  validation_matches : Int,
) -> (Bool, Int) where {
  proof_require: 0 <= active_rev &&
  active_rev <= ceiling &&
  ceiling <= 2147483647 &&
  0 <= expected_base &&
  expected_base <= 2147483647 &&
  0 <= staged_verified &&
  staged_verified <= 1 &&
  0 <= validation_matches &&
  validation_matches <= 1,
  proof_ensure: res => {
    match res {
      (admit, next_rev) =>
        active_rev <= next_rev &&
        next_rev <= ceiling &&
        (if active_rev < ceiling &&
          expected_base == active_rev &&
          staged_verified == 1 &&
          validation_matches == 1 {
          admit && next_rev == active_rev + 1
        } else {
          !admit && next_rev == active_rev
        })
    }
  },
} {
  if active_rev < ceiling &&
    expected_base == active_rev &&
    staged_verified == 1 &&
    validation_matches == 1 {
    (true, active_rev + 1)
  } else {
    (false, active_rev)
  }
}

///|
/// `SWB4-243` hot-reload ticket and verified-digest activation gate.
pub fn v4_hot_reload_admit(
  current_ticket : Int,
  active_ticket : Int,
  incoming_ticket : Int,
  digest_verified : Int,
) -> (Bool, Int) where {
  proof_require: 1 <= active_ticket &&
  active_ticket <= current_ticket &&
  current_ticket <= 1000000 &&
  1 <= incoming_ticket &&
  incoming_ticket <= 1000000 &&
  0 <= digest_verified &&
  digest_verified <= 1,
  proof_ensure: res => {
    match res {
      (admit, next_active) =>
        active_ticket <= next_active &&
        next_active <= current_ticket &&
        (if incoming_ticket == current_ticket && digest_verified == 1 {
          admit && next_active == incoming_ticket
        } else {
          !admit && next_active == active_ticket
        })
    }
  },
} {
  if incoming_ticket == current_ticket && digest_verified == 1 {
    (true, incoming_ticket)
  } else {
    (false, active_ticket)
  }
}

///|
/// Phase 0 staging slab invariant (`SWB4-022` / `SWB4-038`):
/// overflow-safe subtraction check for `base_off + rel_off + byte_len <= memory_bytes`
/// together with `align`-byte alignment (`align = 4` for f32/u32 GPU buffer spans).
pub fn v4_slab_subslice_fits(
  memory_bytes : Int,
  base_off : Int,
  rel_off : Int,
  byte_len : Int,
  align : Int,
) -> Bool where {
  proof_require: 0 <= memory_bytes &&
  memory_bytes <= 2147483647 &&
  0 <= base_off &&
  base_off <= 2147483647 &&
  0 <= rel_off &&
  rel_off <= 2147483647 &&
  0 <= byte_len &&
  byte_len <= 2147483647 &&
  1 <= align &&
  align <= 65536,
  proof_ensure: res =>
    if res {
      base_off <= memory_bytes &&
      rel_off <= memory_bytes - base_off &&
      byte_len <= memory_bytes - base_off - rel_off &&
      base_off % align == 0 &&
      rel_off % align == 0
    } else {
      base_off > memory_bytes ||
      rel_off > memory_bytes - base_off ||
      byte_len > memory_bytes - base_off - rel_off ||
      base_off % align != 0 ||
      rel_off % align != 0
    },
} {
  if base_off > memory_bytes {
    false
  } else {
    let rem1 = memory_bytes - base_off
    if rel_off > rem1 {
      false
    } else {
      let rem2 = rem1 - rel_off
      byte_len <= rem2 && base_off % align == 0 && rel_off % align == 0
    }
  }
}

///|
/// Phase 0 transport isolation gate (`SWB4-038`):
/// returns `1` (`shared`) iff `want_shared == 1` AND `cross_origin_isolated == 1`
/// AND `coop_same_origin == 1` AND `coep_require_corp == 1`; otherwise `0` (`transfer-backed`).
pub fn v4_shared_transport_admit(
  want_shared : Int,
  cross_origin_isolated : Int,
  coop_same_origin : Int,
  coep_require_corp : Int,
) -> Int where {
  proof_require: 0 <= want_shared &&
  want_shared <= 1 &&
  0 <= cross_origin_isolated &&
  cross_origin_isolated <= 1 &&
  0 <= coop_same_origin &&
  coop_same_origin <= 1 &&
  0 <= coep_require_corp &&
  coep_require_corp <= 1,
  proof_ensure: res =>
    0 <= res &&
    res <= 1 &&
    (if want_shared == 1 &&
      cross_origin_isolated == 1 &&
      coop_same_origin == 1 &&
      coep_require_corp == 1 {
      res == 1
    } else {
      res == 0
    }),
} {
  if want_shared == 1 &&
    cross_origin_isolated == 1 &&
    coop_same_origin == 1 &&
    coep_require_corp == 1 {
    1
  } else {
    0
  }
}

///|
/// `SWB4-041` overflow-safe GLB chunk framing check mirroring
/// `hoskinson/jenevelle/v4_gltf::v4_glb_chunk_fits`.
/// Verifies 8-byte chunk header + 4-byte aligned `chunk_len` payload at `cursor`
/// fit inside `total_len` using subtraction from capacity.
pub fn v4_glb_chunk_fits(
  total_len : Int,
  cursor : Int,
  chunk_len : Int,
) -> Bool where {
  proof_require: -2147483648 <= total_len &&
  total_len <= 2147483647 &&
  -2147483648 <= cursor &&
  cursor <= 2147483647 &&
  -2147483648 <= chunk_len &&
  chunk_len <= 2147483647,
  proof_ensure: res =>
    if res {
      total_len >= 20 &&
      cursor >= 12 &&
      cursor <= total_len &&
      chunk_len >= 0 &&
      chunk_len % 4 == 0 &&
      total_len - cursor >= 8 &&
      chunk_len <= total_len - cursor - 8
    } else {
      total_len < 20 ||
      cursor < 12 ||
      cursor > total_len ||
      chunk_len < 0 ||
      chunk_len % 4 != 0 ||
      total_len - cursor < 8 ||
      chunk_len > total_len - cursor - 8
    },
} {
  if total_len < 20 || cursor < 12 || cursor > total_len {
    false
  } else if chunk_len < 0 || chunk_len % 4 != 0 {
    false
  } else {
    let remaining = total_len - cursor
    if remaining < 8 {
      false
    } else {
      chunk_len <= remaining - 8
    }
  }
}

///|
/// `SWB4-041` glTF 2.0 BIN chunk padding relation mirroring
/// `hoskinson/jenevelle/v4_gltf::v4_bin_padding_valid`.
pub fn v4_bin_padding_valid(
  declared_buf_len : Int,
  bin_chunk_len : Int,
) -> Bool where {
  proof_require: -2147483648 <= declared_buf_len &&
  declared_buf_len <= 2147483647 &&
  -2147483648 <= bin_chunk_len &&
  bin_chunk_len <= 2147483647,
  proof_ensure: res =>
    if res {
      declared_buf_len >= 0 &&
      bin_chunk_len >= 0 &&
      bin_chunk_len % 4 == 0 &&
      declared_buf_len <= bin_chunk_len &&
      bin_chunk_len - declared_buf_len <= 3
    } else {
      declared_buf_len < 0 ||
      bin_chunk_len < 0 ||
      bin_chunk_len % 4 != 0 ||
      declared_buf_len > bin_chunk_len ||
      bin_chunk_len - declared_buf_len > 3
    },
} {
  if declared_buf_len < 0 || bin_chunk_len < 0 {
    false
  } else if bin_chunk_len % 4 != 0 || declared_buf_len > bin_chunk_len {
    false
  } else {
    bin_chunk_len - declared_buf_len <= 3
  }
}

///|
/// `SWB4-042` 6-argument typed glTF 2.0 accessor span predicate mirroring
/// `hoskinson/jenevelle/v4_gltf::v4_accessor_span_fits`.
/// Validates component size (`1|2|4`), component count (`1|2|3|4|9|16`, matrices
/// require `comp_size == 4`), alignment to `comp_size`, tight (`byte_stride == 0`)
/// or strided layout, and overflow-safe subtraction + division `steps <= tail / stride`.
pub fn v4_accessor_span_fits_typed(
  view_len : Int,
  acc_offset : Int,
  count : Int,
  comp_size : Int,
  comp_count : Int,
  byte_stride : Int,
) -> Bool where {
  proof_require: 0 <= view_len &&
  view_len <= 2147483647 &&
  0 <= acc_offset &&
  acc_offset <= 2147483647 &&
  0 <= count &&
  count <= 2147483647 &&
  0 <= comp_size &&
  comp_size <= 16 &&
  0 <= comp_count &&
  comp_count <= 32 &&
  0 <= byte_stride &&
  byte_stride <= 2147483647,
  proof_ensure: res =>
    if res {
      count >= 1 &&
      (comp_size == 1 || comp_size == 2 || comp_size == 4) &&
      acc_offset <= view_len &&
      acc_offset % comp_size == 0 &&
      comp_size * comp_count >= 1 &&
      comp_size * comp_count <= view_len - acc_offset &&
      (if count == 1 {
        if byte_stride == 0 {
          true
        } else {
          byte_stride >= comp_size * comp_count && byte_stride % comp_size == 0
        }
      } else if byte_stride == 0 {
        count - 1 <= (view_len - acc_offset - comp_size * comp_count) / (comp_size * comp_count)
      } else {
        byte_stride >= comp_size * comp_count &&
        byte_stride % comp_size == 0 &&
        count - 1 <= (view_len - acc_offset - comp_size * comp_count) / byte_stride
      })
    } else {
      true
    },
} {
  if count <= 0 {
    false
  } else {
    let valid_comp = comp_size == 1 || comp_size == 2 || comp_size == 4
    if !valid_comp {
      false
    } else {
      let elem_size = if comp_count == 1 ||
        comp_count == 2 ||
        comp_count == 3 ||
        comp_count == 4 {
        comp_size * comp_count
      } else if (comp_count == 9 || comp_count == 16) && comp_size == 4 {
        comp_size * comp_count
      } else {
        0
      }
      if elem_size <= 0 {
        false
      } else if acc_offset % comp_size != 0 {
        false
      } else {
        let stride = if byte_stride == 0 {
          elem_size
        } else if byte_stride < elem_size || byte_stride % comp_size != 0 {
          0
        } else {
          byte_stride
        }
        if stride <= 0 {
          false
        } else if acc_offset > view_len {
          false
        } else {
          let remaining = view_len - acc_offset
          if elem_size > remaining {
            false
          } else {
            let tail_budget = remaining - elem_size
            let steps = count - 1
            if steps == 0 {
              true
            } else {
              steps <= tail_budget / stride
            }
          }
        }
      }
    }
  }
}

///|
/// `SWB4-044` overflow-safe `EXT_meshopt_compression` decompressed byte-length check
/// mirroring `hoskinson/jenevelle/v4_gltf::v4_meshopt_decompressed_len_valid`.
pub fn v4_meshopt_decompressed_len_valid(
  count : Int,
  byte_stride : Int,
  declared_view_len : Int,
  max_bytes : Int,
) -> Bool where {
  proof_require: -2147483648 <= count &&
  count <= 2147483647 &&
  -2147483648 <= byte_stride &&
  byte_stride <= 2147483647 &&
  -2147483648 <= declared_view_len &&
  declared_view_len <= 2147483647 &&
  -2147483648 <= max_bytes &&
  max_bytes <= 2147483647,
  proof_ensure: res =>
    if res {
      count >= 1 &&
      byte_stride >= 1 &&
      declared_view_len >= 1 &&
      max_bytes >= 1 &&
      declared_view_len <= max_bytes &&
      declared_view_len % byte_stride == 0 &&
      declared_view_len / byte_stride == count
    } else {
      count <= 0 ||
      byte_stride <= 0 ||
      declared_view_len <= 0 ||
      max_bytes <= 0 ||
      declared_view_len > max_bytes ||
      declared_view_len % byte_stride != 0 ||
      declared_view_len / byte_stride != count
    },
} {
  if count <= 0 ||
    byte_stride <= 0 ||
    declared_view_len <= 0 ||
    max_bytes <= 0 ||
    declared_view_len > max_bytes {
    false
  } else {
    declared_view_len % byte_stride == 0 &&
    declared_view_len / byte_stride == count
  }
}

///|
/// `SWB4-124` single-step review stage progression guard mirroring
/// `hoskinson/jenevelle/v4_review::v4_stage_step_valid`.
/// Refuses stage skips, missing/stale evidence, failing metrics, missing checklist,
/// and non-human or missing approval.
pub fn v4_stage_step_valid(
  current_stage : Int,
  target_stage : Int,
  evidence_matches : Int,
  metrics_passed : Int,
  checklist_present : Int,
  human_approved : Int,
) -> Bool where {
  proof_require: 0 <= current_stage &&
  current_stage <= 3 &&
  0 <= target_stage &&
  target_stage <= 3 &&
  0 <= evidence_matches &&
  evidence_matches <= 1 &&
  0 <= metrics_passed &&
  metrics_passed <= 1 &&
  0 <= checklist_present &&
  checklist_present <= 1 &&
  0 <= human_approved &&
  human_approved <= 1,
  proof_ensure: res =>
    res ==
    (
      current_stage < 3 &&
      target_stage == current_stage + 1 &&
      evidence_matches == 1 &&
      metrics_passed == 1 &&
      checklist_present == 1 &&
      human_approved == 1
    ),
} {
  current_stage < 3 &&
  target_stage == current_stage + 1 &&
  evidence_matches == 1 &&
  metrics_passed == 1 &&
  checklist_present == 1 &&
  human_approved == 1
}

///|
/// `SWB4-126` human final artistic approval gate mirroring
/// `hoskinson/jenevelle/v4_review::v4_human_final_approval_valid`.
pub fn v4_human_final_approval_valid(
  stage : Int,
  evidence_matches : Int,
  metrics_passed : Int,
  actor_is_human : Int,
  actor_nonempty : Int,
  blender_digest_nonempty : Int,
  browser_digest_nonempty : Int,
) -> Bool where {
  proof_require: 0 <= stage &&
  stage <= 3 &&
  0 <= evidence_matches &&
  evidence_matches <= 1 &&
  0 <= metrics_passed &&
  metrics_passed <= 1 &&
  0 <= actor_is_human &&
  actor_is_human <= 1 &&
  0 <= actor_nonempty &&
  actor_nonempty <= 1 &&
  0 <= blender_digest_nonempty &&
  blender_digest_nonempty <= 1 &&
  0 <= browser_digest_nonempty &&
  browser_digest_nonempty <= 1,
  proof_ensure: res =>
    res ==
    (
      stage == 3 &&
      evidence_matches == 1 &&
      metrics_passed == 1 &&
      actor_is_human == 1 &&
      actor_nonempty == 1 &&
      blender_digest_nonempty == 1 &&
      browser_digest_nonempty == 1
    ),
} {
  stage == 3 &&
  evidence_matches == 1 &&
  metrics_passed == 1 &&
  actor_is_human == 1 &&
  actor_nonempty == 1 &&
  blender_digest_nonempty == 1 &&
  browser_digest_nonempty == 1
}

///|
/// `SWB4-246` monotonic snapshot rollback compare-and-swap kernel mirroring
/// `hoskinson/jenevelle/v4_publish::v4_rollback_cas_step`.
/// Restores a prior known-good payload strictly by advancing to `current_rev + 1`
/// (never decrementing the active revision counter).
pub fn v4_rollback_cas_step_valid(
  current_rev : Int,
  expected_base_rev : Int,
  ceiling : Int,
  target_prior_rev : Int,
  authority_current : Int,
  target_admitted : Int,
  target_bytes_verified : Int,
) -> (Bool, Int) where {
  proof_require: 0 <= current_rev &&
  current_rev <= ceiling &&
  ceiling <= 2147483647 &&
  0 <= expected_base_rev &&
  expected_base_rev <= 2147483647 &&
  0 <= target_prior_rev &&
  target_prior_rev <= 2147483647 &&
  0 <= authority_current &&
  authority_current <= 1 &&
  0 <= target_admitted &&
  target_admitted <= 1 &&
  0 <= target_bytes_verified &&
  target_bytes_verified <= 1,
  proof_ensure: res => {
    match res {
      (admit, next_rev) =>
        current_rev <= next_rev &&
        next_rev <= ceiling &&
        (if authority_current == 1 &&
          target_admitted == 1 &&
          target_bytes_verified == 1 &&
          current_rev >= 1 &&
          target_prior_rev >= 1 &&
          target_prior_rev <= current_rev &&
          expected_base_rev == current_rev &&
          current_rev < ceiling {
          admit && next_rev == current_rev + 1
        } else {
          !admit && next_rev == current_rev
        })
    }
  },
} {
  if authority_current == 1 &&
    target_admitted == 1 &&
    target_bytes_verified == 1 &&
    current_rev >= 1 &&
    target_prior_rev >= 1 &&
    target_prior_rev <= current_rev &&
    expected_base_rev == current_rev &&
    current_rev < ceiling {
    (true, current_rev + 1)
  } else {
    (false, current_rev)
  }
}

///|
/// `SWB4-008` bounded IK iteration cap and single root-motion extraction guard
/// mirroring `hoskinson/jenevelle/v4_scene::v4_ik_bound_and_root_motion_valid`.
pub fn v4_ik_bound_and_root_motion_valid(
  iterations_used : Int,
  max_iterations : Int,
  root_motion_applications : Int,
) -> Bool where {
  proof_require: -2147483648 <= iterations_used &&
  iterations_used <= 2147483647 &&
  -2147483648 <= max_iterations &&
  max_iterations <= 2147483647 &&
  -2147483648 <= root_motion_applications &&
  root_motion_applications <= 2147483647,
  proof_ensure: res =>
    res ==
    (
      max_iterations >= 1 &&
      iterations_used >= 0 &&
      iterations_used <= max_iterations &&
      root_motion_applications == 1
    ),
} {
  max_iterations >= 1 &&
  iterations_used >= 0 &&
  iterations_used <= max_iterations &&
  root_motion_applications == 1
}
