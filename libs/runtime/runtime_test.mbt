///|
test "outcome preserves first failure alongside cleanup failures" {
  let primary : @agentic_runtime.Outcome[Int, String] = Failure(
    "typecheck failed",
  )
  let cf : @agentic_runtime.CleanupFailure = {
    resource: "worktree-1",
    message: "unlink failed",
    timed_out: false,
  }
  let combined = primary.attach_cleanup_failures([cf])
  assert_eq(combined.primary_error(), Some("typecheck failed"))
  assert_true(combined.is_failure())
  assert_true(combined.has_cleanup_failures())
  assert_eq(combined.cleanup_failures().length(), 1)
  assert_eq(combined.cleanup_failures()[0].resource, "worktree-1")
}

///|
test "evidence status vocabulary never upgrades non-passing statuses" {
  assert_true(@agentic_runtime.EvidenceStatus::Proved.is_acceptable_terminal())
  assert_true(@agentic_runtime.EvidenceStatus::Passed.is_acceptable_terminal())
  let non_acceptable : Array[@agentic_runtime.EvidenceStatus] = [
    Failed,
    Disproved,
    Counterexample,
    Timeout,
    Unknown,
    Unsupported,
    Cancelled,
    ToolError,
  ]
  for st in non_acceptable {
    assert_false(st.is_acceptable_terminal())
    assert_eq(
      @agentic_runtime.EvidenceStatus::from_wire_string(st.as_wire_string()),
      Some(st),
    )
  }
  assert_eq(
    @agentic_runtime.EvidenceStatus::from_wire_string("proved"),
    Some(Proved),
  )
  assert_eq(
    @agentic_runtime.EvidenceStatus::from_wire_string("passed"),
    Some(Passed),
  )
  assert_eq(@agentic_runtime.EvidenceStatus::from_wire_string("bogus"), None)
}

///|
test "bracket_protected_sync runs cleanup even when cancelled and preserves first failure" {
  let clock = @agentic_runtime.ClockService::fake(100L)
  let token = @agentic_runtime.CancelToken::new()
  let cleanup_ran : Ref[Bool] = { val: false }
  let cleanup_was_shielded : Ref[Bool] = { val: false }
  let out : @agentic_runtime.Outcome[Int, String] = @agentic_runtime.bracket_protected_sync(
    "wt-42",
    token,
    clock,
    50L,
    () => Success("handle-42"),
    _h => {
      cleanup_ran.val = true
      cleanup_was_shielded.val = !token.is_effectively_cancelled()
      (clock.advance_ms)(10L)
      Err("worktree busy")
    },
    (_h, tok) => {
      tok.cancel(UserRequested("abort"))
      Failure("primary validation failure")
    },
  )
  assert_true(cleanup_ran.val)
  assert_true(cleanup_was_shielded.val)
  assert_eq(out.primary_error(), Some("primary validation failure"))
  assert_eq(out.cleanup_failures().length(), 1)
  assert_eq(out.cleanup_failures()[0].message, "worktree busy")
  assert_false(out.cleanup_failures()[0].timed_out)
}

///|
test "bracket_protected_sync flags cleanup exceeding duration bound" {
  let clock = @agentic_runtime.ClockService::fake(0L)
  let token = @agentic_runtime.CancelToken::new()
  let out : @agentic_runtime.Outcome[Int, String] = @agentic_runtime.bracket_protected_sync(
    "slow-lease",
    token,
    clock,
    25L,
    () => Success(1),
    _r => {
      (clock.advance_ms)(60L)
      Ok(())
    },
    (_r, _tok) => Failure("compile error"),
  )
  assert_eq(out.primary_error(), Some("compile error"))
  assert_eq(out.cleanup_failures().length(), 1)
  assert_true(out.cleanup_failures()[0].timed_out)
}

///|
test "resource scope closes in LIFO order and keeps all cleanup failures" {
  let clock = @agentic_runtime.ClockService::fake(0L)
  let token = @agentic_runtime.CancelToken::new()
  let scope = @agentic_runtime.ResourceScope::new()
  let order : Array[String] = []
  let r1 : Result[String, String] = scope.acquire(
    "first",
    () => Ok("r1"),
    _ => {
      order.push("first")
      Err("first-err")
    },
  )
  let r2 : Result[String, String] = scope.acquire(
    "second",
    () => Ok("r2"),
    _ => {
      order.push("second")
      Err("second-err")
    },
  )
  assert_true(r1 is Ok(_))
  assert_true(r2 is Ok(_))
  let failures = scope.close_protected(token, clock, 100L)
  assert_eq(order, ["second", "first"])
  assert_eq(failures.length(), 2)
  assert_eq(failures[0].resource, "second")
  assert_eq(failures[1].resource, "first")
}

///|
test "run_fail_fast_sync explicitly cancels siblings on returned Failure value" {
  let token = @agentic_runtime.CancelToken::new()
  let sibling_ran : Ref[Bool] = { val: false }
  let out : @agentic_runtime.Outcome[Array[Int], String] = @agentic_runtime.run_fail_fast_sync(
    [
      ("task-1", _tok => Success(10)),
      ("task-2", _tok => Failure("domain err")),
      (
        "task-3",
        _tok => {
          sibling_ran.val = true
          Success(30)
        },
      ),
    ],
    token,
  )
  assert_false(sibling_ran.val)
  assert_true(token.is_cancelled())
  assert_eq(token.reason(), Some(SiblingFailed("task-2")))
  assert_eq(out.primary_error(), Some("domain err"))
}

///|
test "deterministic ValidationServices swaps all 7 services with zero syscalls" {
  let init_digests : Map[String, String] = Map([])
  init_digests["def:auth/fn/verify"] = "if:sha256:v1"
  let services = @agentic_runtime.ValidationServices::deterministic_mock(
    "rev:0", init_digests, "tc:sha256:test",
  )
  assert_eq((services.store.head_revision)(), "rev:0")
  assert_eq(
    (services.store.digest_at)("rev:0", "def:auth/fn/verify"),
    Some("if:sha256:v1"),
  )
  let wt = match (services.store.create_worktree)("c1", "rev:0") {
    Ok(h) => h
    Err(_) => abort("unexpected error")
  }
  let check = (services.compiler.check_whole_program)(wt, ["c1"], "cl:sha256:c1")
  assert_eq(check.status, Passed)
  let updated : Map[String, String] = Map([])
  updated["def:auth/fn/verify"] = "if:sha256:v2"
  assert_true(
    (services.store.publish_atomic)("rev:0", "rev:1", ["c1"], updated) is Ok(_),
  )
  assert_true(
    (services.store.publish_atomic)("rev:0", "rev:2", ["c2"], updated) is Err(_),
  )
  assert_eq((services.store.accepted_history)(), ["rev:0", "rev:1"])
  (services.clock.advance_ms)(250L)
  assert_eq((services.clock.now_ms)(), 1250L)
  services.record_trace("queue", "publish", Some("c1"), "landed rev:1")
  assert_eq((services.trace.events)().length(), 1)
  assert_eq((services.trace.events)()[0].timestamp_ms, 1250L)
}

///|
test "flat Cause[E] preserves all failures, defects, interrupts, and cleanup errors without overwrite" {
  let c1 : @agentic_runtime.Cause[String] = @agentic_runtime.Cause::fail(
    "first-err",
  )
  let c2 : @agentic_runtime.Cause[String] = @agentic_runtime.Cause::cleanup({
    resource: "wt-1",
    message: "cleanup-1 failed",
    timed_out: false,
  })
  let c3 : @agentic_runtime.Cause[String] = @agentic_runtime.Cause::cleanup({
    resource: "lease-1",
    message: "cleanup-2 timed out",
    timed_out: true,
  })
  let merged = c1.combine(c2).combine(c3)
  assert_eq(merged.first_failure(), Some("first-err"))
  assert_eq(merged.all_failures(), ["first-err"])
  assert_eq(merged.all_cleanup_failures().length(), 2)
  let out : @agentic_runtime.Outcome[Int, String] = @agentic_runtime.Outcome::from_cause(
    merged,
  )
  assert_eq(out.primary_error(), Some("first-err"))
  assert_eq(out.cleanup_failures().length(), 2)
  assert_eq(out.to_cause(), merged)
}

///|
test "with_scope_sync passes ExitStatus to LIFO finalizers and collects all failures" {
  let clock = @agentic_runtime.ClockService::fake(0L)
  let token = @agentic_runtime.CancelToken::new()
  let seen_exits : Array[(String, @agentic_runtime.ExitStatus)] = []
  let (out, cause) : (
    @agentic_runtime.Outcome[Int, String],
    @agentic_runtime.Cause[String],
  ) = @agentic_runtime.with_scope_sync(token, clock, 50L, (scope, _tok) => {
    scope.add_finalizer("res-1", exit => {
      seen_exits.push(("res-1", exit))
      Err("res-1 release failed")
    })
    scope.add_finalizer("res-2", exit => {
      seen_exits.push(("res-2", exit))
      (clock.advance_ms)(100L)
      Ok(())
    })
    Failure("body-err")
  })
  assert_eq(seen_exits.length(), 2)
  assert_eq(seen_exits[0].0, "res-2")
  assert_eq(seen_exits[1].0, "res-1")
  assert_true(seen_exits[0].1 is ExitFailed(_))
  assert_eq(out.primary_error(), Some("body-err"))
  assert_eq(out.cleanup_failures().length(), 2)
  assert_true(out.cleanup_failures()[0].timed_out)
  assert_true(out.cleanup_failures()[1].timed_out)
  assert_true(out.cleanup_failures()[1].message.contains("res-1 release failed"))
  assert_eq(cause.all_failures(), ["body-err"])
  assert_eq(cause.all_cleanup_failures().length(), 2)
}

///|
test "TestClock fires waiters in exact (wake_at_ms, waiter_id) deterministic order" {
  let tc = @agentic_runtime.TestClock::new(start_ms=100L)
  let log : Array[(String, Int64)] = []
  let _w1 = tc.schedule_after(50L, () => log.push(("w1@150", tc.now_ms())))
  let w2 = tc.schedule_after(20L, () => log.push(("w2@120-cancel", tc.now_ms())))
  let _w3 = tc.schedule_after(50L, () => log.push(("w3@150", tc.now_ms())))
  let _w4 = tc.schedule_after(10L, () => {
    log.push(("w4@110", tc.now_ms()))
    ignore(tc.schedule_after(15L, () => log.push(("w5@125", tc.now_ms()))))
  })
  assert_true(tc.cancel_waiter(w2))
  let fired = tc.adjust(100L)
  assert_eq(fired, 4)
  assert_eq(tc.now_ms(), 200L)
  assert_eq(
    log,
    [("w4@110", 110L), ("w5@125", 125L), ("w1@150", 150L), ("w3@150", 150L)],
  )
}

///|
test "Schedule algebra composes recurs, exponential, jittered, union, intersect, and_then deterministically" {
  let fast = @agentic_runtime.Schedule::spaced(10L).intersect(
    @agentic_runtime.Schedule::recurs(2),
  )
  let backoff = @agentic_runtime.Schedule::exponential(50L, 2.0, 150L).intersect(
    @agentic_runtime.Schedule::recurs(3),
  )
  let plan = fast.and_then(backoff)
  assert_eq(plan.delay_for(0), Some(10L))
  assert_eq(plan.delay_for(1), Some(10L))
  assert_eq(plan.delay_for(2), Some(50L))
  assert_eq(plan.delay_for(3), Some(100L))
  assert_eq(plan.delay_for(4), Some(150L))
  assert_eq(plan.delay_for(5), None)
  let jit = @agentic_runtime.Schedule::spaced(100L).jittered(0.5)
  assert_eq(jit.delay_for(0, rng_unit=0.0), Some(50L))
  assert_eq(jit.delay_for(0, rng_unit=1.0), Some(100L))
}

///|
test "TxRef optimistic STM commits atomically and rolls back on abort or version conflict" {
  let a = @agentic_runtime.TxRef::new(10)
  let b = @agentic_runtime.TxRef::new(20)
  let ok_res = @agentic_runtime.run_tx(tx => {
    let va = tx.get(a)
    let vb = tx.get(b)
    tx.set(a, va - 5)
    tx.set(b, vb + 5)
    va + vb
  })
  assert_eq(ok_res, TxCommitted(30))
  assert_eq(a.unsafe_get(), 5)
  assert_eq(b.unsafe_get(), 25)
  assert_eq(a.version(), 1UL)
  assert_eq(b.version(), 1UL)

  // Abort leaves both TxRefs completely untouched
  let abort_res = @agentic_runtime.run_tx(tx => {
    tx.set(a, 999)
    tx.abort_tx()
    0
  })
  assert_eq(abort_res, TxAborted)
  assert_eq(a.unsafe_get(), 5)

  // Concurrent isolated writer bumping `a` during tx triggers TxConflict with zero partial writes!
  let conflict_res = @agentic_runtime.run_tx(tx => {
    let _va = tx.get(a)
    tx.set(b, 777)
    // Simulate concurrent external writer bumping `a` before outer tx commits
    ignore(@agentic_runtime.run_tx_isolated(other => other.set(a, 42)))
    1
  })
  assert_eq(conflict_res, TxConflict)
  assert_eq(a.unsafe_get(), 42)
  assert_eq(b.unsafe_get(), 25) // b was NOT corrupted!
}

///|
test "Pool bounds capacity, reuses healthy resources, and destroys unhealthy ones" {
  let created : Ref[Int] = { val: 0 }
  let destroyed : Array[String] = []
  let pool : @agentic_runtime.Pool[String] = @agentic_runtime.Pool::new(
    2,
    () => {
      created.val = created.val + 1
      Ok("wt-pool-\{created.val}")
    },
    item => destroyed.push(item),
  )
  let r1 = match pool.acquire() {
    Ok(v) => v
    Err(_) => abort("unexpected")
  }
  let r2 = match pool.acquire() {
    Ok(v) => v
    Err(_) => abort("unexpected")
  }
  assert_true(pool.acquire() is Err(_)) // bounded at capacity=2
  pool.release(r1, healthy=true)
  let r3 = match pool.acquire() {
    Ok(v) => v
    Err(_) => abort("unexpected")
  }
  assert_eq(r3, r1) // reused healthy worktree!
  pool.release(r2, healthy=false)
  assert_eq(destroyed, [r2])
  pool.release(r3, healthy=true)
  assert_eq(pool.drain_idle(), 1)
  assert_eq(pool.stats(), (0, 0, 0))
}

///|
test "P1-05 regression: TxRef staged writes are immediately visible to reads inside the same transaction" {
  // Exact C12 repro: init to 1, stage 2, read in same tx -> must return TxCommitted(2)!
  let r = @agentic_runtime.TxRef::new(1)
  let repro = @agentic_runtime.run_tx(tx => {
    tx.set(r, 2)
    tx.get(r)
  })
  assert_eq(repro, TxCommitted(2))
  assert_eq(r.unsafe_get(), 2)
  assert_eq(r.version(), 1UL)

  // Multiple reads and writes to the same ref & across two refs inside one tx
  let other = @agentic_runtime.TxRef::new("init")
  let multi = @agentic_runtime.run_tx(tx => {
    let v0 = tx.get(r)
    tx.set(r, v0 + 10)
    let v1 = tx.get(r)
    tx.set(r, v1 * 3)
    let v2 = tx.get(r)
    tx.set(other, "step1")
    let s1 = tx.get(other)
    tx.set(other, "\{s1}->step2")
    (v0, v1, v2, tx.get(other))
  })
  assert_eq(multi, TxCommitted((2, 12, 36, "step1->step2")))
  assert_eq(r.unsafe_get(), 36)
  assert_eq(r.version(), 2UL) // incremented ONCE per atomic tx commit!
  assert_eq(other.unsafe_get(), "step1->step2")

  // Aborting after staging multiple writes leaves backing state & future tx reads clean
  let seen_before_abort : Ref[Int] = { val: 0 }
  let ab = @agentic_runtime.run_tx(tx => {
    tx.set(r, 999)
    seen_before_abort.val = tx.get(r)
    tx.abort_tx()
    tx.get(r)
  })
  assert_eq(seen_before_abort.val, 999)
  assert_eq(ab, TxAborted)
  assert_eq(r.unsafe_get(), 36)
  assert_eq(@agentic_runtime.run_tx(tx => tx.get(r)), TxCommitted(36))
}

///|
test "P1-06 regression: closed Scope rejects try_acquire_release and immediately releases late finalizers" {
  let clock = @agentic_runtime.ClockService::fake(0L)
  let token = @agentic_runtime.CancelToken::new()
  let scope = @agentic_runtime.Scope::new()
  assert_false(scope.is_closed())
  ignore(scope.close_sequential(ExitSucceeded, token, clock, 50L))
  assert_true(scope.is_closed())

  // try_acquire_release MUST NOT run acquire_fn on a closed scope!
  let acquired_after_close : Ref[Bool] = { val: false }
  let res : @agentic_runtime.Outcome[String, String] = scope.try_acquire_release(
    "late-res",
    () => {
      acquired_after_close.val = true
      Ok("leaked")
    },
    (_r, _exit) => Ok(()),
  )
  assert_false(acquired_after_close.val)
  assert_true(res.is_interrupted())

  // Late add_finalizer runs IMMEDIATELY rather than silently leaking!
  let late_ran : Ref[Bool] = { val: false }
  let late_exit : Ref[@agentic_runtime.ExitStatus?] = { val: None }
  scope.add_finalizer("late-fin", exit => {
    late_exit.val = Some(exit)
    late_ran.val = true
    Ok(())
  })
  assert_true(late_ran.val)
  assert_eq(late_exit.val, Some(ExitSucceeded))

  // Late add_finalizer_checked runs immediately AND returns Err so caller knows scope was closed
  let late_checked_ran : Ref[Bool] = { val: false }
  assert_true(
    scope.add_finalizer_checked("late-checked", _exit => {
      late_checked_ran.val = true
      Ok(())
    })
    is Err(_),
  )
  assert_true(late_checked_ran.val)
}

///|
test "Gap 35 & G9: InterruptedWithCleanup preserves both CancelReason and cleanup failures" {
  let clock = @agentic_runtime.ClockService::fake(0L)
  let token = @agentic_runtime.CancelToken::new()
  let (out, cause) : (
    @agentic_runtime.Outcome[Int, String],
    @agentic_runtime.Cause[String],
  ) = @agentic_runtime.bracket_protected_sync_with_cause(
    "worktree-int",
    token,
    clock,
    25L,
    () => Success("wt-handle"),
    _h => {
      (clock.advance_ms)(40L)
      Err("worktree remove failed: busy")
    },
    (_h, tok) => {
      tok.cancel(Superseded("cand-2"))
      Interrupted(Superseded("cand-2"))
    },
  )
  assert_true(out.is_interrupted())
  assert_eq(out.cancel_reason(), Some(Superseded("cand-2")))
  assert_true(out.has_cleanup_failures())
  assert_eq(out.cleanup_failures().length(), 1)
  assert_eq(out.cleanup_failures()[0].resource, "worktree-int")
  assert_true(out.cleanup_failures()[0].timed_out)
  assert_eq(cause.all_interrupts(), [Superseded("cand-2")])
  assert_eq(cause.all_cleanup_failures().length(), 1)
  // Round-trip via Cause <-> Outcome keeps BOTH interrupt reason and cleanup failure!
  let rt_out : @agentic_runtime.Outcome[Int, String] = @agentic_runtime.Outcome::from_cause(
    cause,
  )
  assert_eq(rt_out, out)
  assert_eq(rt_out.to_cause(), cause)
}

///|
test "Gap 33: nested run_tx composes cleanly, run_tx_with_retry/scheduled retries conflicts and TxRetry, TxQueue & TxSemaphore" {
  // 1. Nested run_tx composes as savepoint without conflicting the outer transaction!
  let x = @agentic_runtime.TxRef::new(10)
  let y = @agentic_runtime.TxRef::new(20)
  let nested_ok = @agentic_runtime.run_tx(outer => {
    outer.set(x, 100)
    // Inner tx sees outer's staged write (100) and merges cleanly on commit.
    let inner1 = @agentic_runtime.run_tx(inner => {
      let seen_x = inner.get(x)
      inner.set(x, seen_x + 5)
      inner.set(y, 200)
      seen_x
    })
    let mid_x = outer.get(x)
    let mid_y = outer.get(y)
    // Aborting a second nested savepoint rolls back ONLY inner writes; outer stays intact!
    let inner2 = @agentic_runtime.run_tx(inner => {
      inner.set(x, 9999)
      inner.abort_tx()
      0
    })
    (inner1, mid_x, mid_y, inner2, outer.get(x), outer.get(y))
  })
  assert_eq(
    nested_ok,
    TxCommitted((TxCommitted(100), 105, 200, TxAborted, 105, 200)),
  )
  assert_eq(x.unsafe_get(), 105)
  assert_eq(y.unsafe_get(), 200)
  assert_eq(x.version(), 1UL)
  assert_eq(y.version(), 1UL)

  // 2. run_tx_with_retry automatically retries TxConflict and TxRetry until committed!
  let counter = @agentic_runtime.TxRef::new(0)
  let attempts : Ref[Int] = { val: 0 }
  let retried = @agentic_runtime.run_tx_with_retry(4, tx => {
    attempts.val = attempts.val + 1
    let v = tx.get(counter)
    if attempts.val == 1 {
      // Simulate concurrent external writer causing conflict on attempt 1
      ignore(@agentic_runtime.run_tx_isolated(ext => ext.set(counter, 1)))
    }
    tx.set(counter, v + 10)
    v + 10
  })
  assert_eq(retried, TxCommitted(11))
  assert_eq(attempts.val, 2)
  assert_eq(counter.unsafe_get(), 11)

  // 3. TxQueue + TxSemaphore + run_tx_retry_scheduled with Schedule + ClockService
  let tq : @agentic_runtime.TxQueue[String] = @agentic_runtime.TxQueue::new(2)
  let tsem = @agentic_runtime.TxSemaphore::new(2)
  let clock = @agentic_runtime.ClockService::fake(100L)
  let sched = @agentic_runtime.Schedule::spaced(25L).intersect(
    @agentic_runtime.Schedule::recurs(3),
  )
  let scheduled_res = @agentic_runtime.run_tx_retry_scheduled(
    sched,
    clock,
    tx => {
      let item = tq.take(tx)
      let ok_sem = tsem.acquire(tx, 2)
      match (item, ok_sem) {
        (Some(v), true) => v
        _ => ""
      }
    },
    on_retry=(attempt, _delay) =>
      if attempt == 1 {
        // External producer populates queue before attempt 2!
        ignore(@agentic_runtime.run_tx_isolated(etx => tq.offer(etx, "job-1")))
      },
  )
  assert_eq(scheduled_res, TxCommitted("job-1"))
  assert_eq((clock.now_ms)(), 150L) // two 25ms backoff retries
  assert_eq(
    @agentic_runtime.run_tx(tx => (tq.len(tx), tsem.available(tx))),
    TxCommitted((0, 0)),
  )
}

///|
test "Gap 34: CancelToken parent-child propagation shields cleanup and ResourceScope enforces cumulative deadline" {
  let root = @agentic_runtime.CancelToken::new()
  let child = root.child()
  assert_false(child.is_cancelled())
  root.cancel(Shutdown("drain"))
  assert_true(child.is_cancelled())
  assert_eq(child.reason(), Some(Shutdown("drain")))
  // Cleanup on child token stays shielded even though parent is cancelled!
  let shielded_seen = child.protect_from_cancel(() => {
    !child.is_effectively_cancelled()
  })
  assert_true(shielded_seen)
  assert_true(child.is_effectively_cancelled())

  // Cumulative deadline check in ResourceScope::close_protected flags second entry
  let clock = @agentic_runtime.ClockService::fake(0L)
  let scope = @agentic_runtime.ResourceScope::new()
  let r1 : Result[Int, String] = scope.acquire("first", () => Ok(1), _ => {
    (clock.advance_ms)(5L)
    Ok(())
  })
  let r2 : Result[Int, String] = scope.acquire("second", () => Ok(2), _ => {
    (clock.advance_ms)(60L)
    Ok(())
  })
  assert_true(r1 is Ok(_))
  assert_true(r2 is Ok(_))
  let cfs = scope.close_protected(child, clock, 30L)
  assert_eq(cfs.length(), 2)
  assert_eq(cfs[0].resource, "second")
  assert_true(cfs[0].timed_out)
  assert_eq(cfs[1].resource, "first")
  assert_true(cfs[1].timed_out)
}
