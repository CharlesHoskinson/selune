// Adversarial Quint Specification: 2-Step Stateful C FFI ECDSA Vault Protocol
// (`mbcrypto_vault_handle_derive_rfc6979_k` -> `mbcrypto_vault_handle_sign_scalar_ct`).
//
// Models `libs/crypto_ffi/csrc/mbcrypto.c:5547-5764` (`F:F-03` / `R1-H7a`):
//   - Step 1 (`DeriveRfc6979K`): deterministically derives RFC 6979 nonce `k`
//     inside an mlocked vault slot and binds `(bound_d, bound_gen, bound_curve,
//     bound_digest, bound_r, consumed = false, k_id)` to the returned handle.
//   - Step 2 (`SignScalar*`): computes `s = k^{-1}(z + r * d) mod n` inside a
//     zero-stack scratch workspace.
//   - Fixed mode (`FixedBoundSingleUse`): enforces `rfc6979_bound == 1`,
//     single-use `rfc6979_consumed == 0 -> 1` under mutex, exact match on
//     `(bound_d, bound_gen, bound_curve, bound_digest)`, and constant-time
//     re-verification `r == ([k]G).x mod n` (burning `consumed` on tamper).
//   - Negative control (`BuggyUnboundK`): models an unbound 2-step FFI without
//     slot binding, single-use consumption, or `r` verification, exposing the
//     classic linear key-extraction oracle (`k = (z1 - z2)/(s1 - s2)` and
//     `d = (s1 * k - z1)/r`).
//
// Scope:
//   - Covers: nonce-slot binding to `(d_token, d_gen, curve, digest, r)`,
//     single-use atomic consumption, digest/r forgery, nonce replay, wrong-key
//     or stale-generation substitution, key rotation, and negative control.
//   - Does NOT cover: finite-field arithmetic mod n, low-S normalization,
//     `mlock`/fork guards, or constant-time microarchitectural timing.
//   - Update rule: update and re-verify this spec before altering 2-step vault
//     signing preconditions in `libs/crypto_ffi/csrc/mbcrypto.c`.

module VaultSplitFfiTypes {
  type VaultFfiMode =
    | FixedBoundSingleUse
    | BuggyUnboundK

  type CurveId =
    | CurveSecp256k1
    | CurveP256

  type KSlot = {
    bound_d: int,
    bound_gen: int,
    bound_curve: CurveId,
    bound_digest: int,
    bound_r: int,
    consumed: bool,
    k_id: int,
  }

  type ReleasedAudit = {
    k_id: int,
    used_d: int,
    used_gen: int,
    used_curve: CurveId,
    used_digest: int,
    used_r: int,
  }

  type VaultAction =
    | ActInit
    | ActDeriveRfc6979K
    | ActSignScalarHonest
    | ActSignScalarForgeDigestAllowed
    | ActSignScalarForgeDigestBlocked
    | ActSignScalarForgeRAllowed
    | ActSignScalarForgeRBlocked
    | ActSignScalarReplayKAllowed
    | ActSignScalarReplayKBlocked
    | ActSignScalarWrongDAllowed
    | ActSignScalarWrongDBlocked
    | ActRotateVaultKey
}

module VaultSplitFfiCore {
  import VaultSplitFfiTypes.*

  const INIT_MODE: VaultFfiMode

  pure val CURVES: Set[CurveId] = Set(CurveSecp256k1, CurveP256)
  pure val DIGESTS: Set[int] = Set(1, 2, 3)
  pure val RETRIES: Set[int] = Set(0, 1)
  pure val MAX_K_HANDLES: int = 6
  pure val MAX_GEN: int = 2

  // =========================================================================
  // State Variables
  // =========================================================================

  // Active secret signing key handle token and live generation epoch.
  var d_token: int
  var d_gen: int
  // Vault nonce slots: handle -> bound RFC 6979 slot metadata.
  var k_slots: int -> KSlot
  // Observable released signatures as `(k_id, r, digest)` tuples.
  var released_sigs: Set[(int, int, int)]
  // Fixed or negative-control FFI enforcement mode.
  var mode: VaultFfiMode

  // Handle allocator, ground-truth derivation bindings, release audit, and telemetry.
  var next_handle: int
  var k_truth: int -> KSlot
  var released_audit: Set[ReleasedAudit]
  var blocked_attacks: Set[str]
  var last_action: VaultAction

  // =========================================================================
  // Pure Cryptographic Abstraction Helpers
  // =========================================================================

  pure def curveTag(c: CurveId): int =
    match c {
      | CurveSecp256k1 => 1
      | CurveP256 => 2
    }

  pure def otherCurve(c: CurveId): CurveId =
    match c {
      | CurveSecp256k1 => CurveP256
      | CurveP256 => CurveSecp256k1
    }

  // Injective deterministic model of RFC 6979 nonce derivation.
  pure def deriveKId(d: int, gen: int, curve: CurveId, digest: int, retry: int): int =
    d * 10000 + gen * 1000 + curveTag(curve) * 100 + digest * 10 + retry

  // Injective deterministic model of `r = ([k]G).x mod n`.
  pure def deriveR(k_id: int): int =
    k_id * 17 + 3

  // Forged caller-supplied `r'` differing from `([k]G).x mod n`.
  pure def forgedR(bound_r: int): int =
    bound_r + 1

  // =========================================================================
  // Initialization
  // =========================================================================

  action init: bool = all {
    d_token' = 1,
    d_gen' = 1,
    k_slots' = Map(),
    released_sigs' = Set(),
    mode' = INIT_MODE,
    next_handle' = 1,
    k_truth' = Map(),
    released_audit' = Set(),
    blocked_attacks' = Set(),
    last_action' = ActInit,
  }

  // =========================================================================
  // Protocol & Adversary Transitions
  // =========================================================================

  // Step 1: Derive RFC 6979 nonce `k` bound to `(d_token, d_gen, curve, digest)`
  // and its deterministic `bound_r = ([k]G).x mod n`.
  action DeriveRfc6979K(curve: CurveId, digest: int, retry: int): bool = {
    val kid = deriveKId(d_token, d_gen, curve, digest, retry)
    val br = deriveR(kid)
    val slot: KSlot = {
      bound_d: d_token,
      bound_gen: d_gen,
      bound_curve: curve,
      bound_digest: digest,
      bound_r: br,
      consumed: false,
      k_id: kid,
    }
    all {
      next_handle <= MAX_K_HANDLES,
      CURVES.contains(curve),
      DIGESTS.contains(digest),
      RETRIES.contains(retry),
      d_token' = d_token,
      d_gen' = d_gen,
      k_slots' = k_slots.put(next_handle, slot),
      released_sigs' = released_sigs,
      mode' = mode,
      next_handle' = next_handle + 1,
      k_truth' = k_truth.put(kid, slot),
      released_audit' = released_audit,
      blocked_attacks' = blocked_attacks,
      last_action' = ActDeriveRfc6979K,
    }
  }

  // Step 2 (Honest): Sign scalar using matching `(d_token, d_gen, curve, digest, r)`
  // on an unconsumed `k` handle, atomically marking `consumed = true`.
  action SignScalarHonest(h: int): bool = all {
    k_slots.keys().contains(h),
    {
      val slot = k_slots.get(h)
      val audit: ReleasedAudit = {
        k_id: slot.k_id,
        used_d: d_token,
        used_gen: d_gen,
        used_curve: slot.bound_curve,
        used_digest: slot.bound_digest,
        used_r: slot.bound_r,
      }
      all {
        not(slot.consumed),
        slot.bound_d == d_token,
        slot.bound_gen == d_gen,
        d_token' = d_token,
        d_gen' = d_gen,
        k_slots' = k_slots.put(h, { ...slot, consumed: true }),
        released_sigs' = released_sigs.union(Set((slot.k_id, slot.bound_r, slot.bound_digest))),
        mode' = mode,
        next_handle' = next_handle,
        k_truth' = k_truth,
        released_audit' = released_audit.union(Set(audit)),
        blocked_attacks' = blocked_attacks,
        last_action' = ActSignScalarHonest,
      }
    },
  }

  // Adversary 1: Supply a forged digest `forged_digest != slot.bound_digest`
  // with an existing `k` handle.
  // - `FixedBoundSingleUse`: rejected by CT `bound_digest32` equality check.
  // - `BuggyUnboundK`: accepted, leaking a signature on `forged_digest` under `k_id`.
  action SignScalarForgeDigest(h: int, forged_digest: int): bool = all {
    k_slots.keys().contains(h),
    DIGESTS.contains(forged_digest),
    {
      val slot = k_slots.get(h)
      val allow = (mode == BuggyUnboundK)
      val audit: ReleasedAudit = {
        k_id: slot.k_id,
        used_d: slot.bound_d,
        used_gen: slot.bound_gen,
        used_curve: slot.bound_curve,
        used_digest: forged_digest,
        used_r: slot.bound_r,
      }
      all {
        forged_digest != slot.bound_digest,
        d_token' = d_token,
        d_gen' = d_gen,
        k_slots' = k_slots,
        released_sigs' = if (allow) {
          released_sigs.union(Set((slot.k_id, slot.bound_r, forged_digest)))
        } else {
          released_sigs
        },
        mode' = mode,
        next_handle' = next_handle,
        k_truth' = k_truth,
        released_audit' = if (allow) {
          released_audit.union(Set(audit))
        } else {
          released_audit
        },
        blocked_attacks' = if (allow) {
          blocked_attacks
        } else {
          blocked_attacks.union(Set("forge_digest"))
        },
        last_action' = if (allow) {
          ActSignScalarForgeDigestAllowed
        } else {
          ActSignScalarForgeDigestBlocked
        },
      }
    },
  }

  // Adversary 2: Supply a forged `r' != ([k]G).x mod n` with an existing `k` handle.
  // - `FixedBoundSingleUse`: rejected by CT `r == ([k]G).x mod n` check (and burns
  //   `consumed = true` if slot was live for current `(d_token, d_gen)`).
  // - `BuggyUnboundK`: accepted, releasing a signature with forged `r'`.
  action SignScalarForgeR(h: int): bool = all {
    k_slots.keys().contains(h),
    {
      val slot = k_slots.get(h)
      val allow = (mode == BuggyUnboundK)
      val badR = forgedR(slot.bound_r)
      val burnedSlot = if (not(allow) and not(slot.consumed) and slot.bound_d == d_token and slot.bound_gen == d_gen) {
        { ...slot, consumed: true }
      } else {
        slot
      }
      val audit: ReleasedAudit = {
        k_id: slot.k_id,
        used_d: slot.bound_d,
        used_gen: slot.bound_gen,
        used_curve: slot.bound_curve,
        used_digest: slot.bound_digest,
        used_r: badR,
      }
      all {
        d_token' = d_token,
        d_gen' = d_gen,
        k_slots' = k_slots.put(h, burnedSlot),
        released_sigs' = if (allow) {
          released_sigs.union(Set((slot.k_id, badR, slot.bound_digest)))
        } else {
          released_sigs
        },
        mode' = mode,
        next_handle' = next_handle,
        k_truth' = k_truth,
        released_audit' = if (allow) {
          released_audit.union(Set(audit))
        } else {
          released_audit
        },
        blocked_attacks' = if (allow) {
          blocked_attacks
        } else {
          blocked_attacks.union(Set("forge_r"))
        },
        last_action' = if (allow) {
          ActSignScalarForgeRAllowed
        } else {
          ActSignScalarForgeRBlocked
        },
      }
    },
  }

  // Adversary 3: Replay an already-consumed `k` handle with a second digest
  // `alt_digest != slot.bound_digest` (direct 2-signature linear key extraction!).
  // - `FixedBoundSingleUse`: rejected by `rfc6979_consumed != 0` & digest check.
  // - `BuggyUnboundK`: accepted, emitting a second signature under the same `k_id`.
  action SignScalarReplayK(h: int, alt_digest: int): bool = all {
    k_slots.keys().contains(h),
    DIGESTS.contains(alt_digest),
    {
      val slot = k_slots.get(h)
      val allow = (mode == BuggyUnboundK)
      val audit: ReleasedAudit = {
        k_id: slot.k_id,
        used_d: slot.bound_d,
        used_gen: slot.bound_gen,
        used_curve: slot.bound_curve,
        used_digest: alt_digest,
        used_r: slot.bound_r,
      }
      all {
        slot.consumed,
        alt_digest != slot.bound_digest,
        d_token' = d_token,
        d_gen' = d_gen,
        k_slots' = k_slots,
        released_sigs' = if (allow) {
          released_sigs.union(Set((slot.k_id, slot.bound_r, alt_digest)))
        } else {
          released_sigs
        },
        mode' = mode,
        next_handle' = next_handle,
        k_truth' = k_truth,
        released_audit' = if (allow) {
          released_audit.union(Set(audit))
        } else {
          released_audit
        },
        blocked_attacks' = if (allow) {
          blocked_attacks
        } else {
          blocked_attacks.union(Set("replay_k"))
        },
        last_action' = if (allow) {
          ActSignScalarReplayKAllowed
        } else {
          ActSignScalarReplayKBlocked
        },
      }
    },
  }

  // Adversary 4: Substitute a mismatched key token, stale/wrong generation, or
  // wrong curve when calling `sign_scalar` with handle `h`.
  // - `FixedBoundSingleUse`: rejected by `(bound_d, bound_gen, bound_curve)` check.
  // - `BuggyUnboundK`: accepted, signing with an unbound `(d, gen, curve)`.
  action SignScalarWrongD(h: int, wrong_d: int, wrong_gen: int, wrong_curve: CurveId): bool = all {
    k_slots.keys().contains(h),
    CURVES.contains(wrong_curve),
    {
      val slot = k_slots.get(h)
      val allow = (mode == BuggyUnboundK)
      val mismatch = (wrong_d != slot.bound_d or wrong_gen != slot.bound_gen or wrong_curve != slot.bound_curve)
      val audit: ReleasedAudit = {
        k_id: slot.k_id,
        used_d: wrong_d,
        used_gen: wrong_gen,
        used_curve: wrong_curve,
        used_digest: slot.bound_digest,
        used_r: slot.bound_r,
      }
      all {
        mismatch,
        d_token' = d_token,
        d_gen' = d_gen,
        k_slots' = k_slots,
        released_sigs' = if (allow) {
          released_sigs.union(Set((slot.k_id, slot.bound_r, slot.bound_digest)))
        } else {
          released_sigs
        },
        mode' = mode,
        next_handle' = next_handle,
        k_truth' = k_truth,
        released_audit' = if (allow) {
          released_audit.union(Set(audit))
        } else {
          released_audit
        },
        blocked_attacks' = if (allow) {
          blocked_attacks
        } else {
          blocked_attacks.union(Set("wrong_d"))
        },
        last_action' = if (allow) {
          ActSignScalarWrongDAllowed
        } else {
          ActSignScalarWrongDBlocked
        },
      }
    },
  }

  // Rotate the live signing key token & generation epoch (invalidates prior k-slots
  // for honest signing under the new key).
  action RotateVaultKey: bool = all {
    k_slots.keys().size() > 0,
    d_gen < MAX_GEN,
    d_token' = d_token + 1,
    d_gen' = d_gen + 1,
    k_slots' = k_slots,
    released_sigs' = released_sigs,
    mode' = mode,
    next_handle' = next_handle,
    k_truth' = k_truth,
    released_audit' = released_audit,
    blocked_attacks' = blocked_attacks,
    last_action' = ActRotateVaultKey,
  }

  action step: bool = {
    val handles = k_slots.keys()
    val consumedHandles = handles.filter(h => k_slots.get(h).consumed)
    any {
      {
        nondet curve = CURVES.oneOf()
        nondet digest = DIGESTS.oneOf()
        nondet retry = RETRIES.oneOf()
        DeriveRfc6979K(curve, digest, retry)
      },
      {
        nondet h = handles.oneOf()
        SignScalarHonest(h)
      },
      {
        nondet h = handles.oneOf()
        nondet fd = DIGESTS.oneOf()
        SignScalarForgeDigest(h, fd)
      },
      {
        nondet h = handles.oneOf()
        SignScalarForgeR(h)
      },
      {
        nondet h = consumedHandles.oneOf()
        nondet ad = DIGESTS.oneOf()
        SignScalarReplayK(h, ad)
      },
      {
        nondet h = handles.oneOf()
        val s = k_slots.get(h)
        any {
          SignScalarWrongD(h, s.bound_d + 1, s.bound_gen, s.bound_curve),
          SignScalarWrongD(h, s.bound_d, s.bound_gen + 1, s.bound_curve),
          SignScalarWrongD(h, s.bound_d, s.bound_gen, otherCurve(s.bound_curve)),
        }
      },
      RotateVaultKey,
    }
  }

  // =========================================================================
  // Safety Invariants
  // =========================================================================

  // Clause 1: NO two released signatures ever share the same `k_id` with
  // differing `(r, digest)` (prevents linear algebra recovery of `k` and `d`).
  val NoTwoSigsSameKDiffPair: bool =
    released_sigs.forall(s1 =>
      released_sigs.forall(s2 =>
        (s1._1 == s2._1) implies (s1._2 == s2._2 and s1._3 == s2._3)
      )
    )

  // Clause 2: Every released signature corresponds to a derived `k_id` and
  // matches its bound `(d, gen, curve, digest, r)`.
  val AllReleasedMatchBinding: bool = and {
    released_sigs == released_audit.map(a => (a.k_id, a.used_r, a.used_digest)),
    released_audit.forall(a =>
      k_truth.keys().contains(a.k_id) and {
        val b = k_truth.get(a.k_id)
        and {
          a.used_d == b.bound_d,
          a.used_gen == b.bound_gen,
          a.used_curve == b.bound_curve,
          a.used_digest == b.bound_digest,
          a.used_r == b.bound_r,
        }
      }
    ),
  }

  val NoLinearKeyExtraction: bool = and {
    NoTwoSigsSameKDiffPair,
    AllReleasedMatchBinding,
  }

  // =========================================================================
  // Reachability Witnesses (confirm every adversary class runs & is blocked)
  // =========================================================================

  val WitHonestRelease: bool = released_sigs.size() >= 1
  val WitBlockedForgeDigest: bool = blocked_attacks.contains("forge_digest")
  val WitBlockedForgeR: bool = blocked_attacks.contains("forge_r")
  val WitBlockedReplayK: bool = blocked_attacks.contains("replay_k")
  val WitBlockedWrongD: bool = blocked_attacks.contains("wrong_d")
  val WitAllFourAttacksBlocked: bool =
    blocked_attacks == Set("forge_digest", "forge_r", "replay_k", "wrong_d")
}

// ===========================================================================
// Positive Model (Fixed Bound Single-Use C FFI — `mbcrypto.c` R1-H7a / F-03)
// ===========================================================================
module VaultSplitFfiSafe {
  import VaultSplitFfiTypes.*
  import VaultSplitFfiCore(INIT_MODE = FixedBoundSingleUse).*

  // Deterministic scenario: derive k -> honest sign -> attempt ALL 4 attacks
  // (forge digest, forge r, replay k, wrong d/gen/curve) -> all 4 rejected!
  run allFourAdversaryAttacksBlockedTest =
    init
      .then(DeriveRfc6979K(CurveSecp256k1, 1, 0))
      .then(SignScalarForgeDigest(1, 2))
      .then(SignScalarWrongD(1, 2, 1, CurveSecp256k1))
      .then(SignScalarHonest(1))
      .then(SignScalarReplayK(1, 2))
      .then(DeriveRfc6979K(CurveP256, 2, 0))
      .then(SignScalarForgeR(2))
      .expect(
        NoLinearKeyExtraction and
        WitAllFourAttacksBlocked and
        released_sigs.size() == 1 and
        k_slots.get(1).consumed and
        k_slots.get(2).consumed
      )

  // Deterministic scenario: key rotation invalidates stale k-slot for wrong-d use.
  run keyRotationBlocksStaleSlotTest =
    init
      .then(DeriveRfc6979K(CurveSecp256k1, 1, 0))
      .then(RotateVaultKey)
      .then(SignScalarWrongD(1, 2, 2, CurveSecp256k1))
      .expect(
        NoLinearKeyExtraction and
        released_sigs.size() == 0 and
        blocked_attacks.contains("wrong_d")
      )
}

// ===========================================================================
// Negative Control (F:F-03 — Buggy Unbound 2-Step FFI -> Key Extraction Oracle)
// ===========================================================================
module VaultSplitFfiBuggyUnbound {
  import VaultSplitFfiTypes.*
  import VaultSplitFfiCore(INIT_MODE = BuggyUnboundK).*

  // Reproduces F:F-03 linear key-extraction oracle in 3 steps:
  // DeriveRfc6979K -> SignScalarHonest(z=1) -> SignScalarReplayK(z=2)
  // yields TWO signatures with identical k_id and differing digests (1 vs 2)!
  run ff03LinearKeyExtraction3StepTest =
    init
      .then(DeriveRfc6979K(CurveSecp256k1, 1, 0))
      .then(SignScalarHonest(1))
      .then(SignScalarReplayK(1, 2))
      .expect(
        not(NoTwoSigsSameKDiffPair) and
        not(NoLinearKeyExtraction) and
        released_sigs.size() == 2
      )

  // Reproduces forged-r key-extraction oracle in 3 steps:
  // DeriveRfc6979K -> SignScalarHonest(r) -> SignScalarForgeR(r+1).
  run ff03ForgeR3StepTest =
    init
      .then(DeriveRfc6979K(CurveP256, 1, 0))
      .then(SignScalarHonest(1))
      .then(SignScalarForgeR(1))
      .expect(
        not(NoTwoSigsSameKDiffPair) and
        not(NoLinearKeyExtraction) and
        released_sigs.size() == 2
      )
}
