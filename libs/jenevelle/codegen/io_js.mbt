///|
/// JS (Node.js) filesystem adapter for `libs/jenevelle/codegen` parity tests and atomic disk emission.
/// Signatures match `io_other.mbt` strictly for identical per-target `.mbti`.

///|
let staging_seq : Ref[Int] = Ref(0)

///|
extern "js" fn js_staging_entropy() -> String =
  #|() => { const pid = (typeof process !== "undefined" && typeof process.pid === "number") ? String(process.pid) : "0"; try { const c = typeof process !== "undefined" && typeof process.getBuiltinModule === "function" ? process.getBuiltinModule("node:crypto") : null; if (c && typeof c.randomBytes === "function") return pid + "-" + c.randomBytes(6).toString("hex"); } catch (_) {} return pid + "-" + Math.floor(Math.random() * 0xffffffff).toString(16).padStart(8, "0"); }

///|
extern "js" fn js_read_text_file(path : String) -> String =
  #|(p) => { try { const fs = typeof process !== "undefined" && typeof process.getBuiltinModule === "function" ? process.getBuiltinModule("node:fs") : null; if (!fs) return "E:node:fs unavailable"; return "F:" + fs.readFileSync(p, "utf8"); } catch (e) { if (e && e.code === "ENOENT") return "N"; return "E:" + (e && e.message ? String(e.message) : "readFileSync failed"); } }

///|
extern "js" fn js_write_text_file_err(path : String, content : String) -> String =
  #|(p, c) => { try { const fs = typeof process !== "undefined" && typeof process.getBuiltinModule === "function" ? process.getBuiltinModule("node:fs") : null; if (!fs) return "node:fs unavailable"; fs.writeFileSync(p, c, "utf8"); return ""; } catch (e) { return e && e.message ? String(e.message) : "writeFileSync failed"; } }

///|
extern "js" fn js_remove_text_file_err(path : String) -> String =
  #|(p) => { try { const fs = typeof process !== "undefined" && typeof process.getBuiltinModule === "function" ? process.getBuiltinModule("node:fs") : null; if (!fs) return "node:fs unavailable"; fs.unlinkSync(p); return ""; } catch (e) { if (e && e.code === "ENOENT") return ""; return e && e.message ? String(e.message) : "unlinkSync failed"; } }

///|
extern "js" fn js_rename_text_file_err(from : String, to : String) -> String =
  #|(a, b) => { try { const fs = typeof process !== "undefined" && typeof process.getBuiltinModule === "function" ? process.getBuiltinModule("node:fs") : null; if (!fs) return "node:fs unavailable"; fs.renameSync(a, b); return ""; } catch (e) { return e && e.message ? String(e.message) : "renameSync failed"; } }

///|
extern "js" fn js_acquire_publish_lock_err(path : String, token : String) -> String =
  #|(p, tok) => { try { const fs = typeof process !== "undefined" && typeof process.getBuiltinModule === "function" ? process.getBuiltinModule("node:fs") : null; if (!fs) return "node:fs unavailable"; const maxAttempts = 25; const waitBuf = (typeof SharedArrayBuffer === "function" && typeof Atomics === "object") ? new Int32Array(new SharedArrayBuffer(4)) : null; for (let attempt = 0; attempt < maxAttempts; attempt++) { try { const fd = fs.openSync(p, "wx"); try { fs.writeFileSync(fd, tok, "utf8"); } finally { fs.closeSync(fd); } return ""; } catch (e) { if (e && e.code === "EEXIST") { if (attempt + 1 < maxAttempts) { if (waitBuf) { try { Atomics.wait(waitBuf, 0, 0, 10); } catch (_) {} } else { const until = Date.now() + 10; while (Date.now() < until) {} } continue; } return "publish lock contended: " + p; } return e && e.message ? String(e.message) : "openSync publish lock failed"; } } return "publish lock contended: " + p; } catch (e) { return e && e.message ? String(e.message) : "acquire_publish_lock failed"; } }

///|
extern "js" fn js_release_publish_lock_err(path : String, token : String) -> String =
  #|(p, tok) => { try { const fs = typeof process !== "undefined" && typeof process.getBuiltinModule === "function" ? process.getBuiltinModule("node:fs") : null; if (!fs) return "node:fs unavailable"; try { const cur = fs.readFileSync(p, "utf8"); if (cur !== tok) return "publish lock ownership mismatch"; } catch (e) { if (e && e.code === "ENOENT") return ""; return e && e.message ? String(e.message) : "read publish lock failed"; } fs.unlinkSync(p); return ""; } catch (e) { if (e && e.code === "ENOENT") return ""; return e && e.message ? String(e.message) : "unlink publish lock failed"; } }

///|
extern "js" fn js_run_with_cleanup(body : () -> Unit, cleanup : () -> Unit) -> Unit =
  #|(body, cleanup) => { try { body(); } finally { cleanup(); } }

///|
extern "js" fn js_disk_io_supported() -> Bool =
  #|() => typeof process !== "undefined" && typeof process.getBuiltinModule === "function" && !!process.getBuiltinModule("node:fs")

///|
extern "js" fn js_exit_process(code : Int) -> Unit =
  #|(c) => { if (typeof process !== "undefined" && typeof process.exit === "function") process.exit(c); }

///|
pub fn disk_io_supported() -> Bool {
  js_disk_io_supported()
}

///|
pub fn staging_nonce() -> String {
  staging_seq.val += 1
  js_staging_entropy() + "-" + staging_seq.val.to_string()
}

///|
pub fn read_text_file(path : String) -> Result[String?, IoError] {
  let raw = js_read_text_file(path)
  if raw == "N" {
    return Ok(None)
  }
  match raw.strip_prefix("F:") {
    Some(view) => Ok(Some(view.to_owned()))
    None =>
      match raw.strip_prefix("E:") {
        Some(msg) => Err({ path, message: msg.to_owned() })
        None => Err({ path, message: "unexpected read response" })
      }
  }
}

///|
pub fn write_text_file(path : String, content : String) -> Result[Unit, IoError] {
  let err = js_write_text_file_err(path, content)
  if err.is_empty() {
    Ok(())
  } else {
    Err({ path, message: err })
  }
}

///|
pub fn remove_text_file(path : String) -> Result[Unit, IoError] {
  let err = js_remove_text_file_err(path)
  if err.is_empty() {
    Ok(())
  } else {
    Err({ path, message: err })
  }
}

///|
pub fn rename_text_file(from : String, to : String) -> Result[Unit, IoError] {
  let err = js_rename_text_file_err(from, to)
  if err.is_empty() {
    Ok(())
  } else {
    Err({ path: to, message: err })
  }
}

///|
pub fn acquire_publish_lock(path : String) -> Result[String, IoError] {
  let token = staging_nonce()
  let err = js_acquire_publish_lock_err(path, token)
  if err.is_empty() {
    Ok(token)
  } else {
    Err({ path, message: err })
  }
}

///|
pub fn release_publish_lock(path : String, token : String) -> Result[Unit, IoError] {
  let err = js_release_publish_lock_err(path, token)
  if err.is_empty() {
    Ok(())
  } else {
    Err({ path, message: err })
  }
}

///|
pub fn run_with_cleanup(body : () -> Unit, cleanup : () -> Unit) -> Unit {
  js_run_with_cleanup(body, cleanup)
}

///|
pub fn exit_process(code : Int) -> Unit {
  if code != 0 {
    js_exit_process(code)
    abort("exit(" + code.to_string() + ")")
  }
}
