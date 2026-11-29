///|
/// Effect v4 Layer 2 Async Concurrency Primitives (isolated in `libs/runtime/async_rt`):
/// Standalone runtime library primitives (tested in `async_runtime_test.mbt`;
/// no non-runtime production caller yet):
/// - `Deferred[A, E]`: one-shot async promise built on `@async.Cond` + `@rt.Exit[A, E]`
/// - `Latch`: reusable async gate (`open`, `close`, `release`, `when_open`, `is_open`)
/// - `MultiSemaphore`: multi-permit semaphore with dynamic `resize`, non-reserving
///   waiter queue (cancelled waiters never leak permits!), and `with_permits`
/// - `FiberHandle[A, E]` & `FiberMap[A, E]`: structured dynamic task supervision

// ===========================================================================
// Deferred[A, E] — One-Shot Async Promise
// ===========================================================================

///|
pub struct Deferred[A, E] {
  mut state : @rt.Exit[A, E]?
  cond : @async.Cond
}

///|
pub fn[A, E] Deferred::new() -> Deferred[A, E] {
  { state: None, cond: @async.Cond() }
}

///|
pub fn[A, E] Deferred::complete(
  self : Deferred[A, E],
  exit : @rt.Exit[A, E],
) -> Bool {
  if self.state is Some(_) {
    return false
  }
  self.state = Some(exit)
  self.cond.broadcast()
  true
}

///|
pub fn[A, E] Deferred::succeed(self : Deferred[A, E], value : A) -> Bool {
  self.complete(ExitSuccess(value))
}

///|
pub fn[A, E] Deferred::fail(self : Deferred[A, E], err : E) -> Bool {
  self.complete(ExitFailure(@rt.Cause::fail(err)))
}

///|
pub fn[A, E] Deferred::fail_cause(
  self : Deferred[A, E],
  cause : @rt.Cause[E],
) -> Bool {
  self.complete(ExitFailure(cause))
}

///|
pub fn[A, E] Deferred::interrupt(
  self : Deferred[A, E],
  reason : @rt.CancelReason,
) -> Bool {
  self.complete(ExitFailure(@rt.Cause::interrupt(reason)))
}

///|
pub fn[A, E] Deferred::poll(self : Deferred[A, E]) -> @rt.Exit[A, E]? {
  self.state
}

///|
pub fn[A, E] Deferred::is_done(self : Deferred[A, E]) -> Bool {
  self.state is Some(_)
}

///|
/// Wait (cancellably!) until this `Deferred` completes, returning its `Exit[A, E]`.
pub async fn[A, E] Deferred::wait(
  self : Deferred[A, E],
) -> @rt.Exit[A, E] noraise {
  for ;; {
    match self.state {
      Some(exit) => return exit
      None => {
        let w = @async.handle_cancellation(() => self.cond.wait()) catch {
          _ => None
        }
        if w is None {
          return ExitFailure(
            @rt.Cause::interrupt(UserRequested("deferred wait cancelled")),
          )
        }
      }
    }
  }
}

// ===========================================================================
// Latch — Reusable Async Gate
// ===========================================================================

///|
pub struct Latch {
  mut opened : Bool
  cond : @async.Cond
}

///|
pub fn Latch::new(initial_open? : Bool = false) -> Latch {
  { opened: initial_open, cond: @async.Cond() }
}

///|
pub fn Latch::is_open(self : Latch) -> Bool {
  self.opened
}

///|
/// Permanently open the latch and wake all waiting tasks.
pub fn Latch::open(self : Latch) -> Bool {
  let prev = self.opened
  self.opened = true
  self.cond.broadcast()
  !prev
}

///|
/// Close the latch so future callers of `when_open` suspend until opened/released.
pub fn Latch::close(self : Latch) -> Bool {
  let prev = self.opened
  self.opened = false
  prev
}

///|
/// One-shot release: wakes currently waiting tasks without leaving the latch open.
pub fn Latch::release(self : Latch) -> Unit {
  self.cond.broadcast()
}

///|
/// Suspend (cancellably!) until the latch is open or released.
pub async fn Latch::when_open(self : Latch) -> Bool noraise {
  if self.opened {
    return true
  }
  let w = @async.handle_cancellation(() => self.cond.wait()) catch {
    _ => None
  }
  w is Some(_)
}

// ===========================================================================
// Multi-Permit Semaphore (Non-Reserving Waiters, Cancelled Waiters Never Leak!)
// ===========================================================================

///|
pub struct MultiSemaphore {
  mut max_permits : Int
  mut available : Int
  cond : @async.Cond
}

///|
pub fn MultiSemaphore::new(permits : Int) -> MultiSemaphore {
  let p = if permits < 0 { 0 } else { permits }
  { max_permits: p, available: p, cond: @async.Cond() }
}

///|
pub fn MultiSemaphore::available_permits(self : MultiSemaphore) -> Int {
  self.available
}

///|
/// Dynamically resize capacity (Effect v4 `Semaphore::resize`).
pub fn MultiSemaphore::resize(self : MultiSemaphore, new_max : Int) -> Unit {
  let clamped = if new_max < 0 { 0 } else { new_max }
  let delta = clamped - self.max_permits
  self.max_permits = clamped
  self.available = self.available + delta
  if self.available > self.max_permits {
    self.available = self.max_permits
  }
  if self.available > 0 {
    self.cond.broadcast()
  }
}

///|
/// Try acquiring `n` permits immediately without suspending.
pub fn MultiSemaphore::try_acquire(self : MultiSemaphore, n : Int) -> Bool {
  if n <= 0 {
    return true
  }
  if self.available >= n {
    self.available = self.available - n
    true
  } else {
    false
  }
}

///|
/// Release `n` permits and broadcast to waiters (non-reserving: cancelled waiters
/// never hold or leak permits!).
pub fn MultiSemaphore::release(self : MultiSemaphore, n : Int) -> Unit {
  if n <= 0 {
    return
  }
  self.available = self.available + n
  if self.available > self.max_permits {
    self.available = self.max_permits
  }
  self.cond.broadcast()
}

///|
/// Acquire `n` permits (cancellably while waiting; non-reserving so cancellation
/// while waiting leaks 0 permits!).
pub async fn MultiSemaphore::acquire(
  self : MultiSemaphore,
  n : Int,
) -> Bool noraise {
  if n <= 0 {
    return true
  }
  for ;; {
    if self.available >= n {
      self.available = self.available - n
      return true
    }
    let w = @async.handle_cancellation(() => self.cond.wait()) catch {
      _ => None
    }
    if w is None {
      return false
    }
  }
}

///|
/// Execute `body` while holding `n` permits; guarantees release under
/// `@async.protect_from_cancel` even on failure or cancellation!
pub async fn[A, E] MultiSemaphore::with_permits(
  self : MultiSemaphore,
  n : Int,
  body : async () -> @rt.Outcome[A, E],
) -> @rt.Outcome[A, E] noraise {
  let got = self.acquire(n)
  if !got {
    return @rt.Outcome::Interrupted(
      UserRequested("semaphore acquire cancelled"),
    )
  }
  let out : @rt.Outcome[A, E] = match (
    @async.handle_cancellation(() => body()) catch {
      err =>
        Some(
          @rt.Outcome::Defect({
            message: "semaphore body raised: \{@debug.to_string(err)}",
            location: "MultiSemaphore::with_permits",
          }),
        )
    }
  ) {
    Some(o) => o
    None => @rt.Outcome::Interrupted(UserRequested("semaphore body cancelled"))
  }
  self.release(n)
  out
}

// ===========================================================================
// Structured Dynamic Supervision: FiberHandle & FiberMap
// ===========================================================================

///|
/// Holds at most ONE active supervised task; replacing cancels the previous task
/// and prevents leaked overlapping fibers (matches Effect v4 `FiberHandle`).
pub struct FiberHandle[A, E] {
  mut current_task : @async.Task[@rt.Outcome[A, E]]?
  mut generation : UInt64
}

///|
pub fn[A, E] FiberHandle::new() -> FiberHandle[A, E] {
  { current_task: None, generation: 0UL }
}

///|
/// Spawn a new task inside `group`, cancelling any previous active task first.
pub fn[A, E] FiberHandle::run(
  self : FiberHandle[A, E],
  group : @async.TaskGroup,
  body : async () -> @rt.Outcome[A, E],
) -> @async.Task[@rt.Outcome[A, E]] {
  match self.current_task {
    Some(prev) => prev.cancel()
    None => ()
  }
  self.generation = self.generation + 1UL
  let my_gen = self.generation
  let task = group.spawn(allow_failure=true, () => {
    let res = body()
    if self.generation == my_gen {
      self.current_task = None
    }
    res
  })
  self.current_task = Some(task)
  task
}

///|
pub fn[A, E] FiberHandle::cancel(self : FiberHandle[A, E]) -> Bool {
  match self.current_task {
    Some(t) => {
      t.cancel()
      self.current_task = None
      true
    }
    None => false
  }
}

///|
pub fn[A, E] FiberHandle::is_active(self : FiberHandle[A, E]) -> Bool {
  self.current_task is Some(_)
}

///|
/// Keyed dynamic supervision map (Effect v4 `FiberMap`).
/// Standalone async runtime primitive (not currently imported by `libs/cells`).
pub struct FiberMap[A, E] {
  tasks : Map[String, (@async.Task[@rt.Outcome[A, E]], UInt64)]
  mut next_gen : UInt64
  empty_cond : @async.Cond
}

///|
pub fn[A, E] FiberMap::new() -> FiberMap[A, E] {
  { tasks: Map([]), next_gen: 1UL, empty_cond: @async.Cond() }
}

///|
pub fn[A, E] FiberMap::size(self : FiberMap[A, E]) -> Int {
  self.tasks.length()
}

///|
pub fn[A, E] FiberMap::contains(self : FiberMap[A, E], key : String) -> Bool {
  self.tasks.get(key) is Some(_)
}

///|
/// Start a supervised task under `key`; if `key` already has an active task, cancels
/// the previous task cleanly before installing the replacement.
pub fn[A, E] FiberMap::run(
  self : FiberMap[A, E],
  group : @async.TaskGroup,
  key : String,
  body : async () -> @rt.Outcome[A, E],
) -> @async.Task[@rt.Outcome[A, E]] {
  match self.tasks.get(key) {
    Some((prev, _)) => prev.cancel()
    None => ()
  }
  let my_gen = self.next_gen
  self.next_gen = self.next_gen + 1UL
  let task = group.spawn(allow_failure=true, () => {
    let res = body()
    match self.tasks.get(key) {
      Some((_, cur_gen)) =>
        if cur_gen == my_gen {
          ignore(self.tasks.remove(key))
          if self.tasks.is_empty() {
            self.empty_cond.broadcast()
          }
        }
      None => ()
    }
    res
  })
  self.tasks[key] = (task, my_gen)
  task
}

///|
/// Cancel and remove the supervised task under `key`.
pub fn[A, E] FiberMap::remove(self : FiberMap[A, E], key : String) -> Bool {
  match self.tasks.get(key) {
    Some((t, _)) => {
      t.cancel()
      ignore(self.tasks.remove(key))
      if self.tasks.is_empty() {
        self.empty_cond.broadcast()
      }
      true
    }
    None => false
  }
}

///|
/// Cancel every supervised task in the map.
pub fn[A, E] FiberMap::clear(self : FiberMap[A, E]) -> Int {
  let keys : Array[String] = []
  self.tasks.each((k, entry) => {
    entry.0.cancel()
    keys.push(k)
  })
  for k in keys {
    ignore(self.tasks.remove(k))
  }
  self.empty_cond.broadcast()
  keys.length()
}

///|
/// Wait until all supervised tasks in the map have completed and evicted.
pub async fn[A, E] FiberMap::await_empty(self : FiberMap[A, E]) -> Bool noraise {
  for ;; {
    if self.tasks.is_empty() {
      return true
    }
    let w = @async.handle_cancellation(() => self.empty_cond.wait()) catch {
      _ => None
    }
    if w is None {
      return false
    }
  }
}
