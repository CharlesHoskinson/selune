///|
/// Dreamscape v0.3.0 Multi-Tenant CA & Runtime Formal Proof Kernels (`libs/ramdisk/proofs`).
/// Defines the 8 required v0.3.0 `moon prove` kernels (7 requirement families from
/// `SOL-MULTITENANT-CA-DESIGN.md` Section 6):
///   1. `capability_attenuates` (with modular helpers `mask_attenuates`,
///      `namespace_attenuates`, `selector_attenuates`, `role_and_limits_attenuate`
///      and corollary `capability_child_cannot_exceed_parent`) — DMT-004, DMT-005, DMT-013, DMT-023
///   2. `quota_reserve` — DMT-011, DMT-028
///   3. `epoch_advance` and `current_at_publish` (with corollary
///      `epoch_advance_fences_prior_publish`) — DMT-008, DMT-009, DMT-014, DMT-015, DMT-017, DMT-024, DMT-027
///   4. `lease_admit` — DMT-016, DMT-017, DMT-018
///   5. `consume_once` (with 2-step replay refusal lemma
///      `consume_once_rejects_replay`) — DMT-007, DMT-008, DMT-009, DMT-024
///   6. `publish_generation` — DMT-025, DMT-026, DMT-027
///   7. `validate_frame_length` — DMT-031
/// Proof discharge is established only by running `moon prove --deny-warn` under both
/// default `prelude_proof` and `prelude_proof_machine_int` and auditing the emitted
/// `.mlw` artifacts—never by this header comment.

///|
/// KernelMaskAttenuation (DMT-005, DMT-013, DMT-023)
/// Checks mask width in `[1, 64]`, matching parent/child lengths, binary bit entries
/// (`0` or `1`), and per-bit subset `child_mask[b] <= parent_mask[b]` for every bit.
pub fn mask_attenuates(
  parent_mask : FixedArray[Int],
  child_mask : FixedArray[Int],
  mask_width : Int,
) -> Bool where {
  proof_ensure: res =>
    if mask_width < 1 ||
      mask_width > 64 ||
      parent_mask.length() != mask_width ||
      child_mask.length() != mask_width {
      !res
    } else if res {
      ∀ b : Int, (b >= 0 && b < mask_width) →
        ((parent_mask[b] == 0 || parent_mask[b] == 1) &&
        (child_mask[b] == 0 || child_mask[b] == 1) &&
        child_mask[b] <= parent_mask[b])
    } else {
      ∃ b : Int, b >= 0 &&
        b < mask_width &&
        !((parent_mask[b] == 0 || parent_mask[b] == 1) &&
        (child_mask[b] == 0 || child_mask[b] == 1) &&
        child_mask[b] <= parent_mask[b])
    },
} {
  if mask_width < 1 ||
    mask_width > 64 ||
    parent_mask.length() != mask_width ||
    child_mask.length() != mask_width {
    false
  } else {
    let mut ok = true
    for i = 0; i < mask_width; i = i + 1 {
      let pb = parent_mask[i]
      let cb = child_mask[i]
      let bit_ok = (pb == 0 || pb == 1) && (cb == 0 || cb == 1) && cb <= pb
      if ok && !bit_ok {
        ok = false
      }
    } where {
      proof_invariant: i >= 0 && i <= mask_width,
      proof_invariant: if ok {
        ∀ b : Int, (b >= 0 && b < i) →
          ((parent_mask[b] == 0 || parent_mask[b] == 1) &&
          (child_mask[b] == 0 || child_mask[b] == 1) &&
          child_mask[b] <= parent_mask[b])
      } else {
        ∃ b : Int, b >= 0 &&
          b < i &&
          !((parent_mask[b] == 0 || parent_mask[b] == 1) &&
          (child_mask[b] == 0 || child_mask[b] == 1) &&
          child_mask[b] <= parent_mask[b])
      },
      proof_reasoning: "Each iteration validates binary bit values and subset attenuation at index i, preserving either universal attenuation over [0, i) or an explicit violating bit witness in [0, i).",
    }
    ok
  }
}

///|
/// KernelNamespaceAttenuation (DMT-005, DMT-023)
/// Enforces bounded canonical ASCII namespace length `1 <= parent <= child <= 128`,
/// forbids trailing slash (`'/' == 47`), and requires either exact equality or a
/// segment-boundary `'/'` immediately after `parent_ns` so `tenant:a` never matches `tenant:ab`.
pub fn namespace_attenuates(
  parent_ns : FixedArray[Int],
  child_ns : FixedArray[Int],
) -> Bool where {
  proof_ensure: res =>
    if parent_ns.length() < 1 ||
      parent_ns.length() > 128 ||
      child_ns.length() < parent_ns.length() ||
      child_ns.length() > 128 {
      !res
    } else if res {
      parent_ns[parent_ns.length() - 1] != 47 &&
      child_ns[child_ns.length() - 1] != 47 &&
      (if child_ns.length() > parent_ns.length() {
        child_ns[parent_ns.length()] == 47 &&
        child_ns.length() > parent_ns.length() + 1
      } else {
        true
      }) &&
      (∀ k : Int, (k >= 0 && k < child_ns.length()) →
        (child_ns[k] >= 33 &&
        child_ns[k] <= 126 &&
        (if k < parent_ns.length() {
          parent_ns[k] >= 33 &&
          parent_ns[k] <= 126 &&
          child_ns[k] == parent_ns[k]
        } else {
          true
        })))
    } else {
      parent_ns[parent_ns.length() - 1] == 47 ||
      child_ns[child_ns.length() - 1] == 47 ||
      (child_ns.length() > parent_ns.length() &&
      (child_ns[parent_ns.length()] != 47 ||
      child_ns.length() <= parent_ns.length() + 1)) ||
      (∃ k : Int, k >= 0 &&
        k < child_ns.length() &&
        !(child_ns[k] >= 33 &&
        child_ns[k] <= 126 &&
        (if k < parent_ns.length() {
          parent_ns[k] >= 33 &&
          parent_ns[k] <= 126 &&
          child_ns[k] == parent_ns[k]
        } else {
          true
        })))
    },
} {
  let p_len = parent_ns.length()
  let c_len = child_ns.length()
  if p_len < 1 || p_len > 128 || c_len < p_len || c_len > 128 {
    false
  } else if parent_ns[p_len - 1] == 47 || child_ns[c_len - 1] == 47 {
    false
  } else if c_len > p_len && (child_ns[p_len] != 47 || c_len <= p_len + 1) {
    false
  } else {
    let mut ok = true
    for i = 0; i < c_len; i = i + 1 {
      let cb = child_ns[i]
      let char_ok = if i < p_len {
        let pb = parent_ns[i]
        cb >= 33 && cb <= 126 && pb >= 33 && pb <= 126 && cb == pb
      } else {
        cb >= 33 && cb <= 126
      }
      if ok && !char_ok {
        ok = false
      }
    } where {
      proof_invariant: i >= 0 && i <= c_len,
      proof_invariant: if ok {
        ∀ k : Int, (k >= 0 && k < i) →
          (child_ns[k] >= 33 &&
          child_ns[k] <= 126 &&
          (if k < p_len {
            parent_ns[k] >= 33 &&
            parent_ns[k] <= 126 &&
            child_ns[k] == parent_ns[k]
          } else {
            true
          }))
      } else {
        ∃ k : Int, k >= 0 &&
          k < i &&
          !(child_ns[k] >= 33 &&
          child_ns[k] <= 126 &&
          (if k < p_len {
            parent_ns[k] >= 33 &&
            parent_ns[k] <= 126 &&
            child_ns[k] == parent_ns[k]
          } else {
            true
          }))
      },
      proof_reasoning: "Single scan over [0, c_len) validates printable non-whitespace ASCII bytes and exact prefix equality over [0, p_len).",
    }
    ok
  }
}

///|
/// KernelSelectorAttenuation (DMT-005, DMT-013, DMT-023)
/// Enforces matching resource kind in `[0, 5]`, tenant/workspace narrowing from wildcard
/// (`-1L`) to concrete IDs (`>= 0L`), and forbids tenant wildcards for Tenant/Coordinator/Session roles (`child_role >= 2`).
pub fn selector_attenuates(
  parent_kind : Int,
  child_kind : Int,
  parent_tenant : Int64,
  child_tenant : Int64,
  parent_workspace : Int64,
  child_workspace : Int64,
  child_role : Int,
) -> Bool where {
  proof_ensure: res =>
    res ==
    (parent_kind >= 0 &&
    parent_kind <= 5 &&
    child_kind == parent_kind &&
    parent_tenant >= -1L &&
    child_tenant >= -1L &&
    (if parent_tenant >= 0L { child_tenant == parent_tenant } else { true }) &&
    (if child_role >= 2 { child_tenant >= 0L } else { true }) &&
    parent_workspace >= -1L &&
    child_workspace >= -1L &&
    (if parent_workspace >= 0L {
      child_workspace == parent_workspace
    } else {
      true
    })),
} {
  let tenant_ok = parent_tenant >= -1L &&
    child_tenant >= -1L &&
    (if parent_tenant >= 0L { child_tenant == parent_tenant } else { true }) &&
    (if child_role >= 2 { child_tenant >= 0L } else { true })
  let ws_ok = parent_workspace >= -1L &&
    child_workspace >= -1L &&
    (if parent_workspace >= 0L {
      child_workspace == parent_workspace
    } else {
      true
    })
  parent_kind >= 0 &&
  parent_kind <= 5 &&
  child_kind == parent_kind &&
  tenant_ok &&
  ws_ok
}

///|
/// KernelRoleAndLimitsAttenuation (DMT-004, DMT-005, DMT-023)
/// Enforces strict certificate role progression (`0 <= parent_role < child_role <= 4`),
/// X.509 `pathLen` reduction (allowing `pathLen=0` Coordinator CA to issue a SessionLeaf
/// while forbidding it from issuing any CA), validity interval containment, and quota attenuation.
pub fn role_and_limits_attenuate(
  parent_role : Int,
  child_role : Int,
  parent_path_len : Int,
  child_path_len : Int,
  parent_not_before : Int64,
  parent_not_after : Int64,
  child_not_before : Int64,
  child_not_after : Int64,
  parent_max_bytes : Int64,
  child_max_bytes : Int64,
  parent_max_inodes : Int64,
  child_max_inodes : Int64,
  parent_max_lease_ms : Int64,
  child_max_lease_ms : Int64,
) -> Bool where {
  proof_ensure: res =>
    res ==
    (parent_role >= 0 &&
    parent_role < child_role &&
    child_role <= 4 &&
    parent_path_len >= 0 &&
    child_path_len >= 0 &&
    (if child_role < 4 {
      child_path_len < parent_path_len
    } else {
      child_path_len == 0
    }) &&
    parent_not_before >= 0L &&
    parent_not_before < parent_not_after &&
    child_not_before >= parent_not_before &&
    child_not_before < child_not_after &&
    child_not_after <= parent_not_after &&
    child_max_bytes >= 0L &&
    child_max_bytes <= parent_max_bytes &&
    child_max_inodes >= 0L &&
    child_max_inodes <= parent_max_inodes &&
    child_max_lease_ms >= 0L &&
    child_max_lease_ms <= parent_max_lease_ms),
} {
  let role_ok = parent_role >= 0 && parent_role < child_role && child_role <= 4
  let path_ok = parent_path_len >= 0 &&
    child_path_len >= 0 &&
    (if child_role < 4 {
      child_path_len < parent_path_len
    } else {
      child_path_len == 0
    })
  let time_ok = parent_not_before >= 0L &&
    parent_not_before < parent_not_after &&
    child_not_before >= parent_not_before &&
    child_not_before < child_not_after &&
    child_not_after <= parent_not_after
  let quota_ok = child_max_bytes >= 0L &&
    child_max_bytes <= parent_max_bytes &&
    child_max_inodes >= 0L &&
    child_max_inodes <= parent_max_inodes &&
    child_max_lease_ms >= 0L &&
    child_max_lease_ms <= parent_max_lease_ms
  role_ok && path_ok && time_ok && quota_ok
}

///|
/// KernelCapabilityAttenuates (DMT-004, DMT-005, DMT-013, DMT-023)
/// Explicit verified-signature premise `sig_verified` plus mask width/bit attenuation,
/// boundary-delimited namespace attenuation (`<= 128` bytes), typed selector confinement,
/// strict role/pathLen order, validity containment, and quota attenuation.
pub fn capability_attenuates(
  sig_verified : Bool,
  parent_mask : FixedArray[Int],
  child_mask : FixedArray[Int],
  mask_width : Int,
  parent_ns : FixedArray[Int],
  child_ns : FixedArray[Int],
  parent_kind : Int,
  child_kind : Int,
  parent_tenant : Int64,
  child_tenant : Int64,
  parent_workspace : Int64,
  child_workspace : Int64,
  parent_role : Int,
  child_role : Int,
  parent_path_len : Int,
  child_path_len : Int,
  parent_not_before : Int64,
  parent_not_after : Int64,
  child_not_before : Int64,
  child_not_after : Int64,
  parent_max_bytes : Int64,
  child_max_bytes : Int64,
  parent_max_inodes : Int64,
  child_max_inodes : Int64,
  parent_max_lease_ms : Int64,
  child_max_lease_ms : Int64,
) -> Bool where {
  proof_ensure: res =>
    (if !sig_verified { !res } else { true }) &&
    (if res {
      sig_verified &&
      mask_width >= 1 &&
      mask_width <= 64 &&
      parent_mask.length() == mask_width &&
      child_mask.length() == mask_width &&
      (∀ b : Int, (b >= 0 && b < mask_width) →
        ((parent_mask[b] == 0 || parent_mask[b] == 1) &&
        (child_mask[b] == 0 || child_mask[b] == 1) &&
        child_mask[b] <= parent_mask[b])) &&
      parent_ns.length() >= 1 &&
      parent_ns.length() <= child_ns.length() &&
      child_ns.length() <= 128 &&
      parent_ns[parent_ns.length() - 1] != 47 &&
      child_ns[child_ns.length() - 1] != 47 &&
      (if child_ns.length() > parent_ns.length() {
        child_ns[parent_ns.length()] == 47 &&
        child_ns.length() > parent_ns.length() + 1
      } else {
        true
      }) &&
      (∀ k : Int, (k >= 0 && k < child_ns.length()) →
        (child_ns[k] >= 33 &&
        child_ns[k] <= 126 &&
        (if k < parent_ns.length() {
          parent_ns[k] >= 33 &&
          parent_ns[k] <= 126 &&
          child_ns[k] == parent_ns[k]
        } else {
          true
        }))) &&
      parent_kind >= 0 &&
      parent_kind <= 5 &&
      child_kind == parent_kind &&
      parent_tenant >= -1L &&
      child_tenant >= -1L &&
      (if parent_tenant >= 0L { child_tenant == parent_tenant } else { true }) &&
      (if child_role >= 2 { child_tenant >= 0L } else { true }) &&
      parent_workspace >= -1L &&
      child_workspace >= -1L &&
      (if parent_workspace >= 0L {
        child_workspace == parent_workspace
      } else {
        true
      }) &&
      parent_role >= 0 &&
      parent_role < child_role &&
      child_role <= 4 &&
      parent_path_len >= 0 &&
      child_path_len >= 0 &&
      (if child_role < 4 {
        child_path_len < parent_path_len
      } else {
        child_path_len == 0
      }) &&
      parent_not_before >= 0L &&
      parent_not_before < parent_not_after &&
      child_not_before >= parent_not_before &&
      child_not_before < child_not_after &&
      child_not_after <= parent_not_after &&
      child_max_bytes >= 0L &&
      child_max_bytes <= parent_max_bytes &&
      child_max_inodes >= 0L &&
      child_max_inodes <= parent_max_inodes &&
      child_max_lease_ms >= 0L &&
      child_max_lease_ms <= parent_max_lease_ms
    } else {
      !sig_verified ||
      mask_width < 1 ||
      mask_width > 64 ||
      parent_mask.length() != mask_width ||
      child_mask.length() != mask_width ||
      (∃ b : Int, b >= 0 &&
        b < mask_width &&
        !((parent_mask[b] == 0 || parent_mask[b] == 1) &&
        (child_mask[b] == 0 || child_mask[b] == 1) &&
        child_mask[b] <= parent_mask[b])) ||
      parent_ns.length() < 1 ||
      parent_ns.length() > 128 ||
      child_ns.length() < parent_ns.length() ||
      child_ns.length() > 128 ||
      parent_ns[parent_ns.length() - 1] == 47 ||
      child_ns[child_ns.length() - 1] == 47 ||
      (child_ns.length() > parent_ns.length() &&
      (child_ns[parent_ns.length()] != 47 ||
      child_ns.length() <= parent_ns.length() + 1)) ||
      (∃ k : Int, k >= 0 &&
        k < child_ns.length() &&
        !(child_ns[k] >= 33 &&
        child_ns[k] <= 126 &&
        (if k < parent_ns.length() {
          parent_ns[k] >= 33 &&
          parent_ns[k] <= 126 &&
          child_ns[k] == parent_ns[k]
        } else {
          true
        }))) ||
      !(parent_kind >= 0 &&
      parent_kind <= 5 &&
      child_kind == parent_kind &&
      parent_tenant >= -1L &&
      child_tenant >= -1L &&
      (if parent_tenant >= 0L { child_tenant == parent_tenant } else { true }) &&
      (if child_role >= 2 { child_tenant >= 0L } else { true }) &&
      parent_workspace >= -1L &&
      child_workspace >= -1L &&
      (if parent_workspace >= 0L {
        child_workspace == parent_workspace
      } else {
        true
      })) ||
      !(parent_role >= 0 &&
      parent_role < child_role &&
      child_role <= 4 &&
      parent_path_len >= 0 &&
      child_path_len >= 0 &&
      (if child_role < 4 {
        child_path_len < parent_path_len
      } else {
        child_path_len == 0
      }) &&
      parent_not_before >= 0L &&
      parent_not_before < parent_not_after &&
      child_not_before >= parent_not_before &&
      child_not_before < child_not_after &&
      child_not_after <= parent_not_after &&
      child_max_bytes >= 0L &&
      child_max_bytes <= parent_max_bytes &&
      child_max_inodes >= 0L &&
      child_max_inodes <= parent_max_inodes &&
      child_max_lease_ms >= 0L &&
      child_max_lease_ms <= parent_max_lease_ms)
    }),
} {
  if !sig_verified {
    false
  } else if !mask_attenuates(parent_mask, child_mask, mask_width) {
    false
  } else if !namespace_attenuates(parent_ns, child_ns) {
    false
  } else if !selector_attenuates(
      parent_kind, child_kind, parent_tenant, child_tenant, parent_workspace,
      child_workspace, child_role,
    ) {
    false
  } else {
    role_and_limits_attenuate(
      parent_role, child_role, parent_path_len, child_path_len,
      parent_not_before, parent_not_after, child_not_before, child_not_after,
      parent_max_bytes, child_max_bytes, parent_max_inodes, child_max_inodes,
      parent_max_lease_ms, child_max_lease_ms,
    )
  }
}

///|
/// [Formal specification lemma — proof-only; no production runtime caller]
/// Returns `(attenuated, op_allowed)` proving that when `capability_attenuates` admits a
/// child credential, `op_allowed` holds iff `op_bit` is in bounds and `child_mask[op_bit] == 1`,
/// which in turn strictly implies `parent_mask[op_bit] == 1` (an operation unheld by the
/// parent can never be authorized by the child).
pub fn capability_child_cannot_exceed_parent(
  sig_verified : Bool,
  parent_mask : FixedArray[Int],
  child_mask : FixedArray[Int],
  mask_width : Int,
  op_bit : Int,
  parent_ns : FixedArray[Int],
  child_ns : FixedArray[Int],
  parent_kind : Int,
  child_kind : Int,
  parent_tenant : Int64,
  child_tenant : Int64,
  parent_workspace : Int64,
  child_workspace : Int64,
  parent_role : Int,
  child_role : Int,
  parent_path_len : Int,
  child_path_len : Int,
  parent_not_before : Int64,
  parent_not_after : Int64,
  child_not_before : Int64,
  child_not_after : Int64,
  parent_max_bytes : Int64,
  child_max_bytes : Int64,
  parent_max_inodes : Int64,
  child_max_inodes : Int64,
  parent_max_lease_ms : Int64,
  child_max_lease_ms : Int64,
) -> (Bool, Bool) where {
  proof_ensure: res => match res {
    (attenuated, op_allowed) =>
      if !attenuated || op_bit < 0 || op_bit >= mask_width {
        !op_allowed
      } else {
        op_allowed == (child_mask[op_bit] == 1) &&
        (if op_allowed { parent_mask[op_bit] == 1 } else { true }) &&
        (if parent_mask[op_bit] == 0 { !op_allowed } else { true })
      }
  },
} {
  let attenuated = capability_attenuates(
    sig_verified, parent_mask, child_mask, mask_width, parent_ns, child_ns,
    parent_kind, child_kind, parent_tenant, child_tenant, parent_workspace,
    child_workspace, parent_role, child_role, parent_path_len, child_path_len,
    parent_not_before, parent_not_after, child_not_before, child_not_after,
    parent_max_bytes, child_max_bytes, parent_max_inodes, child_max_inodes,
    parent_max_lease_ms, child_max_lease_ms,
  )
  if !attenuated || op_bit < 0 || op_bit >= mask_width {
    (attenuated, false)
  } else {
    (true, child_mask[op_bit] == 1)
  }
}

///|
/// KernelQuotaReserve (DMT-011, DMT-028)
/// Atomically checks both tenant and session ceilings before allocation without integer
/// overflow. Returns `(true, tenant_used + amount, session_used + amount)` on admission,
/// or `(false, tenant_used, session_used)` on rejection, preserving both counters.
pub fn quota_reserve(
  tenant_used : Int64,
  tenant_limit : Int64,
  session_used : Int64,
  session_limit : Int64,
  amount : Int64,
) -> (Bool, Int64, Int64) where {
  proof_ensure: res => match res {
    (admitted, next_tenant, next_session) =>
      if tenant_used < 0L ||
        tenant_limit < 0L ||
        session_used < 0L ||
        session_limit < 0L ||
        amount < 0L ||
        tenant_used > tenant_limit ||
        session_used > session_limit {
        !admitted &&
        next_tenant == tenant_used &&
        next_session == session_used
      } else {
        admitted ==
        (amount <= tenant_limit - tenant_used &&
        amount <= session_limit - session_used) &&
        next_tenant <= tenant_limit &&
        next_session <= session_limit &&
        (if admitted {
          next_tenant == tenant_used + amount &&
          next_tenant >= tenant_used &&
          next_session == session_used + amount &&
          next_session >= session_used
        } else {
          next_tenant == tenant_used && next_session == session_used
        })
      }
  },
} {
  if tenant_used < 0L ||
    tenant_limit < 0L ||
    session_used < 0L ||
    session_limit < 0L ||
    amount < 0L ||
    tenant_used > tenant_limit ||
    session_used > session_limit {
    (false, tenant_used, session_used)
  } else if amount <= tenant_limit - tenant_used &&
    amount <= session_limit - session_used {
    (true, tenant_used + amount, session_used + amount)
  } else {
    (false, tenant_used, session_used)
  }
}

///|
/// KernelEpochAdvance (DMT-008, DMT-009, DMT-014, DMT-015, DMT-017, DMT-024, DMT-027)
/// Strictly advances a monotonic revision/epoch iff `expected_epoch == live_epoch` and
/// `0 <= live_epoch < max_epoch` (`max_epoch >= 1`). Fails closed at `max_epoch` (including
/// `Int64::max`) or on stale/invalid epochs while preserving `live_epoch`.
pub fn epoch_advance(
  expected_epoch : Int64,
  live_epoch : Int64,
  max_epoch : Int64,
) -> (Bool, Int64) where {
  proof_ensure: res => match res {
    (advanced, next_epoch) =>
      if expected_epoch < 0L ||
        live_epoch < 0L ||
        max_epoch < 1L ||
        live_epoch > max_epoch {
        !advanced && next_epoch == live_epoch
      } else if expected_epoch == live_epoch && live_epoch < max_epoch {
        advanced &&
        next_epoch == live_epoch + 1L &&
        next_epoch > live_epoch &&
        next_epoch <= max_epoch
      } else {
        !advanced && next_epoch == live_epoch
      }
  },
} {
  if expected_epoch < 0L ||
    live_epoch < 0L ||
    max_epoch < 1L ||
    live_epoch > max_epoch {
    (false, live_epoch)
  } else if expected_epoch == live_epoch && live_epoch < max_epoch {
    (true, live_epoch + 1L)
  } else {
    (false, live_epoch)
  }
}

///|
/// KernelCurrentAtPublish (DMT-008, DMT-009, DMT-014, DMT-015, DMT-017, DMT-024, DMT-027)
/// Requires exact equality between checked and live trust, holder, revocation, fence, and
/// generation revisions, a monotonic revocation view (`live_revocation_epoch >= high_water`),
/// and an explicit verified `not_revoked` status at the publication boundary.
pub fn current_at_publish(
  checked_trust_epoch : Int64,
  live_trust_epoch : Int64,
  checked_holder_epoch : Int64,
  live_holder_epoch : Int64,
  checked_revocation_epoch : Int64,
  live_revocation_epoch : Int64,
  high_water_revocation_epoch : Int64,
  checked_fence_epoch : Int64,
  live_fence_epoch : Int64,
  checked_generation : Int64,
  live_generation : Int64,
  not_revoked : Bool,
) -> Bool where {
  proof_ensure: res =>
    res ==
    (not_revoked &&
    checked_trust_epoch >= 0L &&
    live_trust_epoch >= 0L &&
    checked_holder_epoch >= 0L &&
    live_holder_epoch >= 0L &&
    checked_revocation_epoch >= 0L &&
    live_revocation_epoch >= 0L &&
    high_water_revocation_epoch >= 0L &&
    checked_fence_epoch >= 0L &&
    live_fence_epoch >= 0L &&
    checked_generation >= 0L &&
    live_generation >= 0L &&
    live_revocation_epoch >= high_water_revocation_epoch &&
    checked_trust_epoch == live_trust_epoch &&
    checked_holder_epoch == live_holder_epoch &&
    checked_revocation_epoch == live_revocation_epoch &&
    checked_fence_epoch == live_fence_epoch &&
    checked_generation == live_generation),
} {
  not_revoked &&
  checked_trust_epoch >= 0L &&
  live_trust_epoch >= 0L &&
  checked_holder_epoch >= 0L &&
  live_holder_epoch >= 0L &&
  checked_revocation_epoch >= 0L &&
  live_revocation_epoch >= 0L &&
  high_water_revocation_epoch >= 0L &&
  checked_fence_epoch >= 0L &&
  live_fence_epoch >= 0L &&
  checked_generation >= 0L &&
  live_generation >= 0L &&
  live_revocation_epoch >= high_water_revocation_epoch &&
  checked_trust_epoch == live_trust_epoch &&
  checked_holder_epoch == live_holder_epoch &&
  checked_revocation_epoch == live_revocation_epoch &&
  checked_fence_epoch == live_fence_epoch &&
  checked_generation == live_generation
}

///|
/// [Formal specification lemma — proof-only; no production runtime caller]
/// Proves that once `epoch_advance` commits a holder transfer (`live_holder_epoch -> next_holder`),
/// any publication carrying the pre-transfer `live_holder_epoch` is unconditionally rejected by
/// `current_at_publish`.
pub fn epoch_advance_fences_prior_publish(
  trust_epoch : Int64,
  live_holder_epoch : Int64,
  max_holder_epoch : Int64,
  revocation_epoch : Int64,
  high_water_revocation_epoch : Int64,
  fence_epoch : Int64,
  generation : Int64,
) -> (Bool, Bool) where {
  proof_ensure: res => match res {
    (advanced, old_can_publish) =>
      if live_holder_epoch >= 0L &&
        max_holder_epoch >= 1L &&
        live_holder_epoch < max_holder_epoch {
        advanced && !old_can_publish
      } else {
        !advanced && !old_can_publish
      }
  },
} {
  let (advanced, next_holder_epoch) = epoch_advance(
    live_holder_epoch, live_holder_epoch, max_holder_epoch,
  )
  if advanced {
    let old_can_publish = current_at_publish(
      trust_epoch, trust_epoch, live_holder_epoch, next_holder_epoch,
      revocation_epoch, revocation_epoch, high_water_revocation_epoch,
      fence_epoch, fence_epoch, generation, generation, true,
    )
    proof_assert !old_can_publish
    (true, old_can_publish)
  } else {
    (false, false)
  }
}

///|
/// KernelLeaseAdmit (DMT-016, DMT-017, DMT-018)
/// Enforces structured authorization/freshness denial precedence (exit `3` on `!auth_ok`,
/// exit `5` on lease/ID/fence/expiry/turn/token boundary failure, exit `0` on admission)
/// and performs zero state transition on any boundary rejection.
/// Returns `(admitted, exit_code, next_turns, next_tokens)`.
pub fn lease_admit(
  auth_ok : Bool,
  lease_tenant : Int64,
  req_tenant : Int64,
  lease_workspace : Int64,
  req_workspace : Int64,
  lease_leaf : Int64,
  req_leaf : Int64,
  lease_fence_epoch : Int64,
  live_fence_epoch : Int64,
  lease_rev_epoch : Int64,
  live_rev_epoch : Int64,
  issued_ms : Int64,
  now_ms : Int64,
  ttl_ms : Int64,
  used_turns : Int,
  max_turns : Int,
  used_tokens : Int64,
  max_tokens : Int64,
  req_tokens : Int64,
) -> (Bool, Int, Int, Int64) where {
  proof_ensure: res => match res {
    (admitted, exit_code, next_turns, next_tokens) =>
      if !auth_ok {
        !admitted &&
        exit_code == 3 &&
        next_turns == used_turns &&
        next_tokens == used_tokens
      } else if lease_tenant < 0L ||
        req_tenant < 0L ||
        lease_workspace < 0L ||
        req_workspace < 0L ||
        lease_leaf < 0L ||
        req_leaf < 0L ||
        lease_fence_epoch < 0L ||
        live_fence_epoch < 0L ||
        lease_rev_epoch < 0L ||
        live_rev_epoch < 0L ||
        issued_ms < 0L ||
        now_ms < issued_ms ||
        ttl_ms <= 0L ||
        used_turns < 0 ||
        max_turns <= 0 ||
        used_turns > max_turns ||
        used_tokens < 0L ||
        max_tokens <= 0L ||
        used_tokens > max_tokens ||
        req_tokens < 0L {
        !admitted &&
        exit_code == 5 &&
        next_turns == used_turns &&
        next_tokens == used_tokens
      } else {
        admitted ==
        (lease_tenant == req_tenant &&
        lease_workspace == req_workspace &&
        lease_leaf == req_leaf &&
        lease_fence_epoch == live_fence_epoch &&
        lease_rev_epoch == live_rev_epoch &&
        now_ms - issued_ms < ttl_ms &&
        used_turns < max_turns &&
        req_tokens <= max_tokens - used_tokens) &&
        (if admitted {
          exit_code == 0 &&
          now_ms - issued_ms >= 0L &&
          now_ms - issued_ms < ttl_ms &&
          next_turns == used_turns + 1 &&
          next_turns <= max_turns &&
          next_tokens == used_tokens + req_tokens &&
          next_tokens >= used_tokens &&
          next_tokens <= max_tokens
        } else {
          exit_code == 5 &&
          next_turns == used_turns &&
          next_tokens == used_tokens
        })
      }
  },
} {
  if !auth_ok {
    (false, 3, used_turns, used_tokens)
  } else if lease_tenant < 0L ||
    req_tenant < 0L ||
    lease_workspace < 0L ||
    req_workspace < 0L ||
    lease_leaf < 0L ||
    req_leaf < 0L ||
    lease_fence_epoch < 0L ||
    live_fence_epoch < 0L ||
    lease_rev_epoch < 0L ||
    live_rev_epoch < 0L ||
    issued_ms < 0L ||
    now_ms < issued_ms ||
    ttl_ms <= 0L ||
    used_turns < 0 ||
    max_turns <= 0 ||
    used_turns > max_turns ||
    used_tokens < 0L ||
    max_tokens <= 0L ||
    used_tokens > max_tokens ||
    req_tokens < 0L {
    (false, 5, used_turns, used_tokens)
  } else if lease_tenant == req_tenant &&
    lease_workspace == req_workspace &&
    lease_leaf == req_leaf &&
    lease_fence_epoch == live_fence_epoch &&
    lease_rev_epoch == live_rev_epoch &&
    now_ms - issued_ms < ttl_ms &&
    used_turns < max_turns &&
    req_tokens <= max_tokens - used_tokens {
    (true, 0, used_turns + 1, used_tokens + req_tokens)
  } else {
    (false, 5, used_turns, used_tokens)
  }
}

///|
/// Pure non-aliasing copy helper for abstract receipt ID tables.
fn copy_receipt_ids(src : FixedArray[Int64]) -> FixedArray[Int64] where {
  proof_ensure: res =>
    res.length() == src.length() &&
    (∀ k : Int, (k >= 0 && k < src.length()) → res[k] == src[k]),
} {
  let n = src.length()
  let dst : FixedArray[Int64] = FixedArray::make(n, 0L)
  for i = 0; i < n; i = i + 1 {
    dst[i] = src[i]
  } where {
    proof_invariant: i >= 0 && i <= n,
    proof_invariant: dst.length() == n,
    proof_invariant: ∀ k : Int, (k >= 0 && k < i) → dst[k] == src[k],
    proof_reasoning: "Copies each element of src into a freshly allocated FixedArray without aliasing src.",
  }
  dst
}

///|
/// KernelConsumeOnce (DMT-007, DMT-008, DMT-009, DMT-024)
/// Pure abstract receipt-state transition over `consumed_ids[0..consumed_count)`.
/// On a valid fresh `item_id >= 0` with `binding_ok == true` and receipt capacity
/// (`consumed_count < max_receipts <= 1048576`), returns a fresh receipt array preserving
/// every previously consumed ID in `[0, consumed_count)`, recording `item_id` at index
/// `consumed_count`, and advancing `(consumed_count, pub_count)` by 1.
/// Any duplicate, unbound, negative, capacity-exceeded, or saturated call returns
/// `(false, consumed_count, pub_count, copy_of_consumed_ids)` with zero state advance.
pub fn consume_once(
  consumed_ids : FixedArray[Int64],
  consumed_count : Int,
  max_receipts : Int,
  item_id : Int64,
  binding_ok : Bool,
  pub_count : Int64,
) -> (Bool, Int, Int64, FixedArray[Int64]) where {
  proof_ensure: res => match res {
    (admitted, next_count, next_pub, next_ids) =>
      if item_id < 0L ||
        !binding_ok ||
        pub_count < 0L ||
        pub_count >= 9223372036854775807L ||
        max_receipts < 1 ||
        max_receipts > 1048576 ||
        consumed_count < 0 ||
        consumed_count > consumed_ids.length() ||
        consumed_count >= max_receipts {
        !admitted &&
        next_count == consumed_count &&
        next_pub == pub_count &&
        next_ids.length() == consumed_ids.length() &&
        (∀ k : Int, (k >= 0 && k < consumed_ids.length()) →
          next_ids[k] == consumed_ids[k])
      } else if admitted {
        next_count == consumed_count + 1 &&
        next_count <= max_receipts &&
        next_ids.length() == consumed_count + 1 &&
        next_pub == pub_count + 1L &&
        next_pub > pub_count &&
        next_ids[consumed_count] == item_id &&
        (∀ k : Int, (k >= 0 && k < consumed_count) →
          (next_ids[k] == consumed_ids[k] && consumed_ids[k] != item_id)) &&
        (∃ k : Int, k >= 0 && k < next_count && next_ids[k] == item_id)
      } else {
        next_count == consumed_count &&
        next_pub == pub_count &&
        next_ids.length() == consumed_ids.length() &&
        (∀ k : Int, (k >= 0 && k < consumed_ids.length()) →
          next_ids[k] == consumed_ids[k]) &&
        (∃ k : Int, k >= 0 && k < consumed_count && consumed_ids[k] == item_id)
      }
  },
} {
  if item_id < 0L ||
    !binding_ok ||
    pub_count < 0L ||
    pub_count >= 9223372036854775807L ||
    max_receipts < 1 ||
    max_receipts > 1048576 ||
    consumed_count < 0 ||
    consumed_count > consumed_ids.length() ||
    consumed_count >= max_receipts {
    (false, consumed_count, pub_count, copy_receipt_ids(consumed_ids))
  } else {
    let mut found = false
    for i = 0; i < consumed_count; i = i + 1 {
      if consumed_ids[i] == item_id {
        found = true
      }
    } where {
      proof_invariant: i >= 0 && i <= consumed_count,
      proof_invariant: if found {
        ∃ k : Int, k >= 0 && k < i && consumed_ids[k] == item_id
      } else {
        ∀ k : Int, (k >= 0 && k < i) → consumed_ids[k] != item_id
      },
      proof_reasoning: "Linear scan over consumed_ids[0..consumed_count) determines exact membership of item_id without mutating consumed_ids.",
    }
    if found {
      (false, consumed_count, pub_count, copy_receipt_ids(consumed_ids))
    } else {
      let next_len = consumed_count + 1
      let next_ids : FixedArray[Int64] = FixedArray::make(next_len, item_id)
      for j = 0; j < consumed_count; j = j + 1 {
        next_ids[j] = consumed_ids[j]
      } where {
        proof_invariant: j >= 0 && j <= consumed_count,
        proof_invariant: next_ids.length() == consumed_count + 1,
        proof_invariant: next_ids[consumed_count] == item_id,
        proof_invariant: ∀ k : Int, (k >= 0 && k < j) →
          next_ids[k] == consumed_ids[k],
        proof_reasoning: "Prefix copy preserves all prior receipt IDs in [0, consumed_count) while keeping the newly recorded item_id at index consumed_count.",
      }
      (true, next_len, pub_count + 1L, next_ids)
    }
  }
}

///|
/// [Formal specification lemma — proof-only; no production runtime caller]
/// Two-step replay refusal lemma: once `consume_once` admits `item_id` into the abstract
/// receipt state, a subsequent call with the same `item_id` is unconditionally rejected
/// and cannot advance `pub_count` a second time.
pub fn consume_once_rejects_replay(
  consumed_ids : FixedArray[Int64],
  consumed_count : Int,
  max_receipts : Int,
  item_id : Int64,
  binding_ok : Bool,
  pub_count : Int64,
) -> (Bool, Bool, Int64, Int64) where {
  proof_ensure: res => match res {
    (ok1, ok2, pub1, pub2) =>
      !ok2 &&
      pub2 == pub1 &&
      (if ok1 {
        pub1 == pub_count + 1L
      } else {
        pub1 == pub_count &&
        (item_id < 0L ||
        !binding_ok ||
        pub_count < 0L ||
        pub_count >= 9223372036854775807L ||
        max_receipts < 1 ||
        max_receipts > 1048576 ||
        consumed_count < 0 ||
        consumed_count > consumed_ids.length() ||
        consumed_count >= max_receipts ||
        (∃ k : Int, k >= 0 && k < consumed_count && consumed_ids[k] == item_id))
      })
  },
} {
  let (ok1, count1, pub1, ids1) = consume_once(
    consumed_ids, consumed_count, max_receipts, item_id, binding_ok, pub_count,
  )
  if ok1 {
    let (ok2, _, pub2, _) = consume_once(
      ids1, count1, max_receipts, item_id, true, pub1,
    )
    proof_assert !ok2
    proof_assert pub2 == pub1
    (true, ok2, pub1, pub2)
  } else {
    (false, false, pub1, pub1)
  }
}

///|
/// KernelPublishGeneration (DMT-025, DMT-026, DMT-027)
/// Authorizes exactly one contiguous pointer advance (`active_gen -> active_gen + 1`)
/// iff `active_gen >= 0`, `active_gen < Int64::max`, `candidate_gen == active_gen + 1`,
/// and all readiness/approval gates (`guard_current`, `durable_ready`, `projection_ready`,
/// `quota_ok`, `intent_bound`) hold. Any failed preparation preserves `active_gen`.
pub fn publish_generation(
  active_gen : Int64,
  candidate_gen : Int64,
  guard_current : Bool,
  durable_ready : Bool,
  projection_ready : Bool,
  quota_ok : Bool,
  intent_bound : Bool,
) -> (Bool, Int64) where {
  proof_ensure: res => match res {
    (published, next_gen) =>
      if active_gen < 0L || active_gen >= 9223372036854775807L {
        !published && next_gen == active_gen
      } else if candidate_gen == active_gen + 1L &&
        guard_current &&
        durable_ready &&
        projection_ready &&
        quota_ok &&
        intent_bound {
        published &&
        next_gen == candidate_gen &&
        next_gen == active_gen + 1L &&
        next_gen > active_gen
      } else {
        !published && next_gen == active_gen
      }
  },
} {
  if active_gen < 0L || active_gen >= 9223372036854775807L {
    (false, active_gen)
  } else if candidate_gen == active_gen + 1L &&
    guard_current &&
    durable_ready &&
    projection_ready &&
    quota_ok &&
    intent_bound {
    (true, active_gen + 1L)
  } else {
    (false, active_gen)
  }
}

///|
/// KernelValidateFrameLength (DMT-031)
/// Accepts only a bounded nonzero frame length (`1 <= frame_len <= negotiated_max_bytes <= 1048576`)
/// for an already-negotiated supported wire version (`DREAMSCAPE_WIRE_V1 = 1` or `DREAMSCAPE_WIRE_V2 = 2`).
pub fn validate_frame_length(
  version_negotiated : Bool,
  wire_version : Int,
  negotiated_max_bytes : Int,
  frame_len : Int,
) -> Bool where {
  proof_ensure: res =>
    res ==
    (version_negotiated &&
    (wire_version == 1 || wire_version == 2) &&
    negotiated_max_bytes >= 1 &&
    negotiated_max_bytes <= 1048576 &&
    frame_len >= 1 &&
    frame_len <= negotiated_max_bytes) &&
    (if res {
      frame_len > 0 &&
      frame_len <= negotiated_max_bytes &&
      frame_len <= 1048576 &&
      version_negotiated
    } else {
      true
    }),
} {
  version_negotiated &&
  (wire_version == 1 || wire_version == 2) &&
  negotiated_max_bytes >= 1 &&
  negotiated_max_bytes <= 1048576 &&
  frame_len >= 1 &&
  frame_len <= negotiated_max_bytes
}
