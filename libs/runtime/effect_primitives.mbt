///|
/// Effect v4 Layer 1 Pure Synchronous Primitives (zero async, zero E4188, 100% DST-ready):
/// - Wired into platform state/retries:
///   * Optimistic STM (`TxRef[T]`, `TxJournal`, `run_tx`, `run_tx_with_retry`,
///     `run_tx_retry_scheduled`, `TxQueue`, `TxSemaphore`) — wired into `libs/queue`
///     shared lease and head-state transitions.
///   * Composable pure `Schedule` algebra (`recurs`, `spaced`, `exponential`,
///     `jittered`, `union`, `intersect`, `and_then`) — wired into `run_tx_retry_scheduled`.
/// - Standalone runtime library primitives (no non-runtime production caller yet):
///   * `Exit[A, E]` (used internally by `libs/runtime/async_rt::Deferred`)
///   * `FinalizerStrategy` (sequential vs parallel strategy tag)
///   * `TestClock` (deterministic virtual clock for tests/DST)
///   * `Pool[A]` (bounded reusable resource pool; NOT imported by `libs/cells`)

///|
/// Effect v4 `Exit[A, E]` carrying either a value or a lossless flat `Cause[E]`.
#derive(Eq, Debug)
pub(all) enum Exit[A, E] {
  ExitSuccess(A)
  ExitFailure(Cause[E])
}

///|
pub fn[A, E] Exit::from_outcome(out : Outcome[A, E]) -> Exit[A, E] {
  match out {
    Success(a) => ExitSuccess(a)
    _ => ExitFailure(out.to_cause())
  }
}

///|
pub fn[A, E] Exit::to_outcome(self : Exit[A, E]) -> Outcome[A, E] {
  match self {
    ExitSuccess(a) => Success(a)
    ExitFailure(cause) => Outcome::from_cause(cause, location="Exit::to_outcome")
  }
}

///|
pub fn[A, E] Exit::is_success(self : Exit[A, E]) -> Bool {
  self is ExitSuccess(_)
}

///|
/// Finalizer strategy matching Effect v4 `Scope` (`Sequential` LIFO vs `Parallel`).
#derive(Eq, Debug)
pub(all) enum FinalizerStrategy {
  Sequential
  Parallel
}

// ===========================================================================
// Deterministic Virtual TestClock (Priority-Queued Waiters, Zero Syscalls)
// ===========================================================================

///|
pub struct ScheduledWaiter {
  waiter_id : UInt64
  wake_at_ms : Int64
  callback : () -> Unit
}

///|
/// Deterministic `TestClock` with priority-ordered waiters (ordered by `(wake_at_ms, waiter_id)`).
/// Advancing time via `adjust(delta_ms)` or `set_time(t)` fires due waiters in exact deterministic order!
pub struct TestClock {
  mut current_ms : Int64
  mut next_waiter_id : UInt64
  waiters : Array[ScheduledWaiter]
}

///|
pub fn TestClock::new(start_ms? : Int64 = 0L) -> TestClock {
  { current_ms: start_ms, next_waiter_id: 1UL, waiters: [] }
}

///|
pub fn TestClock::now_ms(self : TestClock) -> Int64 {
  self.current_ms
}

///|
/// Schedule a callback to fire when virtual time reaches `current_ms + delay_ms`.
/// Returns the deterministic `waiter_id` (can be cancelled with `cancel_waiter`).
pub fn TestClock::schedule_after(
  self : TestClock,
  delay_ms : Int64,
  callback : () -> Unit,
) -> UInt64 {
  let id = self.next_waiter_id
  self.next_waiter_id = self.next_waiter_id + 1UL
  let effective_delay = if delay_ms < 0L { 0L } else { delay_ms }
  let wake_at = self.current_ms + effective_delay
  self.waiters.push({ waiter_id: id, wake_at_ms: wake_at, callback })
  id
}

///|
pub fn TestClock::cancel_waiter(self : TestClock, waiter_id : UInt64) -> Bool {
  let mut idx = -1
  for i in 0..<self.waiters.length() {
    if self.waiters[i].waiter_id == waiter_id {
      idx = i
      break
    }
  }
  if idx >= 0 {
    ignore(self.waiters.remove(idx))
    true
  } else {
    false
  }
}

///|
/// Advance virtual time by `delta_ms`, firing every due waiter in strict
/// `(wake_at_ms, waiter_id)` ascending order (setting `current_ms = wake_at_ms`
/// as each waiter fires so callbacks scheduled by waiters see exact virtual time!).
pub fn TestClock::adjust(self : TestClock, delta_ms : Int64) -> Int {
  if delta_ms <= 0L {
    return self.drain_due_until(self.current_ms)
  }
  let target = self.current_ms + delta_ms
  let fired = self.drain_due_until(target)
  self.current_ms = target
  fired
}

///|
pub fn TestClock::set_time(self : TestClock, target_ms : Int64) -> Int {
  if target_ms < self.current_ms {
    return 0
  }
  let fired = self.drain_due_until(target_ms)
  self.current_ms = target_ms
  fired
}

///|
fn TestClock::drain_due_until(self : TestClock, target_ms : Int64) -> Int {
  let mut fired = 0
  for ;; {
    // Pick minimum (wake_at_ms, waiter_id) with wake_at_ms <= target_ms
    let mut best_idx = -1
    for i in 0..<self.waiters.length() {
      let w = self.waiters[i]
      if w.wake_at_ms <= target_ms {
        if best_idx < 0 {
          best_idx = i
        } else {
          let best = self.waiters[best_idx]
          if w.wake_at_ms < best.wake_at_ms ||
            (w.wake_at_ms == best.wake_at_ms && w.waiter_id < best.waiter_id) {
            best_idx = i
          }
        }
      }
    }
    if best_idx < 0 {
      break
    }
    let w = self.waiters.remove(best_idx)
    if w.wake_at_ms > self.current_ms {
      self.current_ms = w.wake_at_ms
    }
    (w.callback)()
    fired = fired + 1
  }
  fired
}

///|
pub fn TestClock::pending_count(self : TestClock) -> Int {
  self.waiters.length()
}

///|
pub fn TestClock::as_clock_service(self : TestClock) -> ClockService {
  { now_ms: () => self.now_ms(), advance_ms: delta => ignore(self.adjust(delta)) }
}

// ===========================================================================
// Composable Pure Schedule Algebra (Clock- and Seed-Injected, 100% Deterministic)
// ===========================================================================

///|
/// Pure composable retry/backoff schedule algebra inspired by Effect v4 `Schedule`.
pub(all) enum Schedule {
  Recurs(Int)
  Spaced(Int64)
  Exponential(Int64, Double, Int64) // base_ms, factor, max_ms
  Jittered(Schedule, Double) // inner schedule + jitter ratio in [0.0, 1.0]
  Union(Schedule, Schedule) // continue while either continues; shortest delay
  Intersect(Schedule, Schedule) // continue while both continue; longest delay
  AndThen(Schedule, Schedule) // run first until exhausted, then second
}

///|
pub fn Schedule::recurs(max_attempts : Int) -> Schedule {
  Recurs(max_attempts)
}

///|
pub fn Schedule::spaced(interval_ms : Int64) -> Schedule {
  Spaced(interval_ms)
}

///|
pub fn Schedule::exponential(
  base_ms : Int64,
  factor : Double,
  max_ms : Int64,
) -> Schedule {
  Exponential(base_ms, factor, max_ms)
}

///|
pub fn Schedule::jittered(self : Schedule, ratio : Double) -> Schedule {
  Jittered(self, ratio)
}

///|
pub fn Schedule::union(self : Schedule, other : Schedule) -> Schedule {
  Union(self, other)
}

///|
pub fn Schedule::intersect(self : Schedule, other : Schedule) -> Schedule {
  Intersect(self, other)
}

///|
pub fn Schedule::and_then(self : Schedule, next : Schedule) -> Schedule {
  AndThen(self, next)
}

///|
/// Pure deterministic evaluation of delay (in ms) for 0-based retry `attempt`.
/// Returns `None` when the schedule is exhausted. `rng_unit` is a deterministic
/// pseudo-random fraction in `[0.0, 1.0]` supplied by caller / DST PRNG.
pub fn Schedule::delay_for(
  self : Schedule,
  attempt : Int,
  rng_unit? : Double = 0.5,
) -> Int64? {
  if attempt < 0 {
    return None
  }
  match self {
    Recurs(n) => if attempt < n { Some(0L) } else { None }
    Spaced(ms) => Some(if ms < 0L { 0L } else { ms })
    Exponential(base_ms, factor, max_ms) => {
      let mut d = base_ms.to_double()
      for _ in 0..<attempt {
        d = d * factor
        if max_ms > 0L && d >= max_ms.to_double() {
          d = max_ms.to_double()
          break
        }
      }
      let out = d.to_int64()
      if max_ms > 0L && out > max_ms {
        Some(max_ms)
      } else if out < 0L {
        Some(0L)
      } else {
        Some(out)
      }
    }
    Jittered(inner, ratio) =>
      match inner.delay_for(attempt, rng_unit~) {
        None => None
        Some(base) => {
          let clamped_ratio = if ratio < 0.0 {
            0.0
          } else if ratio > 1.0 {
            1.0
          } else {
            ratio
          }
          let clamped_rng = if rng_unit < 0.0 {
            0.0
          } else if rng_unit > 1.0 {
            1.0
          } else {
            rng_unit
          }
          let low = 1.0 - clamped_ratio
          let mult = low + clamped_rng * clamped_ratio
          let jittered = (base.to_double() * mult).to_int64()
          Some(if jittered < 0L { 0L } else { jittered })
        }
      }
    Union(a, b) =>
      match (a.delay_for(attempt, rng_unit~), b.delay_for(attempt, rng_unit~)) {
        (Some(da), Some(db)) => Some(if da < db { da } else { db })
        (Some(da), None) => Some(da)
        (None, Some(db)) => Some(db)
        (None, None) => None
      }
    Intersect(a, b) =>
      match (a.delay_for(attempt, rng_unit~), b.delay_for(attempt, rng_unit~)) {
        (Some(da), Some(db)) => Some(if da > db { da } else { db })
        _ => None
      }
    AndThen(first, second) => {
      let first_len = schedule_finite_len(first)
      match first_len {
        Some(n) =>
          if attempt < n {
            first.delay_for(attempt, rng_unit~)
          } else {
            second.delay_for(attempt - n, rng_unit~)
          }
        None => first.delay_for(attempt, rng_unit~)
      }
    }
  }
}

///|
fn schedule_finite_len(s : Schedule) -> Int? {
  match s {
    Recurs(n) => Some(if n < 0 { 0 } else { n })
    Spaced(_) | Exponential(_, _, _) => None
    Jittered(inner, _) => schedule_finite_len(inner)
    Intersect(a, b) =>
      match (schedule_finite_len(a), schedule_finite_len(b)) {
        (Some(na), Some(nb)) => Some(if na < nb { na } else { nb })
        (Some(na), None) => Some(na)
        (None, Some(nb)) => Some(nb)
        (None, None) => None
      }
    Union(a, b) =>
      match (schedule_finite_len(a), schedule_finite_len(b)) {
        (Some(na), Some(nb)) => Some(if na > nb { na } else { nb })
        _ => None
      }
    AndThen(a, b) =>
      match (schedule_finite_len(a), schedule_finite_len(b)) {
        (Some(na), Some(nb)) => Some(na + nb)
        _ => None
      }
  }
}

// ===========================================================================
// Optimistic STM (`TxRef[T]`, `TxJournal`, `tx_commit`) — Zero-Lock Composable
// ===========================================================================

///|
/// Optimistic transactional reference carrying a monotonic version counter
/// and a per-transaction typed staging map so reads inside a transaction ALWAYS
/// observe that transaction's own staged writes (fixing P1-05 / C12).
pub struct TxRef[T] {
  id : UInt64
  mut value : T
  mut version : UInt64
  priv staged : Map[UInt64, T]
}

///|
let next_tx_ref_id : Ref[UInt64] = { val: 1UL }

///|
let next_tx_journal_id : Ref[UInt64] = { val: 1UL }

///|
pub fn[T] TxRef::new(initial : T) -> TxRef[T] {
  let id = next_tx_ref_id.val
  next_tx_ref_id.val = id + 1UL
  { id, value: initial, version: 0UL, staged: Map([]) }
}

///|
pub fn[T] TxRef::unsafe_get(self : TxRef[T]) -> T {
  self.value
}

///|
pub fn[T] TxRef::version(self : TxRef[T]) -> UInt64 {
  self.version
}

///|
priv struct TxReadCheck {
  ref_id : UInt64
  validate : () -> Bool
}

///|
priv struct TxWriteOp {
  apply : () -> Unit
  merge_into : (TxJournal) -> Unit
}

///|
priv struct TxCleanupOp {
  cleanup : () -> Unit
}

///|
/// Active ambient STM journal stack so nested `run_tx` calls compose cleanly as
/// savepoints inside their enclosing transaction instead of conflicting the outer tx.
let active_tx_stack : Array[TxJournal] = []

///|
/// Optimistic STM transaction journal validating read versions, returning staged
/// writes on subsequent reads within the same transaction (and across nested
/// savepoints), and committing all staged writes atomically (or rolling back &
/// cleaning staging completely on abort, retry, or conflict).
pub struct TxJournal {
  tx_id : UInt64
  priv parent : TxJournal?
  priv reads : Array[TxReadCheck]
  priv writes : Array[TxWriteOp]
  priv cleanups : Array[TxCleanupOp]
  priv read_seen : Map[UInt64, Bool]
  priv written_seen : Map[UInt64, Bool]
  staged_ids : Array[UInt64]
  mut aborted : Bool
  mut retry_requested : Bool
}

///|
pub fn TxJournal::new() -> TxJournal {
  TxJournal::new_with_parent(None)
}

///|
fn TxJournal::new_with_parent(parent : TxJournal?) -> TxJournal {
  let tid = next_tx_journal_id.val
  next_tx_journal_id.val = tid + 1UL
  {
    tx_id: tid,
    parent,
    reads: [],
    writes: [],
    cleanups: [],
    read_seen: Map([]),
    written_seen: Map([]),
    staged_ids: [],
    aborted: false,
    retry_requested: false,
  }
}

///|
fn[T] TxJournal::lookup_staged(self : TxJournal, tref : TxRef[T]) -> T? {
  match tref.staged.get(self.tx_id) {
    Some(v) => Some(v)
    None =>
      match self.parent {
        Some(p) => p.lookup_staged(tref)
        None => None
      }
  }
}

///|
/// Read a `TxRef[T]` within the transaction: returns the transaction's (or enclosing
/// parent transaction's) latest staged value if previously written, otherwise reads
/// the backing value and records its observed version for optimistic validation.
pub fn[T] TxJournal::get(self : TxJournal, tref : TxRef[T]) -> T {
  match self.lookup_staged(tref) {
    Some(staged_val) => staged_val
    None => {
      if self.read_seen.get(tref.id) is None {
        let snap_ver = tref.version
        self.read_seen[tref.id] = true
        self.reads.push({
          ref_id: tref.id,
          validate: () => tref.version == snap_ver,
        })
      }
      tref.value
    }
  }
}

///|
/// Stage a write to `TxRef[T]` (immediately visible to subsequent `get(tref)` calls
/// in this transaction and nested child transactions, and applied to `tref.value`
/// ONLY if the outermost transaction commits!).
pub fn[T] TxJournal::set(
  self : TxJournal,
  tref : TxRef[T],
  new_value : T,
) -> Unit {
  let my_tx_id = self.tx_id
  if self.read_seen.get(tref.id) is None {
    let snap_ver = tref.version
    self.read_seen[tref.id] = true
    self.reads.push({
      ref_id: tref.id,
      validate: () => tref.version == snap_ver,
    })
  }
  tref.staged[my_tx_id] = new_value
  if self.written_seen.get(tref.id) is None {
    self.written_seen[tref.id] = true
    self.staged_ids.push(tref.id)
    self.writes.push({
      apply: () =>
        match tref.staged.get(my_tx_id) {
          Some(final_val) => {
            tref.value = final_val
            tref.version = tref.version + 1UL
          }
          None => ()
        },
      merge_into: parent_tx =>
        match tref.staged.get(my_tx_id) {
          Some(final_val) => parent_tx.set(tref, final_val)
          None => ()
        },
    })
    self.cleanups.push({
      cleanup: () => ignore(tref.staged.remove(my_tx_id)),
    })
  }
}

///|
/// Read-modify-write helper inside an STM transaction.
pub fn[T] TxJournal::update(
  self : TxJournal,
  tref : TxRef[T],
  f : (T) -> T,
) -> T {
  let next = f(self.get(tref))
  self.set(tref, next)
  next
}

///|
/// Request rollback of the transaction (zero staged writes are applied;
/// `run_tx_with_retry` does NOT retry an explicit abort).
pub fn TxJournal::abort_tx(self : TxJournal) -> Unit {
  self.aborted = true
}

///|
/// Request STM retry (`tx_retry`): rolls back all staged writes cleanly and
/// signals `TxRetry` so `run_tx_with_retry` / `run_tx_retry_scheduled` can
/// re-execute once preconditions change.
pub fn TxJournal::retry_tx(self : TxJournal) -> Unit {
  self.retry_requested = true
}

///|
#derive(Eq, Debug)
pub(all) enum TxStatus[A] {
  TxCommitted(A)
  TxConflict
  TxAborted
  TxRetry
}

///|
fn[A] exec_tx_journal(
  journal : TxJournal,
  body : (TxJournal) -> A,
) -> TxStatus[A] {
  active_tx_stack.push(journal)
  let result = body(journal)
  ignore(active_tx_stack.pop())
  let status : TxStatus[A] = if journal.aborted {
    TxAborted
  } else if journal.retry_requested {
    TxRetry
  } else {
    let mut conflict = false
    for r in journal.reads {
      if !(r.validate)() {
        conflict = true
        break
      }
    }
    if conflict {
      TxConflict
    } else {
      match journal.parent {
        Some(parent_tx) => {
          // Nested savepoint commit: merge read checks and staged writes into
          // parent without bumping `TxRef.version` until outermost commit!
          for r in journal.reads {
            if parent_tx.read_seen.get(r.ref_id) is None {
              parent_tx.read_seen[r.ref_id] = true
              parent_tx.reads.push(r)
            }
          }
          for w in journal.writes {
            (w.merge_into)(parent_tx)
          }
          TxCommitted(result)
        }
        None => {
          for w in journal.writes {
            (w.apply)()
          }
          TxCommitted(result)
        }
      }
    }
  }
  for c in journal.cleanups {
    (c.cleanup)()
  }
  status
}

///|
/// Execute an optimistic STM transaction atomically with composable nesting:
/// - If called inside an active outer `run_tx`, executes as a nested savepoint:
///   reads observe the outer tx's staged writes, inner abort/retry rolls back ONLY
///   inner writes, and inner commit merges into the outer journal without conflicting it.
/// - If `body` calls `abort_tx()`, returns `TxAborted` with zero mutations.
/// - If `body` calls `retry_tx()`, returns `TxRetry` with zero mutations.
/// - If any read/written `TxRef` changed version before commit, returns `TxConflict`
///   with zero mutations.
/// - Otherwise applies ALL staged writes atomically and increments each written ref's
///   version once.
pub fn[A] run_tx(body : (TxJournal) -> A) -> TxStatus[A] {
  let parent : TxJournal? = if active_tx_stack.is_empty() {
    None
  } else {
    Some(active_tx_stack[active_tx_stack.length() - 1])
  }
  let journal = TxJournal::new_with_parent(parent)
  exec_tx_journal(journal, body)
}

///|
/// Execute an independent top-level STM transaction outside any active ambient
/// transaction (representing a concurrent actor/writer for optimistic conflict
/// handling and deterministic conflict testing).
pub fn[A] run_tx_isolated(body : (TxJournal) -> A) -> TxStatus[A] {
  let journal = TxJournal::new_with_parent(None)
  exec_tx_journal(journal, body)
}

///|
/// Execute an STM transaction with bounded automatic retries on `TxConflict` or
/// `TxRetry`. Explicit `TxAborted` stops immediately without retrying.
pub fn[A] run_tx_with_retry(
  max_attempts : Int,
  body : (TxJournal) -> A,
  on_retry? : (Int) -> Unit = _ => (),
) -> TxStatus[A] {
  let attempts = if max_attempts <= 0 { 1 } else { max_attempts }
  let mut last_status : TxStatus[A] = TxConflict
  for attempt in 0..<attempts {
    match run_tx(body) {
      TxCommitted(v) => return TxCommitted(v)
      TxAborted => return TxAborted
      TxConflict => {
        last_status = TxConflict
        if attempt + 1 < attempts {
          on_retry(attempt)
        }
      }
      TxRetry => {
        last_status = TxRetry
        if attempt + 1 < attempts {
          on_retry(attempt)
        }
      }
    }
  }
  last_status
}

///|
/// Execute an STM transaction retrying according to a deterministic `Schedule`
/// and injected `ClockService` (advancing virtual/injected clock by each retry
/// delay between `TxConflict` / `TxRetry` attempts).
pub fn[A] run_tx_retry_scheduled(
  schedule : Schedule,
  clock : ClockService,
  body : (TxJournal) -> A,
  on_retry? : (Int, Int64) -> Unit = (_attempt, _delay) => (),
  rng_unit? : Double = 0.5,
) -> TxStatus[A] {
  let mut attempt = 0
  for ;; {
    match run_tx(body) {
      TxCommitted(v) => return TxCommitted(v)
      TxAborted => return TxAborted
      status =>
        match schedule.delay_for(attempt, rng_unit~) {
          None => return status
          Some(delay_ms) => {
            if delay_ms > 0L {
              (clock.advance_ms)(delay_ms)
            }
            on_retry(attempt, delay_ms)
            attempt = attempt + 1
          }
        }
    }
  }
}

///|
/// Bounded transactional FIFO queue backed by `TxRef[Array[A]]` (synchronous STM).
/// Calling `take` on an empty queue or `offer` on a full queue triggers `tx.retry_tx()`.
pub struct TxQueue[A] {
  capacity : Int
  items : TxRef[Array[A]]
}

///|
pub fn[A] TxQueue::new(capacity : Int) -> TxQueue[A] {
  let cap = if capacity <= 0 { 1 } else { capacity }
  { capacity: cap, items: TxRef::new([]) }
}

///|
pub fn[A] TxQueue::len(self : TxQueue[A], tx : TxJournal) -> Int {
  tx.get(self.items).length()
}

///|
pub fn[A] TxQueue::offer(
  self : TxQueue[A],
  tx : TxJournal,
  item : A,
) -> Bool {
  let cur = tx.get(self.items)
  if cur.length() >= self.capacity {
    tx.retry_tx()
    return false
  }
  let next = cur.copy()
  next.push(item)
  tx.set(self.items, next)
  true
}

///|
pub fn[A] TxQueue::take(self : TxQueue[A], tx : TxJournal) -> A? {
  let cur = tx.get(self.items)
  if cur.is_empty() {
    tx.retry_tx()
    return None
  }
  let next = cur.copy()
  let first = next.remove(0)
  tx.set(self.items, next)
  Some(first)
}

///|
/// Transactional multi-permit semaphore backed by `TxRef[Int]` (synchronous STM).
/// Calling `acquire(tx, n)` when fewer than `n` permits are available triggers `tx.retry_tx()`.
pub struct TxSemaphore {
  max_permits : Int
  available_ref : TxRef[Int]
}

///|
pub fn TxSemaphore::new(permits : Int) -> TxSemaphore {
  let p = if permits < 0 { 0 } else { permits }
  { max_permits: p, available_ref: TxRef::new(p) }
}

///|
pub fn TxSemaphore::available(self : TxSemaphore, tx : TxJournal) -> Int {
  tx.get(self.available_ref)
}

///|
pub fn TxSemaphore::acquire(
  self : TxSemaphore,
  tx : TxJournal,
  n : Int,
) -> Bool {
  if n <= 0 {
    return true
  }
  let cur = tx.get(self.available_ref)
  if cur < n {
    tx.retry_tx()
    return false
  }
  tx.set(self.available_ref, cur - n)
  true
}

///|
pub fn TxSemaphore::release(
  self : TxSemaphore,
  tx : TxJournal,
  n : Int,
) -> Unit {
  if n <= 0 {
    return
  }
  let cur = tx.get(self.available_ref)
  let next = cur + n
  let clamped = if next > self.max_permits { self.max_permits } else { next }
  tx.set(self.available_ref, clamped)
}

// ===========================================================================
// Bounded Reusable Resource Pool (Standalone Runtime Library Primitive)
// ===========================================================================

///|
/// Bounded reusable pool of resources with reuse, unhealthy invalidation, and
/// capacity enforcement.
/// Note: Standalone runtime library primitive — `libs/cells` does NOT import
/// `hoskinson/agentic_runtime` and does not currently use `Pool`.
pub struct Pool[A] {
  capacity : Int
  idle : Array[A]
  mut total_created : Int
  mut in_use : Int
  create : () -> Result[A, String]
  destroy : (A) -> Unit
}

///|
pub fn[A] Pool::new(
  capacity : Int,
  create : () -> Result[A, String],
  destroy : (A) -> Unit,
) -> Pool[A] {
  let cap = if capacity <= 0 { 1 } else { capacity }
  { capacity: cap, idle: [], total_created: 0, in_use: 0, create, destroy }
}

///|
pub fn[A] Pool::acquire(self : Pool[A]) -> Result[A, String] {
  if !self.idle.is_empty() {
    match self.idle.pop() {
      Some(item) => {
        self.in_use = self.in_use + 1
        return Ok(item)
      }
      None => ()
    }
  }
  if self.total_created >= self.capacity {
    return Err("pool exhausted (capacity=\{self.capacity})")
  }
  match (self.create)() {
    Ok(item) => {
      self.total_created = self.total_created + 1
      self.in_use = self.in_use + 1
      Ok(item)
    }
    Err(e) => Err(e)
  }
}

///|
/// Return a healthy resource to the pool for reuse (or destroy if `healthy == false`).
pub fn[A] Pool::release(
  self : Pool[A],
  item : A,
  healthy? : Bool = true,
) -> Unit {
  if self.in_use > 0 {
    self.in_use = self.in_use - 1
  }
  if healthy && self.idle.length() < self.capacity {
    self.idle.push(item)
  } else {
    (self.destroy)(item)
    if self.total_created > 0 {
      self.total_created = self.total_created - 1
    }
  }
}

///|
/// Drain and destroy all idle pooled resources.
pub fn[A] Pool::drain_idle(self : Pool[A]) -> Int {
  let mut count = 0
  for ;; {
    match self.idle.pop() {
      Some(item) => {
        (self.destroy)(item)
        if self.total_created > 0 {
          self.total_created = self.total_created - 1
        }
        count = count + 1
      }
      None => break
    }
  }
  count
}

///|
pub fn[A] Pool::stats(self : Pool[A]) -> (Int, Int, Int) {
  (self.total_created, self.in_use, self.idle.length())
}
