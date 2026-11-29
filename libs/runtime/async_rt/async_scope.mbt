///|
/// Async exit-aware Scope supporting BOTH LIFO sequential finalizers AND parallel
/// finalizers, each shielded from outer cancellation and bounded by `cleanup_timeout_ms`.
pub struct AsyncFinalizer {
  resource : String
  release : async (@rt.ExitStatus) -> Result[Unit, String]
}

///|
pub struct AsyncScope {
  finalizers : Array[AsyncFinalizer]
  mut closed : Bool
  priv mut close_exit : @rt.ExitStatus?
  priv late_failures : Array[@rt.CleanupFailure]
}

///|
pub fn AsyncScope::new() -> AsyncScope {
  { finalizers: [], closed: false, close_exit: None, late_failures: [] }
}

///|
pub fn AsyncScope::is_closed(self : AsyncScope) -> Bool {
  self.closed
}

///|
pub fn AsyncScope::late_cleanup_failures(
  self : AsyncScope,
) -> Array[@rt.CleanupFailure] {
  self.late_failures.copy()
}

///|
/// Register an async finalizer on an open scope.
/// Rejects deterministically (`Err`) if the scope is ALREADY closed so no
/// unreleasable resource is silently accepted (P1-06 / C13). Use
/// `add_finalizer_or_run` when late registration should execute immediately.
pub fn AsyncScope::add_finalizer(
  self : AsyncScope,
  resource : String,
  release : async (@rt.ExitStatus) -> Result[Unit, String],
) -> Result[Unit, String] {
  if self.closed {
    return Err("cannot register finalizer '\{resource}': async scope already closed")
  }
  self.finalizers.push({ resource, release })
  Ok(())
}

///|
/// Register an async finalizer, OR if the scope is already closed, run it
/// IMMEDIATELY under cancellation protection with enforced `cleanup_timeout_ms`
/// so the resource is never leaked (P1-06 / C13).
pub async fn AsyncScope::add_finalizer_or_run(
  self : AsyncScope,
  resource : String,
  release : async (@rt.ExitStatus) -> Result[Unit, String],
  cleanup_timeout_ms? : Int = 5000,
) -> Result[Unit, @rt.CleanupFailure] noraise {
  if self.closed {
    let exit = match self.close_exit {
      Some(e) => e
      None => ExitFailed("async scope already closed")
    }
    match
      run_one_bounded_finalizer(
        { resource, release },
        exit,
        cleanup_timeout_ms,
      ) {
      Some(cf) => {
        self.late_failures.push(cf)
        return Err(cf)
      }
      None => return Ok(())
    }
  }
  self.finalizers.push({ resource, release })
  Ok(())
}

///|
async fn run_one_bounded_finalizer(
  fin : AsyncFinalizer,
  exit : @rt.ExitStatus,
  cleanup_timeout_ms : Int,
) -> @rt.CleanupFailure? noraise {
  let release_res : Ref[Result[Unit, String]?] = { val: None }
  let timed_out : Ref[Bool] = { val: false }
  @async.protect_from_cancel(() => {
    @async.with_task_group(group => {
      let task = group.spawn(() => {
        let r = (fin.release)(exit)
        release_res.val = Some(r)
      })
      if cleanup_timeout_ms > 0 {
        group.spawn_bg(no_wait=true, () => {
          @async.sleep(cleanup_timeout_ms)
          if release_res.val is None {
            timed_out.val = true
            task.cancel()
          }
        })
      }
      try task.wait() catch {
        err =>
          if !timed_out.val {
            release_res.val = Some(Err(@debug.to_string(err)))
          }
      }
    }) catch {
      err =>
        if !timed_out.val && release_res.val is None {
          release_res.val = Some(Err(@debug.to_string(err)))
        }
    }
  }) catch {
    err =>
      if !timed_out.val && release_res.val is None {
        release_res.val = Some(Err(@debug.to_string(err)))
      }
  }
  if timed_out.val {
    Some({
      resource: fin.resource,
      message: "async finalizer timed out after \{cleanup_timeout_ms}ms",
      timed_out: true,
    })
  } else {
    match release_res.val {
      Some(Ok(_)) => None
      Some(Err(msg)) =>
        Some({ resource: fin.resource, message: msg, timed_out: false })
      None =>
        Some({
          resource: fin.resource,
          message: "async finalizer terminated without result",
          timed_out: false,
        })
    }
  }
}

///|
/// Close AsyncScope sequentially in strict LIFO order, shielded from outer cancellation,
/// collecting ALL cleanup failures into a flat array.
pub async fn AsyncScope::close_sequential(
  self : AsyncScope,
  exit : @rt.ExitStatus,
  cleanup_timeout_ms : Int,
) -> Array[@rt.CleanupFailure] noraise {
  if self.closed {
    return self.late_failures.copy()
  }
  self.closed = true
  self.close_exit = Some(exit)
  let failures : Array[@rt.CleanupFailure] = []
  let mut i = self.finalizers.length()
  for ;; {
    if i <= 0 {
      break
    }
    i = i - 1
    match
      run_one_bounded_finalizer(self.finalizers[i], exit, cleanup_timeout_ms) {
      Some(cf) => failures.push(cf)
      None => ()
    }
  }
  for lf in self.late_failures {
    failures.push(lf)
  }
  failures
}

///|
/// Close AsyncScope with all finalizers running in PARALLEL, shielded from outer
/// cancellation, with each finalizer bounded by `cleanup_timeout_ms`.
/// A failing finalizer NEVER cancels sibling finalizers; all failures are collected.
pub async fn AsyncScope::close_parallel(
  self : AsyncScope,
  exit : @rt.ExitStatus,
  cleanup_timeout_ms : Int,
) -> Array[@rt.CleanupFailure] noraise {
  if self.closed {
    return self.late_failures.copy()
  }
  self.closed = true
  self.close_exit = Some(exit)
  let n = self.finalizers.length()
  let slots : Array[@rt.CleanupFailure?] = Array::make(n, None)
  @async.protect_from_cancel(() => {
    @async.with_task_group(group => {
      for i in 0..<n {
        let idx = i
        let fin = self.finalizers[idx]
        group.spawn_bg(() => {
          slots[idx] = run_one_bounded_finalizer(fin, exit, cleanup_timeout_ms)
        })
      }
    })
  }) catch {
    _ => ()
  }
  let failures : Array[@rt.CleanupFailure] = []
  for slot in slots {
    match slot {
      Some(cf) => failures.push(cf)
      None => ()
    }
  }
  for lf in self.late_failures {
    failures.push(lf)
  }
  failures
}

///|
/// Run body inside an AsyncScope, closing finalizers either sequentially (LIFO) or in parallel,
/// passing exact `ExitStatus` to every finalizer and preserving flat multi-reason `Cause[E]`.
pub async fn[A, E] with_async_scope(
  parallel_finalizers : Bool,
  cleanup_timeout_ms : Int,
  body : async (AsyncScope) -> @rt.Outcome[A, E],
) -> (@rt.Outcome[A, E], @rt.Cause[E]) noraise {
  let scope = AsyncScope::new()
  let primary : @rt.Outcome[A, E] = match (
    @async.handle_cancellation(() => body(scope)) catch {
      err =>
        Some(
          @rt.Outcome::Defect({
            message: "scope body raised: \{@debug.to_string(err)}",
            location: "async_rt::with_async_scope",
          }),
        )
    }
  ) {
    Some(out) => out
    None => @rt.Outcome::Interrupted(UserRequested("scope cancelled"))
  }
  let exit = primary.exit_status()
  let cfs = if parallel_finalizers {
    scope.close_parallel(exit, cleanup_timeout_ms)
  } else {
    scope.close_sequential(exit, cleanup_timeout_ms)
  }
  let mut cause = primary.to_cause()
  for cf in cfs {
    cause = cause.append_reason(Cleanup(cf))
  }
  let final_out = primary.attach_cleanup_failures(
    cfs,
    location="async_rt::with_async_scope",
  )
  (final_out, cause)
}
