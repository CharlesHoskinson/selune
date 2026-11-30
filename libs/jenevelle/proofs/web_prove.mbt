///|
/// Formally verified pure-Int arithmetic kernels for Jenevelle (`libs/jenevelle/proofs/web_prove.mbt`).
/// Discharged via `moon prove` (Z3) under both the default mathematical-Int prelude and the
/// 32-bit machine-Int prelude (`prelude_proof_machine_int`).
///
/// Boolean parameters and flags use bounded `Int` values (`0 <= flag && flag <= 1`) so linear
/// arithmetic proof goals remain concise across both preludes. Each kernel proves a scoped
/// arithmetic/state-transition sub-invariant; wider behavioral and browser integration guarantees
/// are tracked separately in `libs/jenevelle/obligations.mars`.

///|
/// `SWB-005` arithmetic sub-invariant: keyed VDOM reconciliation count conservation.
/// Domain boundary: `0 <= prev_len <= 100000`, `0 <= next_len <= 100000`,
/// `0 <= kept <= min(prev_len, next_len)`.
/// Returns `(inserted, removed)` preserving `kept + inserted == next_len` and `kept + removed == prev_len`.
pub fn keyed_diff_conserved(
  prev_len : Int,
  next_len : Int,
  kept : Int,
) -> (Int, Int) where {
  proof_require: 0 <= prev_len &&
  prev_len <= 100000 &&
  0 <= next_len &&
  next_len <= 100000 &&
  0 <= kept &&
  kept <= prev_len &&
  kept <= next_len,
  proof_ensure: res => {
    match res {
      (inserted, removed) =>
        0 <= inserted &&
        0 <= removed &&
        inserted == next_len - kept &&
        removed == prev_len - kept &&
        kept + inserted == next_len &&
        kept + removed == prev_len
    }
  },
} {
  (next_len - kept, prev_len - kept)
}

///|
/// `SWB-006` arithmetic sub-invariant: wrapping-epoch generation advancement with fail-closed exhaustion.
/// Returns `(next_epoch, next_gen, exhausted)` staying closed in `[0, 1000000] x [0, 1000000]`.
/// Never silently saturates: wraps `gen` to `1` and increments `epoch` at `1000000`, and sets
/// `exhausted == 1` only when both `active_epoch` and `active_gen` are at `1000000`.
pub fn command_gen_step(
  active_epoch : Int,
  active_gen : Int,
) -> (Int, Int, Int) where {
  proof_require: 0 <= active_epoch &&
  active_epoch <= 1000000 &&
  0 <= active_gen &&
  active_gen <= 1000000,
  proof_ensure: res => {
    match res {
      (next_epoch, next_gen, exhausted) =>
        0 <= next_epoch &&
        next_epoch <= 1000000 &&
        0 <= next_gen &&
        next_gen <= 1000000 &&
        0 <= exhausted &&
        exhausted <= 1 &&
        (if active_gen < 1000000 {
          exhausted == 0 &&
          next_epoch == active_epoch &&
          next_gen == active_gen + 1 &&
          next_gen >= 1
        } else if active_epoch < 1000000 {
          exhausted == 0 && next_epoch == active_epoch + 1 && next_gen == 1
        } else {
          exhausted == 1 &&
          next_epoch == active_epoch &&
          next_gen == active_gen
        })
    }
  },
} {
  if active_gen < 1000000 {
    (active_epoch, active_gen + 1, 0)
  } else if active_epoch < 1000000 {
    (active_epoch + 1, 1, 0)
  } else {
    (active_epoch, active_gen, 1)
  }
}

///|
/// `SWB-006` / `SWB-024` arithmetic sub-invariant: `Latest` switch-mode completion acceptance guard.
/// Returns `1` iff the owner is mounted (`mounted == 1`), a command was issued (`active_gen > 0`),
/// and `(completed_epoch, completed_gen)` matches `(active_epoch, active_gen)`.
pub fn command_switch_latest(
  active_epoch : Int,
  active_gen : Int,
  completed_epoch : Int,
  completed_gen : Int,
  mounted : Int,
) -> Int where {
  proof_require: 0 <= active_epoch &&
  active_epoch <= 1000000 &&
  0 <= active_gen &&
  active_gen <= 1000000 &&
  0 <= completed_epoch &&
  completed_epoch <= 1000000 &&
  0 <= completed_gen &&
  completed_gen <= 1000000 &&
  0 <= mounted &&
  mounted <= 1,
  proof_ensure: res => {
    0 <= res &&
    res <= 1 &&
    (if mounted == 1 &&
      active_gen > 0 &&
      completed_epoch == active_epoch &&
      completed_gen == active_gen {
      res == 1
    } else {
      res == 0
    })
  },
} {
  if mounted == 1 &&
    active_gen > 0 &&
    completed_epoch == active_epoch &&
    completed_gen == active_gen {
    1
  } else {
    0
  }
}

///|
/// `SWB-008` / `SWB-025` arithmetic sub-invariant: delegated capture event dispatch policy.
/// Returns `(do_prevent_default, do_stop_propagation)`.
/// Proves `stop == 0` always and `opt_passive == 1 => prevent == 0` (rejecting `passive && prevent_default`).
pub fn event_dispatch_prevent(
  has_msg : Int,
  opt_prevent : Int,
  opt_passive : Int,
) -> (Int, Int) where {
  proof_require: 0 <= has_msg &&
  has_msg <= 1 &&
  0 <= opt_prevent &&
  opt_prevent <= 1 &&
  0 <= opt_passive &&
  opt_passive <= 1,
  proof_ensure: res => {
    match res {
      (prevent, stop) =>
        0 <= prevent &&
        prevent <= 1 &&
        stop == 0 &&
        (if opt_passive == 1 {
          prevent == 0
        } else if has_msg == 1 && opt_prevent == 1 {
          prevent == 1
        } else {
          prevent == 0
        })
    }
  },
} {
  if opt_passive == 0 && has_msg == 1 && opt_prevent == 1 {
    (1, 0)
  } else {
    (0, 0)
  }
}

///|
/// `SWB-009` arithmetic sub-invariant: controlled input IME write gate & exact UTF-16 caret clamp.
/// Returns `(write_dom, cs, ce, reversed)` proving exact `cs == min(sel_start, next_len)`,
/// `ce == min(sel_end, next_len)`, and `reversed == 1` iff `sel_start > sel_end`, so selection
/// direction is preserved instead of silently swapped.
pub fn controlled_caret_clamp(
  composing : Int,
  next_len : Int,
  sel_start : Int,
  sel_end : Int,
) -> (Int, Int, Int, Int) where {
  proof_require: 0 <= composing &&
  composing <= 1 &&
  0 <= next_len &&
  next_len <= 1000000000 &&
  0 <= sel_start &&
  sel_start <= 1000000000 &&
  0 <= sel_end &&
  sel_end <= 1000000000,
  proof_ensure: res => {
    match res {
      (write_dom, cs, ce, reversed) =>
        0 <= write_dom &&
        write_dom <= 1 &&
        0 <= cs &&
        cs <= next_len &&
        0 <= ce &&
        ce <= next_len &&
        0 <= reversed &&
        reversed <= 1 &&
        (if composing == 1 { write_dom == 0 } else { write_dom == 1 }) &&
        (if sel_start <= next_len { cs == sel_start } else { cs == next_len }) &&
        (if sel_end <= next_len { ce == sel_end } else { ce == next_len }) &&
        (if sel_start > sel_end { reversed == 1 } else { reversed == 0 })
    }
  },
} {
  let cs = if sel_start > next_len { next_len } else { sel_start }
  let ce = if sel_end > next_len { next_len } else { sel_end }
  let reversed = if sel_start > sel_end { 1 } else { 0 }
  let write_dom = if composing == 1 { 0 } else { 1 }
  (write_dom, cs, ce, reversed)
}

///|
/// `SWB-010` arithmetic sub-invariant: modal `<dialog>` stack depth transition.
/// Operations: `op == 1` push/open, `op == 0` pop top, `op == 2` remove non-top modal.
/// Returns `(next_depth, restore_focus, ok)`, rejecting push overflow (`depth == 32`),
/// empty pop (`depth == 0`), and invalid non-top removal (`depth < 2`) with `ok == 0`.
pub fn modal_stack_step(depth : Int, op : Int) -> (Int, Int, Int) where {
  proof_require: 0 <= depth && depth <= 32 && 0 <= op && op <= 2,
  proof_ensure: res => {
    match res {
      (next_depth, restore_focus, ok) =>
        0 <= next_depth &&
        next_depth <= 32 &&
        0 <= restore_focus &&
        restore_focus <= 1 &&
        0 <= ok &&
        ok <= 1 &&
        (if op == 0 && depth > 0 {
          next_depth == depth - 1 && restore_focus == 1 && ok == 1
        } else if op == 1 && depth < 32 {
          next_depth == depth + 1 && restore_focus == 0 && ok == 1
        } else if op == 2 && depth >= 2 {
          next_depth == depth - 1 && restore_focus == 0 && ok == 1
        } else {
          next_depth == depth && restore_focus == 0 && ok == 0
        })
    }
  },
} {
  if op == 0 && depth > 0 {
    (depth - 1, 1, 1)
  } else if op == 1 && depth < 32 {
    (depth + 1, 0, 1)
  } else if op == 2 && depth >= 2 {
    (depth - 1, 0, 1)
  } else {
    (depth, 0, 0)
  }
}

///|
/// `SWB-012` / `SWB-019` arithmetic sub-invariant: CAS-guarded storage publication transition.
/// Returns `(committed, next_buf, next_rev, exhausted)`.
/// Stays strictly closed in `0 <= next_rev <= 1000000` by returning `exhausted == 1` at `1000000`.
/// Succeeds iff `expected_rev == active_rev && active_rev < 1000000 && stage_ok == 1 &&
/// index_ok == 1 && lock_held == 1 && raced == 0`.
pub fn storage_cas_commit(
  active_buf : Int,
  active_rev : Int,
  expected_rev : Int,
  stage_ok : Int,
  index_ok : Int,
  lock_held : Int,
  raced : Int,
) -> (Int, Int, Int, Int) where {
  proof_require: 0 <= active_buf &&
  active_buf <= 1 &&
  0 <= active_rev &&
  active_rev <= 1000000 &&
  0 <= expected_rev &&
  expected_rev <= 1000000 &&
  0 <= stage_ok &&
  stage_ok <= 1 &&
  0 <= index_ok &&
  index_ok <= 1 &&
  0 <= lock_held &&
  lock_held <= 1 &&
  0 <= raced &&
  raced <= 1,
  proof_ensure: res => {
    match res {
      (committed, next_buf, next_rev, exhausted) =>
        0 <= committed &&
        committed <= 1 &&
        0 <= next_buf &&
        next_buf <= 1 &&
        0 <= next_rev &&
        next_rev <= 1000000 &&
        next_rev >= active_rev &&
        0 <= exhausted &&
        exhausted <= 1 &&
        (if active_rev == 1000000 {
          exhausted == 1 && committed == 0
        } else {
          exhausted == 0
        }) &&
        (if expected_rev == active_rev &&
          active_rev < 1000000 &&
          stage_ok == 1 &&
          index_ok == 1 &&
          lock_held == 1 &&
          raced == 0 {
          committed == 1 &&
          next_buf == 1 - active_buf &&
          next_rev == active_rev + 1
        } else {
          committed == 0 && next_buf == active_buf && next_rev == active_rev
        })
    }
  },
} {
  let exhausted = if active_rev == 1000000 { 1 } else { 0 }
  if expected_rev == active_rev &&
    active_rev < 1000000 &&
    stage_ok == 1 &&
    index_ok == 1 &&
    lock_held == 1 &&
    raced == 0 {
    (1, 1 - active_buf, active_rev + 1, 0)
  } else {
    (0, active_buf, active_rev, exhausted)
  }
}

///|
/// `SWB-017` / `SWB-027` arithmetic sub-invariant: bounded `MessageLog` ring-buffer step.
/// Returns `(next_count, next_head, next_cursor, evicted)` proving exact `next_count == min(count + append, capacity)`,
/// exact `evicted == 1` iff `append == 1 && count == capacity`, wrapping ring `head` in `[0, capacity - 1]`,
/// and exact `next_cursor == min(req_cursor, next_count)`.
pub fn messagelog_ring_step(
  count : Int,
  head : Int,
  capacity : Int,
  append : Int,
  req_cursor : Int,
) -> (Int, Int, Int, Int) where {
  proof_require: 1 <= capacity &&
  capacity <= 1024 &&
  0 <= count &&
  count <= capacity &&
  0 <= head &&
  head < capacity &&
  0 <= append &&
  append <= 1 &&
  0 <= req_cursor &&
  req_cursor <= 1024,
  proof_ensure: res => {
    match res {
      (next_count, next_head, next_cursor, evicted) =>
        0 <= next_cursor &&
        next_cursor <= next_count &&
        next_count <= capacity &&
        0 <= next_head &&
        next_head < capacity &&
        0 <= evicted &&
        evicted <= 1 &&
        (if append == 1 && count < capacity {
          next_count == count + 1
        } else {
          next_count == count
        }) &&
        (if append == 1 && count == capacity {
          evicted == 1
        } else {
          evicted == 0
        }) &&
        (if append == 1 && count == capacity {
          if head + 1 == capacity {
            next_head == 0
          } else {
            next_head == head + 1
          }
        } else {
          next_head == head
        }) &&
        (if req_cursor <= next_count {
          next_cursor == req_cursor
        } else {
          next_cursor == next_count
        })
    }
  },
} {
  let evicted = if append == 1 && count == capacity { 1 } else { 0 }
  let next_count = if append == 1 && count < capacity {
    count + 1
  } else {
    count
  }
  let next_head = if evicted == 1 {
    if head + 1 == capacity {
      0
    } else {
      head + 1
    }
  } else {
    head
  }
  let next_cursor = if req_cursor > next_count {
    next_count
  } else {
    req_cursor
  }
  (next_count, next_head, next_cursor, evicted)
}

///|
/// `SWB-018` arithmetic sub-invariant: exact `VirtualList` visible slice bounds with overscan.
/// Domain supports up to `1_000_000_000` items with `visible_cap <= 4096` and `overscan <= 1024`
/// (Int32-safe sum `<= 1_000_005_120`).
/// Proves exact `start_idx == max(0, first_visible - overscan)`, exact
/// `end_idx == min(total, first_visible + visible_cap + overscan)`, and visible-item inclusion
/// `start_idx <= first_visible && first_visible < end_idx` whenever `first_visible < total && visible_cap > 0`.
pub fn virtual_window_bounds(
  first_visible : Int,
  total : Int,
  visible_cap : Int,
  overscan : Int,
) -> (Int, Int) where {
  proof_require: 0 <= total &&
  total <= 1000000000 &&
  0 <= first_visible &&
  first_visible <= total &&
  0 <= visible_cap &&
  visible_cap <= 4096 &&
  0 <= overscan &&
  overscan <= 1024,
  proof_ensure: res => {
    match res {
      (start_idx, end_idx) =>
        0 <= start_idx &&
        start_idx <= end_idx &&
        end_idx <= total &&
        end_idx - start_idx <= visible_cap + overscan + overscan &&
        (if first_visible > overscan {
          start_idx == first_visible - overscan
        } else {
          start_idx == 0
        }) &&
        (if first_visible + visible_cap + overscan > total {
          end_idx == total
        } else {
          end_idx == first_visible + visible_cap + overscan
        }) &&
        (if first_visible < total && visible_cap > 0 {
          start_idx <= first_visible && first_visible < end_idx
        } else {
          true
        })
    }
  },
} {
  let start_idx = if first_visible > overscan {
    first_visible - overscan
  } else {
    0
  }
  let raw_end = first_visible + visible_cap + overscan
  let end_idx = if raw_end > total { total } else { raw_end }
  (start_idx, end_idx)
}
