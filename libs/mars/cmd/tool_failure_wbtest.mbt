///| Whitebox tests for truncated failing-tool diagnostics (`clip_tool_failure`).

///|
test "clip_tool_failure keeps short output unchanged" {
  let out = clip_tool_failure("lean", 1, "  error: bad\nmore  ", "/nonexistent")
  assert_eq(out, "error: bad\nmore")
  assert_eq(
    clip_tool_failure("lake", 3, " \n ", "/nonexistent"),
    "lake exited 3",
  )
  let exact = "x".repeat(tool_failure_tail_limit)
  assert_eq(clip_tool_failure("lean", 1, exact, "/nonexistent"), exact)
}

///|
test "clip_tool_failure writes complete long output and marks truncation" {
  let dir = match host_mkdtemp("mars-diag-test-") {
    Some(d) => d
    None => fail("mkdtemp failed")
  }
  let sb = StringBuilder()
  sb.write_string("stderr-head-marker\n")
  for i in 0..<2000 {
    sb.write_string("row " + i.to_string() + "\n")
  }
  sb.write_string("\nstdout-tail-marker")
  let full = sb.to_string()
  let trimmed_len = full.trim().length()
  let omitted = trimmed_len - tool_failure_tail_limit
  let msg = clip_tool_failure("/usr/bin/lean", 1, full, dir + "/diag")
  let digest = @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(full)))
  let path = host_realpath(dir + "/diag") +
    "/lean-" +
    digest[0:16].to_owned() +
    ".log"
  assert_true(msg.has_prefix("[mars: /usr/bin/lean output truncated: "))
  assert_true(msg.contains(omitted.to_string() + " leading characters omitted"))
  assert_true(msg.contains(" in " + path + " sha256 " + digest + "]"))
  assert_true(msg.has_suffix("stdout-tail-marker"))
  assert_false(msg.contains("stderr-head-marker"))
  let on_disk = @fs.read_file_to_bytes(path) catch {
    _ => fail("missing " + path)
  }
  assert_eq(on_disk, @utf8.encode(full))
  match sha256_file_hex(path) {
    Ok(h) => assert_eq(h, digest)
    Err(e) => fail(e)
  }
  host_rm_rf(dir)
}

///|
test "clip_tool_failure reports an unwritable diagnostics directory" {
  let full = "y".repeat(tool_failure_tail_limit + 7)
  let msg = clip_tool_failure("quint", 2, full, "/proc/mars-no-such-dir/diag")
  let digest = @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(full)))
  assert_true(
    msg.has_prefix(
      "[mars: quint output truncated: 7 leading characters omitted; complete output sha256 " +
      digest +
      " could not be written: ",
    ),
  )
  assert_true(msg.has_suffix("\n" + "y".repeat(tool_failure_tail_limit)))
}

///|
test "run_tool_strict writes complete failing output next to the ledger" {
  let dir = match host_mkdtemp("mars-diag-e2e-") {
    Some(d) => d
    None => fail("mkdtemp failed")
  }
  let saved = mars_ledger_dir_ref.val
  mars_ledger_dir_ref.val = dir
  let script = "i=0; while [ $i -lt 3000 ]; do echo err-row-$i >&2; i=$((i+1)); done; echo out-last-line; exit 3"
  let res = run_tool_strict(["sh", "-c", script], ".", [])
  mars_ledger_dir_ref.val = saved
  let msg = match res {
    Ok(_) => fail("expected failure")
    Err(e) => e
  }
  assert_true(msg.has_prefix("[mars: sh output truncated: "))
  assert_true(msg.has_suffix("out-last-line"))
  let diag = host_realpath(dir + "/mars-diagnostics") + "/sh-"
  assert_true(msg.contains(" in " + diag))
  let start = match msg.find(" in " + diag) {
    Some(i) => i + 4
    None => fail("no path")
  }
  let path_end = match msg.find(".log sha256 ") {
    Some(i) => i + 4
    None => fail("no digest")
  }
  let path = msg[start:path_end].to_owned()
  let digest = msg[path_end + 8:path_end + 72].to_owned()
  let full = @fs.read_file_to_string(path) catch {
    _ => fail("missing " + path)
  }
  assert_true(full.has_prefix("err-row-0\n"))
  assert_true(full.contains("err-row-2999\n\nout-last-line"))
  match sha256_file_hex(path) {
    Ok(h) => assert_eq(h, digest)
    Err(e) => fail(e)
  }
  host_rm_rf(dir)
}
