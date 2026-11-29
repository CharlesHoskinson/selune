///|
/// Flat multi-reason failure cause inspired by Effect v4 (flat `Array[Reason[E]]`
/// instead of nested cause trees). Preserves ALL primary failures, defects,
/// interruptions, and cleanup errors without ever overwriting an earlier failure
/// (avoiding `TaskGroup::add_defer`'s `tg.state = Fail(err)` overwrite hazard).
#derive(Eq, Debug)
pub(all) enum Reason[E] {
  Fail(E)
  Die(Defect)
  Interrupt(CancelReason)
  Cleanup(CleanupFailure)
}

///|
/// Flat collection of failure reasons in chronological order.
#derive(Eq, Debug)
pub(all) struct Cause[E] {
  reasons : Array[Reason[E]]
}

///|
pub fn[E] Cause::empty() -> Cause[E] {
  { reasons: [] }
}

///|
pub fn[E] Cause::fail(err : E) -> Cause[E] {
  { reasons: [Fail(err)] }
}

///|
pub fn[E] Cause::die(defect : Defect) -> Cause[E] {
  { reasons: [Die(defect)] }
}

///|
pub fn[E] Cause::interrupt(reason : CancelReason) -> Cause[E] {
  { reasons: [Interrupt(reason)] }
}

///|
pub fn[E] Cause::cleanup(cf : CleanupFailure) -> Cause[E] {
  { reasons: [Cleanup(cf)] }
}

///|
pub fn[E] Cause::is_empty(self : Cause[E]) -> Bool {
  self.reasons.is_empty()
}

///|
pub fn[E] Cause::append_reason(self : Cause[E], reason : Reason[E]) -> Cause[E] {
  let out = self.reasons.copy()
  out.push(reason)
  { reasons: out }
}

///|
/// Lossless flat merge preserving ALL reasons from both causes in order.
pub fn[E] Cause::combine(self : Cause[E], other : Cause[E]) -> Cause[E] {
  let out = self.reasons.copy()
  for r in other.reasons {
    out.push(r)
  }
  { reasons: out }
}

///|
/// Returns the first domain failure (`Reason::Fail`), never overwritten by later defects or cleanups.
pub fn[E] Cause::first_failure(self : Cause[E]) -> E? {
  for r in self.reasons {
    match r {
      Fail(e) => return Some(e)
      _ => ()
    }
  }
  None
}

///|
pub fn[E] Cause::all_failures(self : Cause[E]) -> Array[E] {
  let out : Array[E] = []
  for r in self.reasons {
    match r {
      Fail(e) => out.push(e)
      _ => ()
    }
  }
  out
}

///|
pub fn[E] Cause::all_defects(self : Cause[E]) -> Array[Defect] {
  let out : Array[Defect] = []
  for r in self.reasons {
    match r {
      Die(d) => out.push(d)
      _ => ()
    }
  }
  out
}

///|
pub fn[E] Cause::all_interrupts(self : Cause[E]) -> Array[CancelReason] {
  let out : Array[CancelReason] = []
  for r in self.reasons {
    match r {
      Interrupt(cr) => out.push(cr)
      _ => ()
    }
  }
  out
}

///|
pub fn[E] Cause::all_cleanup_failures(self : Cause[E]) -> Array[CleanupFailure] {
  let out : Array[CleanupFailure] = []
  for r in self.reasons {
    match r {
      Cleanup(cf) => out.push(cf)
      _ => ()
    }
  }
  out
}

///|
pub fn[E] Cause::has_interrupt(self : Cause[E]) -> Bool {
  for r in self.reasons {
    if r is Interrupt(_) {
      return true
    }
  }
  false
}

///|
/// Convert an `Outcome[A, E]` into its flat multi-reason `Cause[E]` (`empty` on `Success`).
pub fn[A, E] Outcome::to_cause(self : Outcome[A, E]) -> Cause[E] {
  match self {
    Success(_) => Cause::empty()
    Failure(e) => Cause::fail(e)
    Interrupted(r) => Cause::interrupt(r)
    InterruptedWithCleanup(r, fs) => {
      let reasons : Array[Reason[E]] = [Interrupt(r)]
      for cf in fs {
        reasons.push(Cleanup(cf))
      }
      { reasons, }
    }
    Defect(d) => Cause::die(d)
    FailureWithCleanup(e, fs) => {
      let reasons : Array[Reason[E]] = [Fail(e)]
      for cf in fs {
        reasons.push(Cleanup(cf))
      }
      { reasons, }
    }
  }
}

///|
/// Project a non-empty flat `Cause[E]` back to `Outcome[A, E]` preserving priority:
/// 1. Domain failure + any cleanup failures -> `FailureWithCleanup(first_e, all_cleanups)`
/// 2. Domain failure only -> `Failure(first_e)`
/// 3. Interruption + any cleanup failures -> `InterruptedWithCleanup(first_interrupt, all_cleanups)`
/// 4. Interruption only -> `Interrupted(first_interrupt)`
/// 5. Defect (+ cleanup summary if any) -> `Defect(...)`
/// 6. Cleanup-only failures -> `Defect` summarizing cleanup errors
pub fn[A, E] Outcome::from_cause(
  cause : Cause[E],
  location? : String = "Outcome::from_cause",
) -> Outcome[A, E] {
  let cleanups = cause.all_cleanup_failures()
  match cause.first_failure() {
    Some(e) =>
      if cleanups.is_empty() {
        Failure(e)
      } else {
        FailureWithCleanup(e, cleanups)
      }
    None => {
      let interrupts = cause.all_interrupts()
      if !interrupts.is_empty() {
        return if cleanups.is_empty() {
          Interrupted(interrupts[0])
        } else {
          InterruptedWithCleanup(interrupts[0], cleanups)
        }
      }
      let defects = cause.all_defects()
      if !defects.is_empty() {
        let d = defects[0]
        return if cleanups.is_empty() {
          Defect(d)
        } else {
          let summary = format_cleanup_summary(cleanups)
          Defect({
            message: "\{d.message}; cleanup failures: \{summary}",
            location: d.location,
          })
        }
      }
      let summary = format_cleanup_summary(cleanups)
      Defect({ message: "cleanup-only cause: \{summary}", location })
    }
  }
}

///|
/// Exit status passed to every Scope finalizer so cleanup can distinguish
/// normal completion, domain failure, cancellation, or defect.
#derive(Eq, Debug)
pub(all) enum ExitStatus {
  ExitSucceeded
  ExitFailed(String)
  ExitInterrupted(CancelReason)
  ExitDefected(Defect)
}

///|
pub fn[A, E] Outcome::exit_status_with(
  self : Outcome[A, E],
  format_err : (E) -> String,
) -> ExitStatus {
  match self {
    Success(_) => ExitSucceeded
    Failure(e) => ExitFailed(format_err(e))
    FailureWithCleanup(e, _) => ExitFailed(format_err(e))
    Interrupted(r) | InterruptedWithCleanup(r, _) => ExitInterrupted(r)
    Defect(d) => ExitDefected(d)
  }
}

///|
pub fn[A, E] Outcome::exit_status(self : Outcome[A, E]) -> ExitStatus {
  match self {
    Success(_) => ExitSucceeded
    Failure(_) | FailureWithCleanup(_, _) => ExitFailed("domain failure")
    Interrupted(r) | InterruptedWithCleanup(r, _) => ExitInterrupted(r)
    Defect(d) => ExitDefected(d)
  }
}

///|
/// Exit-aware cleanup entry registered inside a `Scope`.
pub struct ExitFinalizer {
  resource : String
  release : (ExitStatus) -> Result[Unit, String]
}

///|
/// Effect-v4-inspired `Scope` with LIFO exit-aware finalizers, cancellation shielding,
/// late-registration protection (closed scopes immediately release late finalizers/resources
/// so nothing leaks silently!), measured sync duration overrun reporting (clearly distinguished
/// from preemptive async deadlines), and flat multi-reason `Cause` collection.
pub struct Scope {
  finalizers : Array[ExitFinalizer]
  mut closed : Bool
  priv mut close_exit : ExitStatus?
  priv late_failures : Array[CleanupFailure]
}

///|
pub fn Scope::new() -> Scope {
  { finalizers: [], closed: false, close_exit: None, late_failures: [] }
}

///|
pub fn Scope::is_closed(self : Scope) -> Bool {
  self.closed
}

///|
pub fn Scope::late_cleanup_failures(self : Scope) -> Array[CleanupFailure] {
  self.late_failures.copy()
}

///|
/// Register a finalizer that receives the scope's `ExitStatus` upon close.
/// If this scope is ALREADY closed (late registration, P1-06 / C13), runs the
/// finalizer IMMEDIATELY with the recorded close `ExitStatus` and captures any
/// failure in `late_cleanup_failures()` so no resource is ever silently leaked!
pub fn Scope::add_finalizer(
  self : Scope,
  resource : String,
  release : (ExitStatus) -> Result[Unit, String],
) -> Unit {
  if self.closed {
    let exit = match self.close_exit {
      Some(e) => e
      None => ExitFailed("scope already closed")
    }
    match release(exit) {
      Ok(_) => ()
      Err(msg) =>
        self.late_failures.push({
          resource,
          message: "late finalizer on closed scope failed: \{msg}",
          timed_out: false,
        })
    }
    return
  }
  self.finalizers.push({ resource, release })
}

///|
/// Checked late-registration-safe finalizer registration: returns `Err` (after
/// immediately executing `release`) if the scope was already closed.
pub fn Scope::add_finalizer_checked(
  self : Scope,
  resource : String,
  release : (ExitStatus) -> Result[Unit, String],
) -> Result[Unit, CleanupFailure] {
  if self.closed {
    let exit = match self.close_exit {
      Some(e) => e
      None => ExitFailed("scope already closed")
    }
    let detail = match release(exit) {
      Ok(_) => "scope already closed (finalizer executed immediately)"
      Err(msg) => "scope already closed and immediate finalizer failed: \{msg}"
    }
    let cf : CleanupFailure = { resource, message: detail, timed_out: false }
    self.late_failures.push(cf)
    return Err(cf)
  }
  self.finalizers.push({ resource, release })
  Ok(())
}

///|
/// Acquire a resource and register its exit-aware finalizer atomically at acquisition.
/// Prefer `try_acquire_release` when the caller can handle a closed-scope rejection
/// before acquisition; if called on an already-closed scope, immediately invokes
/// `release_fn` after acquisition so the resource is NEVER leaked.
pub fn[R, E] Scope::acquire_release(
  self : Scope,
  resource : String,
  acquire_fn : () -> Result[R, E],
  release_fn : (R, ExitStatus) -> Result[Unit, String],
) -> Result[R, E] {
  match acquire_fn() {
    Err(e) => Err(e)
    Ok(res) => {
      if self.closed {
        let exit = match self.close_exit {
          Some(e) => e
          None => ExitFailed("scope already closed")
        }
        match release_fn(res, exit) {
          Ok(_) => ()
          Err(msg) =>
            self.late_failures.push({
              resource,
              message: "late acquire_release cleanup failed: \{msg}",
              timed_out: false,
            })
        }
        return Ok(res)
      }
      self.finalizers.push({
        resource,
        release: exit => release_fn(res, exit),
      })
      Ok(res)
    }
  }
}

///|
/// Closed-scope-rejecting resource acquisition: refuses to call `acquire_fn` at all
/// when the scope is already closed (returns `Interrupted(Shutdown("scope already closed"))`),
/// preventing unreleasable resource acquisition on closed scopes (P1-06 / C13).
pub fn[R, E] Scope::try_acquire_release(
  self : Scope,
  resource : String,
  acquire_fn : () -> Result[R, E],
  release_fn : (R, ExitStatus) -> Result[Unit, String],
) -> Outcome[R, E] {
  if self.closed {
    return Interrupted(Shutdown("cannot acquire \{resource}: scope already closed"))
  }
  match acquire_fn() {
    Err(e) => Failure(e)
    Ok(res) => {
      self.finalizers.push({
        resource,
        release: exit => release_fn(res, exit),
      })
      Success(res)
    }
  }
}

///|
/// Close the scope sequentially in strict LIFO order, passing `exit` to every finalizer,
/// shielded from outer cancellation.
/// Note on synchronous duration bounds (P1-06 / C13): synchronous closures cannot be
/// preempted mid-execution; therefore this method records *measured* post-return overruns
/// AND enforces a cumulative cleanup deadline budget across remaining finalizers (use
/// `async_rt::AsyncScope` or `host_proc` for preemptively enforced deadlines).
pub fn Scope::close_sequential(
  self : Scope,
  exit : ExitStatus,
  token : CancelToken,
  clock : ClockService,
  cleanup_timeout_ms : Int64,
) -> Array[CleanupFailure] {
  if self.closed {
    return self.late_failures.copy()
  }
  self.closed = true
  self.close_exit = Some(exit)
  let failures : Array[CleanupFailure] = []
  let scope_start = (clock.now_ms)()
  token.protect_from_cancel(() => {
    let mut i = self.finalizers.length()
    for ;; {
      if i <= 0 {
        break
      }
      i = i - 1
      let fin = self.finalizers[i]
      let start = (clock.now_ms)()
      let elapsed_before = start - scope_start
      if cleanup_timeout_ms > 0L && elapsed_before > cleanup_timeout_ms {
        // Still release the resource so nothing leaks, while reporting the
        // enforced cumulative cleanup deadline breach explicitly!
        let res = (fin.release)(exit)
        let msg = match res {
          Ok(_) =>
            "cumulative sync cleanup deadline already exceeded before release (\{elapsed_before}ms > \{cleanup_timeout_ms}ms)"
          Err(m) =>
            "cumulative sync cleanup deadline exceeded and release failed: \{m}"
        }
        failures.push({ resource: fin.resource, message: msg, timed_out: true })
        continue
      }
      let res = (fin.release)(exit)
      let elapsed = (clock.now_ms)() - start
      let overrun_measured = cleanup_timeout_ms > 0L &&
        elapsed > cleanup_timeout_ms
      match res {
        Ok(_) =>
          if overrun_measured {
            failures.push({
              resource: fin.resource,
              message: "measured sync finalizer overrun (non-preemptive: \{elapsed}ms > \{cleanup_timeout_ms}ms)",
              timed_out: true,
            })
          }
        Err(msg) =>
          failures.push({
            resource: fin.resource,
            message: msg,
            timed_out: overrun_measured,
          })
      }
    }
  })
  for lf in self.late_failures {
    failures.push(lf)
  }
  failures
}

///|
/// Execute a computation with an explicit exit-aware `Scope`, automatically closing
/// all registered finalizers in LIFO order with the primary `ExitStatus`,
/// shielded from cancellation and preserving all failures in `Outcome` + `Cause`.
pub fn[A, E] with_scope_sync(
  token : CancelToken,
  clock : ClockService,
  cleanup_timeout_ms : Int64,
  body : (Scope, CancelToken) -> Outcome[A, E],
) -> (Outcome[A, E], Cause[E]) {
  let scope = Scope::new()
  let primary = if token.is_effectively_cancelled() {
    match token.reason() {
      Some(r) => Interrupted(r)
      None => Interrupted(UserRequested("cancelled before scope body"))
    }
  } else {
    body(scope, token)
  }
  let exit = primary.exit_status()
  let cleanup_failures = scope.close_sequential(
    exit, token, clock, cleanup_timeout_ms,
  )
  let mut cause = primary.to_cause()
  for cf in cleanup_failures {
    cause = cause.append_reason(Cleanup(cf))
  }
  let final_outcome = primary.attach_cleanup_failures(
    cleanup_failures,
    location="with_scope_sync",
  )
  (final_outcome, cause)
}
