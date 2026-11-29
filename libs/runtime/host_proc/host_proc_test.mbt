///|
test "host_proc executes real native commands, measures duration_ms, and maps timeouts to Interrupted(TimedOut)" {
  let svc = @host_proc.real_process_service()
  let ok_res = (svc.exec)({
    program: "/bin/echo",
    args: ["hello-host-proc"],
    cwd: None,
    env: Map([]),
    timeout_ms: 5000L,
  })
  match ok_res {
    Success(po) => {
      assert_eq(po.exit_code, 0)
      assert_true(po.stdout.contains("hello-host-proc"))
      assert_true(po.duration_ms >= 0L)
    }
    _ => fail("expected echo to succeed")
  }
  let timed_res = (svc.exec)({
    program: "/bin/sleep",
    args: ["0.03"],
    cwd: None,
    env: Map([]),
    timeout_ms: 5000L,
  })
  match timed_res {
    Success(po) => {
      assert_eq(po.exit_code, 0)
      assert_true(po.duration_ms >= 15L)
    }
    _ => fail("expected short sleep to succeed with measured duration_ms")
  }
  let to_res = (svc.exec)({
    program: "/bin/sleep",
    args: ["5"],
    cwd: None,
    env: Map([]),
    timeout_ms: 50L,
  })
  match to_res {
    Interrupted(TimedOut(ms)) => assert_eq(ms, 50L)
    _ => fail("expected sleep to return Interrupted(TimedOut(50L))")
  }
}

///|
test "P1-06 regression: host_proc enforces deadline after child closes stdout/stderr pipes and kills process group" {
  let svc = @host_proc.real_process_service()
  // Child immediately closes stdout/stderr, spawns a sleeping grandchild, and sleeps 10s.
  // Before P1-06 fix, closed pipes exited poll loop and blocked in waitpid() for 10s!
  let res = (svc.exec)({
    program: "/bin/bash",
    args: ["-c", "exec 1>&- 2>&-; sleep 10 & sleep 10"],
    cwd: None,
    env: Map([]),
    timeout_ms: 80L,
  })
  match res {
    Interrupted(TimedOut(ms)) => assert_eq(ms, 80L)
    _ =>
      fail(
        "expected closed-pipe sleeping child to return Interrupted(TimedOut(80L))",
      )
  }
}

///|
test "host_proc process-group supervision guards invalid pgids and integrates with Scope" {
  assert_true(@host_proc.kill_process_group(0) is Err(_))
  assert_true(@host_proc.kill_process_group(1) is Err(_))
  let clock = @rt.ClockService::fake(0L)
  let token = @rt.CancelToken::new()
  // Registering a non-existent high PGID cleans up cleanly (ESRCH -> Ok(())) on scope close.
  let (out, cause) : (@rt.Outcome[Int, String], @rt.Cause[String]) = @rt.with_scope_sync(
    token,
    clock,
    100L,
    (scope, _tok) => {
      @host_proc.supervise_process_group(scope, "pg-dead", 999999)
      Success(7)
    },
  )
  assert_eq(out, Success(7))
  assert_eq(cause.all_cleanup_failures().length(), 0)
}
