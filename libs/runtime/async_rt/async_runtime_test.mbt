///|
async test "returned error value does NOT cancel siblings in raw task group, while run_fail_fast_outcomes DOES" {
  // 1. Prove Sec 14 Rule 1: a returned Err/Failure completes normally in raw with_task_group.
  let raw_sibling_completed : Ref[Bool] = { val: false }
  @async.with_task_group(group => {
    group.spawn_bg(() => {
      let _returned : @rt.Outcome[Int, String] = @rt.Outcome::Failure(
        "returned-not-raised",
      )
      ()
    })
    group.spawn_bg(() => {
      @async.sleep(30)
      raw_sibling_completed.val = true
    })
  })
  assert_true(raw_sibling_completed.val)

  // 2. Prove run_fail_fast_outcomes inspects returned Failure and actively cancels siblings!
  let fast_sibling_completed : Ref[Bool] = { val: false }
  let fast_sibling_cancelled : Ref[Bool] = { val: false }
  let out : @rt.Outcome[Array[Int], String] = @async_rt.run_fail_fast_outcomes([
    (
      "failing-child",
      () => {
        @async.sleep(10)
        @rt.Outcome::Failure("domain-check-failed")
      },
    ),
    (
      "slow-sibling",
      () => {
        match @async.handle_cancellation(() => @async.sleep(200)) {
          None => {
            fast_sibling_cancelled.val = true
            @rt.Outcome::Interrupted(SiblingFailed("failing-child"))
          }
          Some(_) => {
            fast_sibling_completed.val = true
            @rt.Outcome::Success(2)
          }
        }
      },
    ),
  ])
  assert_false(fast_sibling_completed.val)
  assert_true(fast_sibling_cancelled.val)
  assert_eq(out.primary_error(), Some("domain-check-failed"))
}

///|
async test "bracket_protected shields async cleanup from outer cancellation and preserves first failure" {
  let cleanup_finished : Ref[Bool] = { val: false }
  let out_ref : Ref[@rt.Outcome[Int, String]?] = { val: None }
  @async.with_task_group(root => {
    let worker = root.spawn(() => {
      let out : @rt.Outcome[Int, String] = @async_rt.bracket_protected(
        "worktree-async",
        200,
        () => @rt.Outcome::Success("wt-handle"),
        _wt => {
          // Even when the outer worker task is cancelled, protected async cleanup completes!
          @async.sleep(40)
          cleanup_finished.val = true
          Ok(())
        },
        _wt => {
          @async.sleep(500)
          @rt.Outcome::Success(1)
        },
      )
      out_ref.val = Some(out)
    })
    @async.sleep(15)
    worker.cancel()
    worker.wait() catch {
      _ => ()
    }
  })
  assert_true(cleanup_finished.val)
  match out_ref.val {
    Some(Interrupted(_)) => ()
    _ => fail("expected Interrupted outcome after outer cancellation")
  }
}

///|
async test "bracket_protected bounds hung cleanup and preserves first failure in FailureWithCleanup" {
  let out : @rt.Outcome[Int, String] = @async_rt.bracket_protected(
    "hung-worktree",
    30,
    () => @rt.Outcome::Success("wt"),
    _wt => {
      @async.sleep(500)
      Ok(())
    },
    _wt => @rt.Outcome::Failure("primary-compile-error"),
  )
  assert_eq(out.primary_error(), Some("primary-compile-error"))
  assert_true(out.has_cleanup_failures())
  let cfs = out.cleanup_failures()
  assert_eq(cfs.length(), 1)
  assert_eq(cfs[0].resource, "hung-worktree")
  assert_true(cfs[0].timed_out)
}

///|
async test "run_speculative_wave keeps passing shorter prefix when deeper batch fails" {
  let results : Array[@rt.Outcome[String, String]] = @async_rt.run_speculative_wave([
    () => {
      @async.sleep(25)
      @rt.Outcome::Success("batch-A-passed")
    },
    () => {
      @async.sleep(5)
      @rt.Outcome::Failure("batch-AB-failed-together")
    },
    () => {
      @async.sleep(10)
      @rt.Outcome::Failure("batch-ABC-failed")
    },
  ])
  assert_eq(results.length(), 3)
  assert_eq(results[0], @rt.Outcome::Success("batch-A-passed"))
  assert_eq(results[1], @rt.Outcome::Failure("batch-AB-failed-together"))
  assert_eq(results[2], @rt.Outcome::Failure("batch-ABC-failed"))
}

///|
async test "run_host_process executes real command, maps timeout to Interrupted(TimedOut), and kills process group" {
  let ok_out = @async_rt.run_host_process({
    program: "/bin/echo",
    args: ["moonbit-runtime-ok"],
    cwd: None,
    env: Map([]),
    timeout_ms: 5000L,
  })
  match ok_out {
    Success(po) => {
      assert_eq(po.exit_code, 0)
      assert_true(po.stdout.contains("moonbit-runtime-ok"))
      assert_true(po.duration_ms >= 0L)
    }
    _ => fail("expected echo command to succeed")
  }
  let to_out = @async_rt.run_host_process({
    program: "/bin/sleep",
    args: ["5"],
    cwd: None,
    env: Map([]),
    timeout_ms: 40L,
  })
  match to_out {
    Interrupted(TimedOut(ms)) => assert_eq(ms, 40L)
    _ => fail("expected sleep command to return Interrupted(TimedOut(40L))")
  }
  // Process-group supervision: grandchild holding stdout open dies with child on timeout!
  let pg_out = @async_rt.run_host_process({
    program: "/bin/bash",
    args: ["-c", "sleep 10 & sleep 10"],
    cwd: None,
    env: Map([]),
    timeout_ms: 80L,
  })
  match pg_out {
    Interrupted(TimedOut(ms)) => assert_eq(ms, 80L)
    _ =>
      fail(
        "expected process-group child+grandchild to return Interrupted(TimedOut(80L))",
      )
  }
}

///|
async test "Gap 35 & G9: async bracket_protected preserves cleanup failures after interruption" {
  let out_ref : Ref[@rt.Outcome[Int, String]?] = { val: None }
  let cause_ref : Ref[@rt.Cause[String]?] = { val: None }
  @async.with_task_group(root => {
    let worker = root.spawn(() => {
      let (out, cause) : (@rt.Outcome[Int, String], @rt.Cause[String]) = @async_rt.bracket_protected_with_cause(
        "async-wt-int",
        25,
        () => @rt.Outcome::Success("wt-handle"),
        _wt => {
          @async.sleep(300)
          Ok(())
        },
        _wt => {
          @async.sleep(500)
          @rt.Outcome::Success(1)
        },
      )
      out_ref.val = Some(out)
      cause_ref.val = Some(cause)
    })
    @async.sleep(15)
    worker.cancel()
    worker.wait() catch {
      _ => ()
    }
  })
  match out_ref.val {
    Some(out) => {
      assert_true(out.is_interrupted())
      assert_true(out.has_cleanup_failures())
      assert_eq(out.cleanup_failures().length(), 1)
      assert_eq(out.cleanup_failures()[0].resource, "async-wt-int")
      assert_true(out.cleanup_failures()[0].timed_out)
    }
    None => fail("expected InterruptedWithCleanup outcome")
  }
  match cause_ref.val {
    Some(cause) => {
      assert_true(cause.has_interrupt())
      assert_eq(cause.all_cleanup_failures().length(), 1)
    }
    None => fail("expected Cause with both Interrupt and Cleanup")
  }
}

///|
async test "with_async_scope sequential LIFO and parallel finalizers receive ExitStatus and preserve all errors" {
  // 1. Sequential LIFO
  let seq_log : Array[String] = []
  let (seq_out, seq_cause) : (
    @rt.Outcome[Int, String],
    @rt.Cause[String],
  ) = @async_rt.with_async_scope(false, 200, scope => {
    assert_true(
      scope.add_finalizer("first", exit => {
        assert_true(exit is ExitFailed(_))
        seq_log.push("first")
        Err("first-failed")
      })
      is Ok(_),
    )
    assert_true(
      scope.add_finalizer("second", exit => {
        assert_true(exit is ExitFailed(_))
        seq_log.push("second")
        Err("second-failed")
      })
      is Ok(_),
    )
    @rt.Outcome::Failure("primary-seq-err")
  })
  assert_eq(seq_log, ["second", "first"])
  assert_eq(seq_out.primary_error(), Some("primary-seq-err"))
  assert_eq(seq_out.cleanup_failures().length(), 2)
  assert_eq(seq_cause.all_cleanup_failures().length(), 2)

  // 2. Parallel finalizers: one failing or timing out NEVER cancels sibling finalizers
  let par_second_ran : Ref[Bool] = { val: false }
  let (par_out, par_cause) : (
    @rt.Outcome[Int, String],
    @rt.Cause[String],
  ) = @async_rt.with_async_scope(true, 40, scope => {
    assert_true(
      scope.add_finalizer("fast-err", _exit => {
        @async.sleep(5)
        Err("fast-cleanup-err")
      })
      is Ok(_),
    )
    assert_true(
      scope.add_finalizer("good-sibling", exit => {
        assert_true(exit is ExitFailed(_))
        @async.sleep(15)
        par_second_ran.val = true
        Ok(())
      })
      is Ok(_),
    )
    assert_true(
      scope.add_finalizer("hung-sibling", _exit => {
        @async.sleep(400)
        Ok(())
      })
      is Ok(_),
    )
    @rt.Outcome::Failure("primary-par-err")
  })
  assert_true(par_second_ran.val)
  assert_eq(par_out.primary_error(), Some("primary-par-err"))
  assert_eq(par_out.cleanup_failures().length(), 2)
  assert_eq(par_cause.all_cleanup_failures().length(), 2)
  assert_eq(par_out.cleanup_failures()[0].resource, "fast-err")
  assert_eq(par_out.cleanup_failures()[1].resource, "hung-sibling")
  assert_true(par_out.cleanup_failures()[1].timed_out)
}

///|
async test "Deferred, Latch, MultiSemaphore (non-leaking cancel), FiberHandle and FiberMap" {
  // 1. Deferred: one-shot promise completes and wakes waiters
  let def : @async_rt.Deferred[Int, String] = @async_rt.Deferred::new()
  let got : Ref[@rt.Exit[Int, String]?] = { val: None }
  @async.with_task_group(g => {
    g.spawn_bg(() => got.val = Some(def.wait()))
    @async.sleep(10)
    assert_true(def.succeed(42))
    assert_false(def.succeed(99)) // one-shot!
  })
  assert_eq(got.val, Some(ExitSuccess(42)))

  // 2. Latch: reusable gate opens and wakes waiters
  let latch = @async_rt.Latch::new()
  let woken : Ref[Int] = { val: 0 }
  @async.with_task_group(g => {
    g.spawn_bg(() => if latch.when_open() { woken.val = woken.val + 1 })
    g.spawn_bg(() => if latch.when_open() { woken.val = woken.val + 1 })
    @async.sleep(10)
    assert_true(latch.open())
  })
  assert_eq(woken.val, 2)
  assert_true(latch.close())

  // 3. MultiSemaphore: cancelled waiter leaks ZERO permits + dynamic resize works
  let sem = @async_rt.MultiSemaphore::new(2)
  assert_true(sem.try_acquire(2))
  assert_eq(sem.available_permits(), 0)
  @async.with_task_group(g => {
    let blocked = g.spawn(() => sem.acquire(2))
    @async.sleep(10)
    blocked.cancel()
    let _ = blocked.wait() catch { _ => false }
  })
  sem.release(2)
  assert_eq(sem.available_permits(), 2) // zero leaked permits!
  let sem_out : @rt.Outcome[Int, String] = sem.with_permits(2, () => {
    assert_eq(sem.available_permits(), 0)
    @rt.Outcome::Success(7)
  })
  assert_eq(sem_out, @rt.Outcome::Success(7))
  assert_eq(sem.available_permits(), 2)
  sem.resize(4)
  assert_eq(sem.available_permits(), 4)

  // 4. FiberHandle replaces previous task cleanly & FiberMap tracks keyed supervisors
  let first_cancelled : Ref[Bool] = { val: false }
  let fh : @async_rt.FiberHandle[Int, String] = @async_rt.FiberHandle::new()
  let fmap : @async_rt.FiberMap[Int, String] = @async_rt.FiberMap::new()
  @async.with_task_group(g => {
    ignore(
      fh.run(g, () => {
        match @async.handle_cancellation(() => @async.sleep(200)) {
          None => {
            first_cancelled.val = true
            @rt.Outcome::Interrupted(Superseded("replaced"))
          }
          Some(_) => @rt.Outcome::Success(1)
        }
      }),
    )
    @async.sleep(10)
    let second = fh.run(g, () => @rt.Outcome::Success(2))
    assert_eq(second.wait(), @rt.Outcome::Success(2))

    ignore(
      fmap.run(g, "cell-1", () => {
        @async.sleep(15)
        @rt.Outcome::Success(100)
      }),
    )
    assert_true(fmap.contains("cell-1"))
    assert_true(fmap.await_empty())
    assert_eq(fmap.size(), 0)
  })
  assert_true(first_cancelled.val)
}

///|
async test "P1-06 regression: closed AsyncScope rejects add_finalizer and executes add_finalizer_or_run immediately" {
  let scope = @async_rt.AsyncScope::new()
  ignore(scope.close_sequential(ExitSucceeded, 100))
  assert_true(scope.is_closed())
  // Deterministic rejection on closed AsyncScope
  assert_true(scope.add_finalizer("late-reject", _exit => Ok(())) is Err(_))
  // Immediate bounded execution via add_finalizer_or_run
  let ran : Ref[Bool] = { val: false }
  let res = scope.add_finalizer_or_run(
    "late-run",
    exit => {
      assert_eq(exit, ExitSucceeded)
      @async.sleep(5)
      ran.val = true
      Ok(())
    },
    cleanup_timeout_ms=100,
  )
  assert_true(ran.val)
  assert_true(res is Ok(_))
}
