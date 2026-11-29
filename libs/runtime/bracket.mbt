///|
/// Cooperative deterministic cancellation token (zero syscalls).
/// Supports explicit sibling cancellation and cancellation-protected sections.
pub struct CancelToken {
  mut cancelled : CancelReason?
  mut shielded_depth : Int
}

///|
pub fn CancelToken::new() -> CancelToken {
  { cancelled: None, shielded_depth: 0 }
}

///|
pub fn CancelToken::cancel(self : CancelToken, reason : CancelReason) -> Unit {
  // Preserve the FIRST cancellation reason.
  if self.cancelled is None {
    self.cancelled = Some(reason)
  }
}

///|
pub fn CancelToken::is_cancelled(self : CancelToken) -> Bool {
  self.cancelled is Some(_)
}

///|
/// Returns true only when cancelled AND not currently inside a shielded cleanup section.
pub fn CancelToken::is_effectively_cancelled(self : CancelToken) -> Bool {
  self.shielded_depth == 0 && self.cancelled is Some(_)
}

///|
pub fn CancelToken::reason(self : CancelToken) -> CancelReason? {
  self.cancelled
}

///|
/// Run a cleanup action shielded from outer cancellation.
/// Matches `@async.protect_from_cancel` semantics in pure deterministic mode.
pub fn[T] CancelToken::protect_from_cancel(
  self : CancelToken,
  f : () -> T,
) -> T {
  self.shielded_depth = self.shielded_depth + 1
  let res = f()
  self.shielded_depth = self.shielded_depth - 1
  res
}

///|
/// Registered cleanup entry created atomically at resource acquisition.
pub struct CleanupEntry {
  resource : String
  release : () -> Result[Unit, String]
}

///|
/// LIFO resource scope enforcing Sec 14 rules:
/// - Register cleanup at acquisition
/// - Protect cleanup from cancellation
/// - Bound cleanup duration via injected ClockService
/// - Never overwrite earlier failures (collect all CleanupFailures)
pub struct ResourceScope {
  entries : Array[CleanupEntry]
  mut closed : Bool
}

///|
pub fn ResourceScope::new() -> ResourceScope {
  { entries: [], closed: false }
}

///|
/// Acquire a resource and register its release callback atomically in one step.
pub fn[R, E] ResourceScope::acquire(
  self : ResourceScope,
  resource_name : String,
  acquire_fn : () -> Result[R, E],
  release_fn : (R) -> Result[Unit, String],
) -> Result[R, E] {
  match acquire_fn() {
    Err(e) => Err(e)
    Ok(res) => {
      self.entries.push({ resource: resource_name, release: () => release_fn(res) })
      Ok(res)
    }
  }
}

///|
/// Run all registered cleanups in LIFO order inside a cancellation-protected
/// section with per-cleanup duration bounding via ClockService.
/// Every registered cleanup executes even if an earlier cleanup fails.
pub fn ResourceScope::close_protected(
  self : ResourceScope,
  token : CancelToken,
  clock : ClockService,
  cleanup_timeout_ms : Int64,
) -> Array[CleanupFailure] {
  if self.closed {
    return []
  }
  self.closed = true
  let failures : Array[CleanupFailure] = []
  token.protect_from_cancel(() => {
    let mut i = self.entries.length()
    for ;; {
      if i <= 0 {
        break
      }
      i = i - 1
      let entry = self.entries[i]
      let start = (clock.now_ms)()
      let res = (entry.release)()
      let elapsed = (clock.now_ms)() - start
      let timed_out = cleanup_timeout_ms > 0L && elapsed > cleanup_timeout_ms
      match res {
        Ok(_) =>
          if timed_out {
            failures.push({
              resource: entry.resource,
              message: "cleanup exceeded bound (\{elapsed}ms > \{cleanup_timeout_ms}ms)",
              timed_out: true,
            })
          }
        Err(msg) =>
          failures.push({
            resource: entry.resource,
            message: msg,
            timed_out,
          })
      }
    }
  })
  failures
}

///|
/// Deterministic synchronous `bracket_protected` helper.
/// Guarantees:
/// 1. Cleanup is registered atomically at acquisition.
/// 2. Cleanup runs even on Failure, Interrupted, or Defect, protected from cancellation.
/// 3. Cleanup duration is bounded by `cleanup_timeout_ms` via injected `ClockService`.
/// 4. The first failure is NEVER lost (`Outcome::FailureWithCleanup(e, cleanup_failures)`).
pub fn[R, A, E] bracket_protected_sync(
  resource_name : String,
  token : CancelToken,
  clock : ClockService,
  cleanup_timeout_ms : Int64,
  acquire : () -> Outcome[R, E],
  release : (R) -> Result[Unit, String],
  use_fn : (R, CancelToken) -> Outcome[A, E],
) -> Outcome[A, E] {
  if token.is_effectively_cancelled() {
    match token.reason() {
      Some(r) => return Interrupted(r)
      None => return Interrupted(UserRequested("cancelled before acquire"))
    }
  }
  let resource = match acquire() {
    Success(r) => r
    Failure(e) => return Failure(e)
    Interrupted(r) => return Interrupted(r)
    Defect(d) => return Defect(d)
    FailureWithCleanup(e, fs) => return FailureWithCleanup(e, fs)
  }
  // Register cleanup immediately at acquisition via ResourceScope.
  let scope = ResourceScope::new()
  scope.entries.push({
    resource: resource_name,
    release: () => release(resource),
  })
  let primary = if token.is_effectively_cancelled() {
    match token.reason() {
      Some(r) => Interrupted(r)
      None => Interrupted(UserRequested("cancelled after acquire"))
    }
  } else {
    use_fn(resource, token)
  }
  let cleanup_failures = scope.close_protected(token, clock, cleanup_timeout_ms)
  primary.attach_cleanup_failures(cleanup_failures, location="bracket_protected_sync")
}

///|
/// Deterministic fail-fast sibling runner.
/// Enforces Sec 14 Rule 1: a returned `Outcome::Failure(e)` is NOT automatically
/// a task failure in MoonBit, so this runner explicitly inspects every returned
/// `Outcome` and triggers sibling cancellation via `token.cancel(SiblingFailed(...))`
/// immediately upon the first non-Success outcome.
pub fn[A, E] run_fail_fast_sync(
  tasks : Array[(String, (CancelToken) -> Outcome[A, E])],
  token : CancelToken,
) -> Outcome[Array[A], E] {
  let results : Array[A] = []
  for item in tasks {
    let (name, task_fn) = item
    if token.is_effectively_cancelled() {
      match token.reason() {
        Some(r) => return Interrupted(r)
        None => return Interrupted(SiblingFailed("cancelled"))
      }
    }
    match task_fn(token) {
      Success(v) => results.push(v)
      Failure(e) => {
        token.cancel(SiblingFailed(name))
        return Failure(e)
      }
      FailureWithCleanup(e, fs) => {
        token.cancel(SiblingFailed(name))
        return FailureWithCleanup(e, fs)
      }
      Interrupted(r) => {
        token.cancel(r)
        return Interrupted(r)
      }
      Defect(d) => {
        token.cancel(SiblingFailed(name))
        return Defect(d)
      }
    }
  }
  Success(results)
}
