///| Node.js FFI I/O helpers for JS target of `hoskinson/agentic_sarif/cmd`.

///|
extern "js" fn js_mkdir_p(path : String) -> Unit =
  #|(p) => { try { const fs = (typeof require === 'function' ? require('node:fs') : process.getBuiltinModule('node:fs')); if (p && p !== '.') fs.mkdirSync(p, { recursive: true }); } catch (_) {} }

///|
extern "js" fn js_read_stdin_if_piped() -> String =
  #|() => { try { if (process.stdin && process.stdin.isTTY) return ''; const fs = (typeof require === 'function' ? require('node:fs') : process.getBuiltinModule('node:fs')); return fs.readFileSync(0, 'utf8'); } catch (_) { return ''; } }

///|
extern "js" fn js_write_stdout(text : String) -> Unit =
  #|(s) => { process.stdout.write(s); }

///|
fn io_mkdir_p(path : String) -> Unit {
  js_mkdir_p(path)
}

///|
fn io_read_stdin_if_piped() -> String {
  js_read_stdin_if_piped()
}

///|
fn io_write_stdout(text : String, _utf8_bytes : Bytes) -> Unit {
  js_write_stdout(text)
}
