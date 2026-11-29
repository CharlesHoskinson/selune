///|
/// Synchronous native host process executor (`ProcessService::real_host`) via safe
/// POSIX `fork`/`execvp`/`poll` C-FFI stub (zero shell invocation, zero `async` leak!).
/// Strictly native-target only; keeps `hoskinson/agentic_runtime` core 100% pure/portable.

///|
#borrow(argv_blob, cwd_blob, env_blob, stdout_buf, stderr_buf, out_meta)
extern "C" fn mbt_host_exec(
  argv_blob : Bytes,
  argv_len : Int,
  argc : Int,
  cwd_blob : Bytes,
  cwd_len : Int,
  env_blob : Bytes,
  env_len : Int,
  envc : Int,
  timeout_ms : Int64,
  stdout_buf : FixedArray[Byte],
  stdout_cap : Int,
  stderr_buf : FixedArray[Byte],
  stderr_cap : Int,
  out_meta : FixedArray[Int64],
) -> Int = "mbt_host_exec"

///|
extern "C" fn mbt_host_kill_pg(pgid : Int) -> Int = "mbt_host_kill_pg"

///|
extern "C" fn mbt_host_has_setsid() -> Int = "mbt_host_has_setsid"

///|
/// Returns true if `/usr/bin/setsid` is executable on this POSIX host so async
/// process runners can place spawned children into dedicated process groups.
pub fn has_setsid() -> Bool {
  mbt_host_has_setsid() != 0
}

///|
/// Terminate an entire child process group (`SIGTERM -> grace -> SIGKILL`).
/// Refuses invalid PGIDs (`<= 1`) and the caller's own process group.
pub fn kill_process_group(pgid : Int) -> Result[Unit, String] {
  if pgid <= 1 {
    return Err("invalid process group id: \{pgid}")
  }
  let rc = mbt_host_kill_pg(pgid)
  if rc == 0 {
    Ok(())
  } else {
    Err("refused or failed to terminate process group \{pgid} (rc=\{rc})")
  }
}

///|
/// Register process-group teardown (`SIGTERM -> grace -> SIGKILL`) as an
/// exit-aware finalizer on a `Scope`.
pub fn supervise_process_group(
  scope : @rt.Scope,
  resource_name : String,
  pgid : Int,
) -> Unit {
  scope.add_finalizer(resource_name, _exit => kill_process_group(pgid))
}

///|
/// Register process-group teardown on a `ResourceScope`.
pub fn supervise_process_group_in_resource_scope(
  scope : @rt.ResourceScope,
  resource_name : String,
  pgid : Int,
) -> Result[Int, String] {
  scope.acquire(resource_name, () => Ok(pgid), id => kill_process_group(id))
}

///|
fn encode_nul_separated(items : Array[String]) -> Bytes {
  let buf : Array[Byte] = []
  for item in items {
    let encoded = @utf8.encode(item)
    for b in encoded {
      buf.push(b)
    }
    buf.push(b'\x00')
  }
  Bytes::from_array(buf)
}

///|
fn encode_cstr(s : String) -> Bytes {
  let encoded = @utf8.encode(s)
  let buf : Array[Byte] = []
  for b in encoded {
    buf.push(b)
  }
  buf.push(b'\x00')
  Bytes::from_array(buf)
}

///|
fn decode_lossy_utf8(buf : FixedArray[Byte], len : Int) -> String {
  if len <= 0 {
    return ""
  }
  let arr : Array[Byte] = Array::make(len, b'\x00')
  for i in 0..<len {
    arr[i] = buf[i]
  }
  let bytes = Bytes::from_array(arr)
  @utf8.decode_lossy(bytes[:])
}

///|
/// Execute a `ProcessRequest` synchronously on the native Linux host.
pub fn exec_sync(
  req : @rt.ProcessRequest,
  max_output_bytes? : Int = 262144,
) -> @rt.Outcome[@rt.ProcessOutput, @rt.ProcessError] {
  let argv_items : Array[String] = [req.program]
  for a in req.args {
    argv_items.push(a)
  }
  let argv_blob = encode_nul_separated(argv_items)
  let (cwd_blob, cwd_len) = match req.cwd {
    Some(dir) => {
      let b = encode_cstr(dir)
      (b, b.length())
    }
    None => (Bytes::from_array([b'\x00']), 0)
  }
  let env_items : Array[String] = []
  req.env.each((k, v) => env_items.push("\{k}=\{v}"))
  let env_blob = if env_items.is_empty() {
    Bytes::from_array([b'\x00'])
  } else {
    encode_nul_separated(env_items)
  }
  let cap = if max_output_bytes <= 0 { 65536 } else { max_output_bytes }
  let stdout_buf : FixedArray[Byte] = FixedArray::make(cap, b'\x00')
  let stderr_buf : FixedArray[Byte] = FixedArray::make(cap, b'\x00')
  let meta : FixedArray[Int64] = FixedArray::make(5, 0L)
  let rc = mbt_host_exec(
    argv_blob,
    argv_blob.length(),
    argv_items.length(),
    cwd_blob,
    cwd_len,
    env_blob,
    env_blob.length(),
    env_items.length(),
    req.timeout_ms,
    stdout_buf,
    cap,
    stderr_buf,
    cap,
    meta,
  )
  if rc != 0 {
    return @rt.Outcome::Failure({
      message: "mbt_host_exec failed with internal code \{rc}",
      timed_out: false,
    })
  }
  let exit_code = meta[0].to_int()
  let timed_out = meta[1] != 0L
  let stdout_len = meta[2].to_int()
  let stderr_len = meta[3].to_int()
  let duration_ms = meta[4]
  if timed_out {
    return @rt.Outcome::Interrupted(TimedOut(req.timeout_ms))
  }
  @rt.Outcome::Success({
    exit_code,
    stdout: decode_lossy_utf8(stdout_buf, stdout_len),
    stderr: decode_lossy_utf8(stderr_buf, stderr_len),
    duration_ms,
  })
}

///|
/// Construct a real synchronous `ProcessService` backed by native POSIX `execvp`.
pub fn real_process_service() -> @rt.ProcessService {
  { exec: req => exec_sync(req) }
}
