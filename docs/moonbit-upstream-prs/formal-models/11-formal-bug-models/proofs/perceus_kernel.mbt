///|
/// Bug Model 1 — Perceus CLAM RC Exit-Free `Lloop` UAF & Double-Free Z3 Kernel.
/// Proves:
/// 1. `no_uaf_on_borrowed_loop`: with explicit borrow guard (`!is_borrowed`),
///    borrowed params and borrowed immutable field projections retain `rc >= 1`
///    upon entering an exit-free loop (`has_exit == false`), eliminating UAF.
/// 2. `no_double_free`: caller-owned object passed borrowed across an exit-free
///    loop retains its exact caller RC, so caller cleanup never double-frees.
/// 3. `rc_positive_during_loop`: every borrowed binding (`opts`, `opts.host`,
///    `opts.allow_repos`, `s`) remains strictly positive (`rc >= 1`) throughout
///    loop entry & execution while callee-owned locals are still reclaimed (`rc == 0`).
/// 4. `mode3_getfield_base_live`: tracking `GetField(opts, i)` read-uses keeps
///    `opts` live at function entry prior to projection loads.
/// 5. `buggy_exit_free_drops_borrowed_witness`: constructive Z3 witness proving
///    the unguarded borrow-by-liveness pass drops an `rc == 1` borrowed field to `0`.

///|
/// Guarded Perceus drop-insertion step for a single binding across a CFG edge.
/// Fixed rule (Section 6.1): emit decref iff `!live_after && !is_borrowed`.
pub fn guarded_rc_after_edge(
  rc : Int64,
  is_borrowed : Bool,
  live_after : Bool,
) -> Int64 where {
  proof_require: valid_rc(rc),
  proof_ensure: res => guarded_rc_post(res, rc, is_borrowed, live_after),
} {
  if !live_after && !is_borrowed {
    rc - 1L
  } else {
    rc
  }
}

///|
/// Buggy MoonBit 1.0 RC1 Perceus drop-insertion step (relies only on `live_after`,
/// ignoring `is_borrowed`). When `has_exit == false`, `live_after` becomes `false`
/// for borrowed bindings not syntactically referenced in the loop body.
pub fn buggy_rc_after_edge(rc : Int64, live_after : Bool) -> Int64 where {
  proof_require: valid_rc(rc),
  proof_ensure: res => buggy_rc_post(res, rc, live_after),
} {
  if !live_after {
    rc - 1L
  } else {
    rc
  }
}

///|
/// Proves `no_uaf_on_borrowed_loop`: for ANY borrowed binding (`opts.host`,
/// `opts.allow_repos`, or borrowed param `s`) with initial `rc >= 1`, entering an
/// exit-free loop (`has_exit == false`, `body_mentions_var == false`) under the
/// fixed guarded pass leaves `rc_in_loop >= 1` (dereference is never UAF).
pub fn no_uaf_on_borrowed_loop(
  initial_rc : Int64,
  has_exit : Bool,
  body_mentions_var : Bool,
) -> Bool where {
  proof_require: valid_rc(initial_rc),
  proof_ensure: res => res == true,
} {
  let live_in_loop = body_mentions_var || has_exit
  let rc_at_loop_deref = guarded_rc_after_edge(initial_rc, true, live_in_loop)
  rc_at_loop_deref >= 1L && rc_at_loop_deref == initial_rc
}

///|
/// Proves `no_double_free`: when caller holds ownership (`initial_rc >= 1`) and
/// passes a value borrowed to a callee with an exit-free loop, the guarded callee
/// emits zero decrefs on the borrowed value; when caller later drops its single
/// owned reference, `rc_after_caller_drop == initial_rc - 1 >= 0` with zero
/// double-free (`rc_before_caller_drop >= 1`).
pub fn no_double_free(
  initial_rc : Int64,
  has_exit : Bool,
  body_mentions_var : Bool,
) -> Bool where {
  proof_require: valid_rc(initial_rc),
  proof_ensure: res => res == true,
} {
  let live_in_loop = body_mentions_var || has_exit
  let rc_after_callee = guarded_rc_after_edge(initial_rc, true, live_in_loop)
  let caller_drop_safe = rc_after_callee >= 1L
  let rc_after_caller_drop = rc_after_callee - 1L
  caller_drop_safe && rc_after_caller_drop == initial_rc - 1L && rc_after_caller_drop >= 0L
}

///|
/// Proves `rc_positive_during_loop`: across all four borrowed objects (`opts`,
/// `opts.host`, `opts.allow_repos`, `param_s`) entering an exit-free loop,
/// EVERY borrowed object stays strictly `rc >= 1`, while a dead callee-owned
/// local (`local_rc == 1L`, `is_borrowed == false`) IS reclaimed to `0L` (no leak).
pub fn rc_positive_during_loop(
  opts_rc : Int64,
  host_rc : Int64,
  repos_rc : Int64,
  param_s_rc : Int64,
) -> Bool where {
  proof_require: valid_rc(opts_rc) &&
    valid_rc(host_rc) &&
    valid_rc(repos_rc) &&
    valid_rc(param_s_rc),
  proof_ensure: res => res == true,
} {
  let opts_loop = guarded_rc_after_edge(opts_rc, true, false)
  let host_loop = guarded_rc_after_edge(host_rc, true, false)
  let repos_loop = guarded_rc_after_edge(repos_rc, true, false)
  let s_loop = guarded_rc_after_edge(param_s_rc, true, false)
  let local_after = guarded_rc_after_edge(1L, false, false)
  opts_loop >= 1L &&
  host_loop >= 1L &&
  repos_loop >= 1L &&
  s_loop >= 1L &&
  local_after == 0L
}

///|
/// Proves Mode 3 fix: marking `GetField(opts, i)` as a read-use keeps `opts`
/// live at function entry (`live_at_entry == true`), so even before borrow-guard
/// checking, no `decref(opts)` can be hoisted above `GetField(opts, host)`.
pub fn mode3_getfield_base_live(
  opts_rc : Int64,
  has_preloop_getfield : Bool,
) -> Bool where {
  proof_require: valid_rc(opts_rc) && has_preloop_getfield,
  proof_ensure: res => res == true,
} {
  let live_at_entry = has_preloop_getfield
  let opts_before_getfield = guarded_rc_after_edge(opts_rc, true, live_at_entry)
  opts_before_getfield == opts_rc && opts_before_getfield >= 1L
}

///|
/// Constructive bug witness: proves that in the unguarded MoonBit 1.0 RC1 pass,
/// a borrowed dynamic field with `rc == 1L` entering an exit-free loop
/// (`live_in_loop == false`) drops to `rc == 0L` (freed before loop dereference!).
pub fn buggy_exit_free_drops_borrowed_witness() -> Bool where {
  proof_ensure: res => res == true,
} {
  let rc_in_loop = buggy_rc_after_edge(1L, false)
  rc_in_loop == 0L
}
