///|
test "host_proc executes real native commands and enforces timeouts safely" {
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
    }
    _ => fail("expected echo to succeed")
  }
  let to_res = (svc.exec)({
    program: "/bin/sleep",
    args: ["5"],
    cwd: None,
    env: Map([]),
    timeout_ms: 50L,
  })
  match to_res {
    Failure(pe) => assert_true(pe.timed_out)
    _ => fail("expected sleep to time out")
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
    Failure(pe) => assert_true(pe.timed_out)
    _ => fail("expected closed-pipe sleeping child to hit enforced deadline")
  }
}
