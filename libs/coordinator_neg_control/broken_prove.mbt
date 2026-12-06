///|
/// Deliberate negative controls (MUST FAIL `moon prove`) proving Z3 actually
/// rejects broken coordinator implementations rather than passing vacuously:
///   1. `broken_backfill_drops_saturation`: parks workers instead of dispatching,
///      violating `next_queue > 0 ==> next_idle <= 2`.
///   2. `broken_ram_budget_overflows_i32`: naive `cells * cap_mb * 4 <= free_ram_mb * 3`
///      violates 32-bit signed overflow safety under `--machine-int`.

///|
pub fn broken_backfill_drops_saturation(
  active_workers : Int32,
  idle_workers : Int32,
  unblocked_queue : Int32,
) -> (Int32, Int32, Int32) where {
  proof_require: 0 <= active_workers &&
  0 <= idle_workers &&
  active_workers <= 2147483647 - idle_workers &&
  0 <= unblocked_queue &&
  unblocked_queue <= 2147483647,
  proof_ensure: res => {
    match res {
      (_, next_idle, next_queue) =>
        if next_queue > 0 {
          next_idle <= 2
        } else {
          true
        }
    }
  },
} {
  // Deliberate bug: dispatches 0 tasks even when idle_workers > 2 and unblocked_queue > 0.
  (active_workers, idle_workers, unblocked_queue)
}

///|
pub fn broken_ram_budget_overflows_i32(
  cells : Int32,
  cap_mb : Int32,
  free_ram_mb : Int32,
) -> Bool where {
  proof_require: 0 <= cells &&
  cells <= 2147483647 &&
  0 <= cap_mb &&
  cap_mb <= 2147483647 &&
  0 <= free_ram_mb &&
  free_ram_mb <= 2147483647,
  proof_ensure: safe => {
    safe ==
    (
      cells == 0 ||
      cap_mb == 0 ||
      cap_mb <= (free_ram_mb / 4 * 3 + free_ram_mb % 4 * 3 / 4) / cells
    )
  },
} {
  // Deliberate 32-bit overflow bug caught under `--machine-int`.
  cells * cap_mb * 4 <= free_ram_mb * 3
}
