///|
/// Isolated async execution layer (`hoskinson/agentic_runtime/async_rt`).
/// This is the ONLY package in the repository allowed to import `moonbitlang/core/async`.
///
/// Confirmed MoonBit 1.0 RC1 rules enforced here:
/// - Diagnostic E4188 (`async_with_error_poly`): NO `raise?` on any `async fn`.
/// - Diagnostic E0098 (`cancellable_defer`): async cleanup wrapped in `@async.protect_from_cancel`.
/// - TaskGroup::add_defer overwrites earlier errors (`task_group.mbt:269-273`): we explicitly
///   accumulate `Array[CleanupFailure]` into `Outcome::FailureWithCleanup` instead.
/// - Returned error value is NOT a task failure: `run_fail_fast_outcomes` explicitly inspects
///   returned `Outcome[A, E]` and raises `SiblingAbort` inside `with_task_group` to cancel siblings.

///|
priv suberror SiblingAbort {
  SiblingAbort(String)
}

///|
/// Cancellation-protected, duration-bounded async resource bracket.
/// 1. Registers cleanup atomically at acquisition.
/// 2. Protects cleanup from outer cancellation via `@async.protect_from_cancel`.
/// 3. Bounds cleanup duration via an inner cancellable task + timeout timer so hung cleanup
///    cannot block shutdown indefinitely, recording `CleanupFailure { timed_out: true }`.
/// 4. Preserves the first failure (`Outcome::FailureWithCleanup(e, cleanup_failures)`).
pub async fn[R, A, E] bracket_protected(
  resource_name : String,
  cleanup_timeout_ms : Int,
  acquire : async () -> @rt.Outcome[R, E],
  release : async (R) -> Result[Unit, String],
  use_fn : async (R) -> @rt.Outcome[A, E],
) -> @rt.Outcome[A, E] noraise {
  let acquired_opt : @rt.Outcome[R, E]? = @async.handle_cancellation(() => {
    acquire()
  }) catch {
    err =>
      Some(
        @rt.Outcome::Defect({
          message: "acquire raised unexpected error: \{@debug.to_string(err)}",
          location: "async_rt::bracket_protected",
        }),
      )
  }
  let resource : R = match acquired_opt {
    None =>
      return @rt.Outcome::Interrupted(UserRequested("cancelled during acquire"))
    Some(Success(r)) => r
    Some(Failure(e)) => return @rt.Outcome::Failure(e)
    Some(Interrupted(r)) => return @rt.Outcome::Interrupted(r)
    Some(Defect(d)) => return @rt.Outcome::Defect(d)
    Some(FailureWithCleanup(e, fs)) =>
      return @rt.Outcome::FailureWithCleanup(e, fs)
  }

  // Run main work while capturing cancellation into Outcome::Interrupted so cleanup still runs.
  let primary : @rt.Outcome[A, E] = match (
    @async.handle_cancellation(() => use_fn(resource)) catch {
      err =>
        Some(
          @rt.Outcome::Defect({
            message: "use_fn raised unexpected error: \{@debug.to_string(err)}",
            location: "async_rt::bracket_protected",
          }),
        )
    }
  ) {
    Some(out) => out
    None => @rt.Outcome::Interrupted(UserRequested("cancelled during body"))
  }

  // Run cleanup protected from OUTER cancellation, yet bounded by `cleanup_timeout_ms`
  // via a nested unshielded child task so a wedged finalizer cannot hang forever.
  let cleanup_failures : Array[@rt.CleanupFailure] = []
  @async.protect_from_cancel(() => {
    let release_res : Ref[Result[Unit, String]?] = { val: None }
    let timed_out : Ref[Bool] = { val: false }
    @async.with_task_group(group => {
      let cleanup_task = group.spawn(() => {
        let r = release(resource)
        release_res.val = Some(r)
      })
      if cleanup_timeout_ms > 0 {
        group.spawn_bg(no_wait=true, () => {
          @async.sleep(cleanup_timeout_ms)
          if release_res.val is None {
            timed_out.val = true
            cleanup_task.cancel()
          }
        })
      }
      try cleanup_task.wait() catch {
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
    if timed_out.val {
      cleanup_failures.push({
        resource: resource_name,
        message: "cleanup timed out after \{cleanup_timeout_ms}ms",
        timed_out: true,
      })
    } else {
      match release_res.val {
        Some(Ok(_)) => ()
        Some(Err(msg)) =>
          cleanup_failures.push({
            resource: resource_name,
            message: msg,
            timed_out: false,
          })
        None =>
          cleanup_failures.push({
            resource: resource_name,
            message: "cleanup terminated without result",
            timed_out: false,
          })
      }
    }
  }) catch {
    err =>
      cleanup_failures.push({
        resource: resource_name,
        message: "protected cleanup raised: \{@debug.to_string(err)}",
        timed_out: false,
      })
  }

  primary.attach_cleanup_failures(
    cleanup_failures,
    location="async_rt::bracket_protected",
  )
}

///|
/// Fail-fast concurrent runner over tasks returning `Outcome[A, E]`.
/// Enforces Sec 14 Rule 1: because returning `Outcome::Failure(e)` completes normally
/// in MoonBit `with_task_group` (NOT a task failure!), we inspect each task's returned
/// `Outcome` and explicitly raise `SiblingAbort` to cancel all sibling tasks immediately,
/// while preserving and returning the exact first non-Success `Outcome`.
pub async fn[A, E] run_fail_fast_outcomes(
  tasks : Array[(String, async () -> @rt.Outcome[A, E])],
) -> @rt.Outcome[Array[A], E] noraise {
  let n = tasks.length()
  let slots : Array[A?] = Array::make(n, None)
  let first_failure : Ref[@rt.Outcome[Array[A], E]?] = { val: None }
  let group_status = @async.handle_cancellation(() => {
    @async.with_task_group(group => {
      for i in 0..<n {
        let idx = i
        let (name, task_fn) = tasks[idx]
        group.spawn_bg(() => {
          let out = task_fn()
          match out {
            Success(v) => slots[idx] = Some(v)
            Failure(e) => {
              if first_failure.val is None {
                first_failure.val = Some(@rt.Outcome::Failure(e))
              }
              raise SiblingAbort(name)
            }
            FailureWithCleanup(e, fs) => {
              if first_failure.val is None {
                first_failure.val = Some(@rt.Outcome::FailureWithCleanup(e, fs))
              }
              raise SiblingAbort(name)
            }
            Interrupted(r) => {
              if first_failure.val is None {
                first_failure.val = Some(@rt.Outcome::Interrupted(r))
              }
              raise SiblingAbort(name)
            }
            Defect(d) => {
              if first_failure.val is None {
                first_failure.val = Some(@rt.Outcome::Defect(d))
              }
              raise SiblingAbort(name)
            }
          }
        })
      }
    })
  }) catch {
    SiblingAbort(_) => Some(())
    err => {
      if first_failure.val is None {
        first_failure.val = Some(
          @rt.Outcome::Defect({
            message: "task group raised unexpected error: \{@debug.to_string(err)}",
            location: "async_rt::run_fail_fast_outcomes",
          }),
        )
      }
      Some(())
    }
  }
  match group_status {
    None =>
      return @rt.Outcome::Interrupted(UserRequested("fail-fast group cancelled"))
    Some(_) => ()
  }
  match first_failure.val {
    Some(fail_out) => fail_out
    None => {
      let values : Array[A] = []
      for i in 0..<n {
        match slots[i] {
          Some(v) => values.push(v)
          None =>
            return @rt.Outcome::Defect({
              message: "missing result slot \{i}",
              location: "async_rt::run_fail_fast_outcomes",
            })
        }
      }
      @rt.Outcome::Success(values)
    }
  }
}

///|
/// Speculative parallel wave runner (e.g. validating A, A+B, A+B+C in parallel).
/// Deliberately returns each prefix's `Outcome[A, E]` as a value so a failing deeper
/// speculative batch (A+B) does NOT cancel a passing shorter prefix (A).
pub async fn[A, E] run_speculative_wave(
  tasks : Array[async () -> @rt.Outcome[A, E]],
) -> Array[@rt.Outcome[A, E]] noraise {
  let n = tasks.length()
  let results : Array[@rt.Outcome[A, E]] = Array::make(
    n,
    @rt.Outcome::Interrupted(UserRequested("not started")),
  )
  let status = @async.handle_cancellation(() => {
    @async.with_task_group(group => {
      for i in 0..<n {
        let idx = i
        let task_fn = tasks[idx]
        group.spawn_bg(() => {
          let out = task_fn() catch {
            err =>
              @rt.Outcome::Defect({
                message: "speculative task raised: \{@debug.to_string(err)}",
                location: "async_rt::run_speculative_wave",
              })
          }
          results[idx] = out
        })
      }
    })
  }) catch {
    _ => Some(())
  }
  match status {
    None => {
      for i in 0..<n {
        if results[i] is Interrupted(_) {
          results[i] = @rt.Outcome::Interrupted(UserRequested("wave cancelled"))
        }
      }
      results
    }
    Some(_) => results
  }
}

///|
/// Real host process runner backed by `moonbitlang/core/async/process`.
/// Enforces timeout via `@async.with_timeout_opt` and graceful cancellation,
/// returning `Outcome[ProcessOutput, ProcessError]` with zero silent drops.
pub async fn run_host_process(
  req : @rt.ProcessRequest,
) -> @rt.Outcome[@rt.ProcessOutput, @rt.ProcessError] noraise {
  let start = @async.now()
  let timeout_i32 = if req.timeout_ms <= 0L {
    30000
  } else if req.timeout_ms > 2147483647L {
    2147483647
  } else {
    req.timeout_ms.to_int()
  }
  let cwd_view : StringView? = match req.cwd {
    Some(dir) => Some(dir[:])
    None => None
  }
  let res_opt : @rt.Outcome[@rt.ProcessOutput, @rt.ProcessError]? = @async.handle_cancellation(() => {
    let timed = @async.with_timeout_opt(timeout_i32, () => {
      let proc_res = match cwd_view {
        Some(dir) =>
          @process.run(
            req.program[:],
            req.args[:],
            extra_env=req.env,
            inherit_env=true,
            stdout=Collect,
            stderr=Collect,
            cwd=dir,
            cancel_handler=@process.graceful_cancel(timeout=200),
            accepted_exit_code=_ => true,
          )
        None =>
          @process.run(
            req.program[:],
            req.args[:],
            extra_env=req.env,
            inherit_env=true,
            stdout=Collect,
            stderr=Collect,
            cancel_handler=@process.graceful_cancel(timeout=200),
            accepted_exit_code=_ => true,
          )
      }
      let stdout_str = proc_res.stdout_text() catch { _ => "" }
      let stderr_str = proc_res.stderr_text() catch { _ => "" }
      let elapsed = @async.now() - start
      let po : @rt.ProcessOutput = {
        exit_code: proc_res.exit_code,
        stdout: stdout_str,
        stderr: stderr_str,
        duration_ms: elapsed,
      }
      @rt.Outcome::Success(po)
    })
    match timed {
      Some(out) => out
      None => {
        let pe : @rt.ProcessError = {
          message: "process timed out after \{timeout_i32}ms: \{req.program}",
          timed_out: true,
        }
        @rt.Outcome::Failure(pe)
      }
    }
  }) catch {
    err => {
      let pe : @rt.ProcessError = {
        message: "process execution error: \{@debug.to_string(err)}",
        timed_out: false,
      }
      Some(@rt.Outcome::Failure(pe))
    }
  }
  match res_opt {
    Some(out) => out
    None => @rt.Outcome::Interrupted(UserRequested("process cancelled"))
  }
}
