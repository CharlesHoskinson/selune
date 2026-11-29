///|
/// Pure MoonBit 1.0 RC1 (`--target js`) entrypoint for the SelûneCraft v2
/// GPU Agent-Player CLI.
///
/// Minimal `extern "js"` bindings wrap Node built-ins (`node:http`,
/// `node:child_process`, `node:fs`, `node:path`, `node:crypto`, `node:os`) and
/// owned browser/CDP lifecycle; all CLI parsing, validation, bearer auth,
/// HTTP/CDP command building, daemon routing, error event parsing, smooth
/// look/move planning, and JSON telemetry formatting execute in pure MoonBit
/// (`protocol.mbt`).

///|
extern "js" fn js_argv() -> FixedArray[String] =
  #| () => process.argv.slice(2)

///|
extern "js" fn js_script_path() -> String =
  #| () => process.argv[1] || ""

///|
extern "js" fn js_cwd() -> String =
  #| () => process.cwd()

///|
extern "js" fn js_env(name : String) -> String =
  #| (name) => process.env[name] || ""

///|
extern "js" fn js_exit(code : Int32) -> Unit =
  #| (code) => { process.exit(code); }

///|
extern "js" fn js_eprintln(msg : String) -> Unit =
  #| (msg) => { process.stderr.write(String(msg) + "\n"); }

///|
extern "js" fn js_now_ms() -> Double =
  #| () => Date.now()

///|
extern "js" fn js_set_timeout(ms : Int32, cb : () -> Unit) -> Unit =
  #| (ms, cb) => { setTimeout(() => cb(), ms); }

///|
extern "js" fn js_random_hex_token() -> String =
  #| () => process.getBuiltinModule("node:crypto").randomBytes(32).toString("hex")

///|
extern "js" fn js_path_dirname(p : String) -> String =
  #| (p) => process.getBuiltinModule("node:path").dirname(p || "")

///|
extern "js" fn js_fs_exists(file_path : String) -> Bool =
  #| (p) => {
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   try { return fs.existsSync(p); } catch { return false; }
  #| }

///|
extern "js" fn js_is_regular_file_nofollow(file_path : String) -> Bool =
  #| (p) => {
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   const path = process.getBuiltinModule("node:path");
  #|   try {
  #|     if (!p || p.includes("\0")) return false;
  #|     const resolved = path.resolve(p);
  #|     const parts = resolved.split(path.sep).filter(Boolean);
  #|     let cur = path.parse(resolved).root;
  #|     for (const seg of parts) {
  #|       cur = path.join(cur, seg);
  #|       const lst = fs.lstatSync(cur);
  #|       if (lst.isSymbolicLink()) return false;
  #|     }
  #|     return fs.lstatSync(cur).isFile();
  #|   } catch {
  #|     return false;
  #|   }
  #| }

///|
extern "js" fn js_fs_file_size(file_path : String) -> Int32 =
  #| (p) => {
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   try { return fs.statSync(p).size; } catch { return -1; }
  #| }

///|
extern "js" fn js_fs_mkdir_parent(file_path : String) -> Unit =
  #| (p) => {
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   const i = p.lastIndexOf("/");
  #|   if (i > 0) { try { fs.mkdirSync(p.slice(0, i), { recursive: true }); } catch {} }
  #| }

///|
/// Write base64 PNG bytes locally on the CLI side with strict non-symlink checks
/// on every path segment and `O_NOFOLLOW` open (returns written byte count, or -1 on error/symlink).
extern "js" fn js_fs_write_base64_nofollow(
  file_path : String,
  b64 : String,
) -> Int32 =
  #| (p, b64) => {
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   const path = process.getBuiltinModule("node:path");
  #|   try {
  #|     if (!p || p.includes("\0")) return -1;
  #|     const target = path.resolve(p);
  #|     const parsed = path.parse(target);
  #|     const parts = target.slice(parsed.root.length).split(path.sep).filter(Boolean);
  #|     if (parts.length === 0) return -1;
  #|     let cur = parsed.root;
  #|     for (let i = 0; i < parts.length - 1; i++) {
  #|       cur = path.join(cur, parts[i]);
  #|       try {
  #|         const lst = fs.lstatSync(cur);
  #|         if (lst.isSymbolicLink() || !lst.isDirectory()) return -1;
  #|       } catch (e) {
  #|         if (e && e.code === "ENOENT") {
  #|           fs.mkdirSync(cur, { mode: 0o755 });
  #|         } else {
  #|           return -1;
  #|         }
  #|       }
  #|     }
  #|     const finalPath = path.join(cur, parts[parts.length - 1]);
  #|     try {
  #|       const lst = fs.lstatSync(finalPath);
  #|       if (lst.isSymbolicLink() || lst.isDirectory()) return -1;
  #|     } catch (e) {
  #|       if (!e || e.code !== "ENOENT") return -1;
  #|     }
  #|     const buf = Buffer.from(b64, "base64");
  #|     const flags = fs.constants.O_WRONLY | fs.constants.O_CREAT | fs.constants.O_TRUNC | (fs.constants.O_NOFOLLOW || 0);
  #|     const fd = fs.openSync(finalPath, flags, 0o644);
  #|     try {
  #|       const st = fs.fstatSync(fd);
  #|       if (!st.isFile()) return -1;
  #|       fs.writeFileSync(fd, buf);
  #|     } finally {
  #|       fs.closeSync(fd);
  #|     }
  #|     return buf.length;
  #|   } catch {
  #|     return -1;
  #|   }
  #| }

///|
/// Write the per-run bearer token alongside port state in a private 0700 dir with mode 0600 (O_NOFOLLOW).
extern "js" fn js_write_port_token(port : Int32, token : String) -> String =
  #| (port, token) => {
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   const path = process.getBuiltinModule("node:path");
  #|   const os = process.getBuiltinModule("node:os");
  #|   try {
  #|     const uid = typeof process.getuid === "function" ? process.getuid() : 0;
  #|     const base = process.env.XDG_RUNTIME_DIR || os.tmpdir();
  #|     const dir = path.join(base, `selunecraft-agent-player-${uid}`);
  #|     try {
  #|       const dst = fs.lstatSync(dir);
  #|       if (dst.isSymbolicLink() || !dst.isDirectory()) return "";
  #|       fs.chmodSync(dir, 0o700);
  #|     } catch (e) {
  #|       if (e && e.code === "ENOENT") fs.mkdirSync(dir, { mode: 0o700 });
  #|       else return "";
  #|     }
  #|     const file = path.join(dir, `port-${port}.token`);
  #|     try {
  #|       const fst = fs.lstatSync(file);
  #|       if (fst.isSymbolicLink()) fs.unlinkSync(file);
  #|     } catch {}
  #|     const flags = fs.constants.O_WRONLY | fs.constants.O_CREAT | fs.constants.O_TRUNC | (fs.constants.O_NOFOLLOW || 0);
  #|     const fd = fs.openSync(file, flags, 0o600);
  #|     try {
  #|       fs.fchmodSync(fd, 0o600);
  #|       fs.writeFileSync(fd, token + "\n", { encoding: "utf8" });
  #|     } finally {
  #|       fs.closeSync(fd);
  #|     }
  #|     return file;
  #|   } catch {
  #|     return "";
  #|   }
  #| }

///|
extern "js" fn js_read_port_token(port : Int32) -> String =
  #| (port) => {
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   const path = process.getBuiltinModule("node:path");
  #|   const os = process.getBuiltinModule("node:os");
  #|   try {
  #|     const uid = typeof process.getuid === "function" ? process.getuid() : 0;
  #|     const base = process.env.XDG_RUNTIME_DIR || os.tmpdir();
  #|     const dir = path.join(base, `selunecraft-agent-player-${uid}`);
  #|     const dst = fs.lstatSync(dir);
  #|     if (dst.isSymbolicLink() || !dst.isDirectory()) return "";
  #|     const file = path.join(dir, `port-${port}.token`);
  #|     const fd = fs.openSync(file, fs.constants.O_RDONLY | (fs.constants.O_NOFOLLOW || 0));
  #|     try {
  #|       const st = fs.fstatSync(fd);
  #|       if (!st.isFile()) return "";
  #|       return fs.readFileSync(fd, "utf8").trim();
  #|     } finally {
  #|       fs.closeSync(fd);
  #|     }
  #|   } catch {
  #|     return "";
  #|   }
  #| }

///|
extern "js" fn js_delete_port_token(port : Int32) -> Unit =
  #| (port) => {
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   const path = process.getBuiltinModule("node:path");
  #|   const os = process.getBuiltinModule("node:os");
  #|   try {
  #|     const uid = typeof process.getuid === "function" ? process.getuid() : 0;
  #|     const base = process.env.XDG_RUNTIME_DIR || os.tmpdir();
  #|     const file = path.join(base, `selunecraft-agent-player-${uid}`, `port-${port}.token`);
  #|     fs.unlinkSync(file);
  #|   } catch {}
  #| }

///|
extern "js" fn js_spawn_detached(
  exe : String,
  args : FixedArray[String],
) -> Int32 =
  #| (exe, args) => {
  #|   const cp = process.getBuiltinModule("node:child_process");
  #|   const bin = exe || process.execPath;
  #|   const child = cp.spawn(bin, args, { detached: true, stdio: "ignore" });
  #|   child.unref();
  #|   return child.pid || 0;
  #| }

///|
/// Spawn an owned Chromium child process (non-detached, isolated user-data-dir)
/// tracked in `globalThis.__sc2DaemonRuntime` so `/stop` and signals terminate it cleanly.
extern "js" fn js_spawn_owned_chromium(
  exe : String,
  args : FixedArray[String],
  on_exit : (Int32) -> Unit,
) -> Int32 =
  #| (exe, args, onExit) => {
  #|   const cp = process.getBuiltinModule("node:child_process");
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   const os = process.getBuiltinModule("node:os");
  #|   const path = process.getBuiltinModule("node:path");
  #|   const rt = (globalThis.__sc2DaemonRuntime = globalThis.__sc2DaemonRuntime || {});
  #|   const profileDir = fs.mkdtempSync(path.join(os.tmpdir(), "selunecraft-cdp-"));
  #|   rt.profileDir = profileDir;
  #|   const fullArgs = ["--user-data-dir=" + profileDir, ...args];
  #|   const child = cp.spawn(exe, fullArgs, { detached: false, stdio: "ignore" });
  #|   rt.browserChild = child;
  #|   child.on("exit", (code) => {
  #|     if (rt.browserChild === child) rt.browserChild = null;
  #|     onExit(code === null ? -1 : code);
  #|   });
  #|   child.on("error", () => {
  #|     if (rt.browserChild === child) rt.browserChild = null;
  #|     onExit(-1);
  #|   });
  #|   return child.pid || 0;
  #| }

///|
extern "js" fn js_register_signal_cleanup(port : Int32) -> Unit =
  #| (port) => {
  #|   const cleanup = () => {
  #|     const rt = globalThis.__sc2DaemonRuntime || {};
  #|     try { rt.cdpWs?.close(); } catch {}
  #|     try { rt.controlServer?.close(); } catch {}
  #|     try { rt.staticServer?.close(); } catch {}
  #|     if (rt.browserChild && !rt.browserChild.killed) {
  #|       try { rt.browserChild.kill("SIGTERM"); } catch {}
  #|     }
  #|     const fs = process.getBuiltinModule("node:fs");
  #|     const path = process.getBuiltinModule("node:path");
  #|     const os = process.getBuiltinModule("node:os");
  #|     try {
  #|       const uid = typeof process.getuid === "function" ? process.getuid() : 0;
  #|       const base = process.env.XDG_RUNTIME_DIR || os.tmpdir();
  #|       fs.unlinkSync(path.join(base, `selunecraft-agent-player-${uid}`, `port-${port}.token`));
  #|     } catch {}
  #|     if (rt.profileDir) {
  #|       try { fs.rmSync(rt.profileDir, { recursive: true, force: true }); } catch {}
  #|     }
  #|     process.exit(0);
  #|   };
  #|   process.once("SIGINT", cleanup);
  #|   process.once("SIGTERM", cleanup);
  #| }

///|
/// Cleanly shut down owned Chromium child, CDP WebSocket, HTTP servers, temp profile, and token file.
extern "js" fn js_shutdown_daemon(port : Int32) -> Unit =
  #| (port) => {
  #|   const rt = globalThis.__sc2DaemonRuntime || {};
  #|   rt.shuttingDown = true;
  #|   try {
  #|     if (rt.cdpWs && rt.cdpWs.readyState === 1) {
  #|       try { rt.cdpWs.send(JSON.stringify({ id: 999999, method: "Browser.close", params: {} })); } catch {}
  #|       rt.cdpWs.close();
  #|     }
  #|   } catch {}
  #|   try { rt.controlServer?.close(); } catch {}
  #|   try { rt.staticServer?.close(); } catch {}
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   const path = process.getBuiltinModule("node:path");
  #|   const os = process.getBuiltinModule("node:os");
  #|   try {
  #|     const uid = typeof process.getuid === "function" ? process.getuid() : 0;
  #|     const base = process.env.XDG_RUNTIME_DIR || os.tmpdir();
  #|     fs.unlinkSync(path.join(base, `selunecraft-agent-player-${uid}`, `port-${port}.token`));
  #|   } catch {}
  #|   const finish = () => {
  #|     if (rt.profileDir) {
  #|       try { fs.rmSync(rt.profileDir, { recursive: true, force: true }); } catch {}
  #|     }
  #|     process.exit(0);
  #|   };
  #|   const child = rt.browserChild;
  #|   if (child && child.exitCode === null && !child.killed) {
  #|     let done = false;
  #|     const doneOnce = () => { if (!done) { done = true; finish(); } };
  #|     child.once("exit", doneOnce);
  #|     try { child.kill("SIGTERM"); } catch {}
  #|     setTimeout(() => {
  #|       if (!done) {
  #|         try { child.kill("SIGKILL"); } catch {}
  #|         setTimeout(doneOnce, 120);
  #|       }
  #|     }, 450);
  #|   } else {
  #|     setTimeout(finish, 40);
  #|   }
  #| }

///|
extern "js" fn js_http_request(
  host : String,
  port : Int32,
  http_method : String,
  route : String,
  body : String,
  has_body : Bool,
  auth_token : String,
  timeout_ms : Int32,
  on_done : (Int32, String, String) -> Unit,
) -> Unit =
  #| (host, port, method, route, body, hasBody, authToken, timeoutMs, onDone) => {
  #|   const http = process.getBuiltinModule("node:http");
  #|   const headers = hasBody
  #|     ? { "Content-Type": "application/json", "Content-Length": Buffer.byteLength(body) }
  #|     : {};
  #|   if (authToken) headers["Authorization"] = `Bearer ${authToken}`;
  #|   let settled = false;
  #|   const finish = (status, data, err) => {
  #|     if (settled) return;
  #|     settled = true;
  #|     onDone(status, data, err);
  #|   };
  #|   const req = http.request(
  #|     { hostname: host, port, path: route, method, headers, timeout: timeoutMs },
  #|     (res) => {
  #|       let chunks = "";
  #|       res.setEncoding("utf8");
  #|       res.on("data", (d) => { chunks += d; });
  #|       res.on("end", () => finish(res.statusCode || 0, chunks, ""));
  #|       res.on("error", (e) => finish(0, "", String(e?.message || e)));
  #|     }
  #|   );
  #|   req.on("error", (e) => finish(0, "", String(e?.message || e)));
  #|   req.on("timeout", () => req.destroy(new Error("Request timed out")));
  #|   if (hasBody) req.write(body);
  #|   req.end();
  #| }

///|
/// Hardened static HTTP server strictly anchored to verified `root_dir`:
/// - Returns 400 on malformed URL percent-encoding (never crashes daemon)
/// - Walks every path component via `lstatSync` rejecting symlinks with 403
/// - Verifies `realpathSync` remains strictly inside `rootReal`
/// - Opens regular files via `O_RDONLY | O_NOFOLLOW` + `fstatSync`
/// - Attaches `error` handlers on request, response, and file read stream
extern "js" fn js_start_static_server(
  root_dir : String,
  mime_lookup : (String) -> String,
  safe_path : (String) -> Bool,
  on_listening : (Int32) -> Unit,
) -> Unit =
  #| (rootDir, mimeLookup, safePath, onListening) => {
  #|   const http = process.getBuiltinModule("node:http");
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   const path = process.getBuiltinModule("node:path");
  #|   const rootReal = fs.realpathSync(rootDir);
  #|   const srv = http.createServer((req, res) => {
  #|     req.on("error", () => {});
  #|     res.on("error", () => {});
  #|     let urlPath = "";
  #|     try {
  #|       urlPath = decodeURIComponent((req.url || "/").split("?")[0]);
  #|     } catch {
  #|       res.writeHead(400, { "Content-Type": "text/plain; charset=utf-8" });
  #|       return res.end("Bad Request");
  #|     }
  #|     if (!safePath(urlPath)) {
  #|       res.writeHead(403, { "Content-Type": "text/plain; charset=utf-8" });
  #|       return res.end("Forbidden");
  #|     }
  #|     const rel = urlPath === "/" ? "index.html" : urlPath.replace(/^\/+/, "");
  #|     const segs = rel.split("/").filter(Boolean);
  #|     let cur = rootReal;
  #|     try {
  #|       for (const seg of segs) {
  #|         if (seg === "." || seg === "..") {
  #|           res.writeHead(403, { "Content-Type": "text/plain; charset=utf-8" });
  #|           return res.end("Forbidden");
  #|         }
  #|         cur = path.join(cur, seg);
  #|         const lst = fs.lstatSync(cur);
  #|         if (lst.isSymbolicLink()) {
  #|           res.writeHead(403, { "Content-Type": "text/plain; charset=utf-8" });
  #|           return res.end("Forbidden");
  #|         }
  #|       }
  #|       let lst = fs.lstatSync(cur);
  #|       if (lst.isDirectory()) {
  #|         cur = path.join(cur, "index.html");
  #|         lst = fs.lstatSync(cur);
  #|         if (lst.isSymbolicLink()) {
  #|           res.writeHead(403, { "Content-Type": "text/plain; charset=utf-8" });
  #|           return res.end("Forbidden");
  #|         }
  #|       }
  #|       if (!lst.isFile()) {
  #|         res.writeHead(404, { "Content-Type": "text/plain; charset=utf-8" });
  #|         return res.end("Not found");
  #|       }
  #|       const realFile = fs.realpathSync(cur);
  #|       if (realFile !== rootReal && !realFile.startsWith(rootReal + path.sep)) {
  #|         res.writeHead(403, { "Content-Type": "text/plain; charset=utf-8" });
  #|         return res.end("Forbidden");
  #|       }
  #|       const fd = fs.openSync(cur, fs.constants.O_RDONLY | (fs.constants.O_NOFOLLOW || 0));
  #|       const st = fs.fstatSync(fd);
  #|       if (!st.isFile()) {
  #|         fs.closeSync(fd);
  #|         res.writeHead(403, { "Content-Type": "text/plain; charset=utf-8" });
  #|         return res.end("Forbidden");
  #|       }
  #|       res.writeHead(200, {
  #|         "Content-Type": mimeLookup(cur),
  #|         "Content-Length": st.size,
  #|         "Cache-Control": "no-cache",
  #|       });
  #|       if (req.method === "HEAD") {
  #|         fs.closeSync(fd);
  #|         return res.end();
  #|       }
  #|       const stream = fs.createReadStream(null, { fd, autoClose: true });
  #|       stream.on("error", () => {
  #|         try { if (!res.headersSent) res.writeHead(500); res.end(); } catch {}
  #|       });
  #|       res.on("close", () => { try { stream.destroy(); } catch {} });
  #|       stream.pipe(res);
  #|     } catch (e) {
  #|       if (e && (e.code === "ENOENT" || e.code === "ENOTDIR")) {
  #|         res.writeHead(404, { "Content-Type": "text/plain; charset=utf-8" });
  #|         return res.end("Not found");
  #|       }
  #|       if (e && (e.code === "ELOOP" || e.code === "EACCES")) {
  #|         res.writeHead(403, { "Content-Type": "text/plain; charset=utf-8" });
  #|         return res.end("Forbidden");
  #|       }
  #|       res.writeHead(500, { "Content-Type": "text/plain; charset=utf-8" });
  #|       return res.end("Internal Server Error");
  #|     }
  #|   });
  #|   const rt = (globalThis.__sc2DaemonRuntime = globalThis.__sc2DaemonRuntime || {});
  #|   rt.staticServer = srv;
  #|   srv.listen(0, "127.0.0.1", () => onListening(srv.address().port));
  #| }

///|
extern "js" fn js_start_control_server(
  port : Int32,
  on_request : (String, String, String, String, (Int32, String) -> Unit) -> Unit,
  on_listening : () -> Unit,
) -> Unit =
  #| (port, onRequest, onListening) => {
  #|   const http = process.getBuiltinModule("node:http");
  #|   const MAX_BODY = 2 * 1024 * 1024;
  #|   const srv = http.createServer(async (req, res) => {
  #|     req.on("error", () => {});
  #|     res.on("error", () => {});
  #|     const respond = (status, jsonText) => {
  #|       if (res.writableEnded) return;
  #|       res.writeHead(status, {
  #|         "Content-Type": "application/json",
  #|         "Content-Length": Buffer.byteLength(jsonText),
  #|       });
  #|       res.end(jsonText);
  #|     };
  #|     let body = "";
  #|     if (req.method === "POST") {
  #|       try {
  #|         const chunks = [];
  #|         let total = 0;
  #|         for await (const c of req) {
  #|           total += c.length;
  #|           if (total > MAX_BODY) {
  #|             return respond(413, JSON.stringify({ ok: false, error: "Request body too large" }));
  #|           }
  #|           chunks.push(c);
  #|         }
  #|         body = Buffer.concat(chunks).toString("utf8");
  #|       } catch {
  #|         return respond(400, JSON.stringify({ ok: false, error: "Malformed request stream" }));
  #|       }
  #|     }
  #|     const authHeader = String(req.headers["authorization"] || "");
  #|     const routePath = (req.url || "/").split("?")[0];
  #|     onRequest(req.method || "GET", routePath, body, authHeader, respond);
  #|   });
  #|   const rt = (globalThis.__sc2DaemonRuntime = globalThis.__sc2DaemonRuntime || {});
  #|   rt.controlServer = srv;
  #|   srv.listen(port, "127.0.0.1", () => onListening());
  #| }

///|
/// Connect a persistent CDP session to our owned Chromium page target, enable
/// Runtime + Log + Page domains to collect `Runtime.exceptionThrown` and
/// `Log.entryAdded` errors, and wait for actual `window.__SELUNECRAFT__.ready === true`.
extern "js" fn js_cdp_connect_and_monitor(
  debug_port : Int32,
  target_url : String,
  on_ready : (String) -> Unit,
  on_cdp_event : (String) -> Unit,
  on_fatal : (String) -> Unit,
) -> Unit =
  #| (debugPort, targetUrl, onReady, onCdpEvent, onFatal) => {
  #|   const http = process.getBuiltinModule("node:http");
  #|   const rt = (globalThis.__sc2DaemonRuntime = globalThis.__sc2DaemonRuntime || {});
  #|   rt.cdpNextId = 1000;
  #|   rt.cdpPending = new Map();
  #|   let readySignaled = false;
  #|   const deadline = Date.now() + 25000;
  #|   const originPrefix = targetUrl.split("?")[0];
  #|
  #|   const sendRpc = (ws, method, params = {}) => new Promise((ok, bad) => {
  #|     if (!ws || ws.readyState !== 1) return bad(new Error("CDP socket closed"));
  #|     const id = ++rt.cdpNextId;
  #|     rt.cdpPending.set(id, { ok, bad });
  #|     try {
  #|       ws.send(JSON.stringify({ id, method, params }));
  #|     } catch (e) {
  #|       rt.cdpPending.delete(id);
  #|       bad(e);
  #|     }
  #|   });
  #|   rt.sendRpc = sendRpc;
  #|
  #|   const pollGameReady = async (ws) => {
  #|     while (!rt.shuttingDown && Date.now() < deadline) {
  #|       try {
  #|         const r = await sendRpc(ws, "Runtime.evaluate", {
  #|           expression: "(() => { const s = window.__SELUNECRAFT__; if (!s || !s.ready) return null; let gpu = 'CDP WebGL2'; try { const c = document.getElementById('gl-canvas'); const gl = c && c.getContext('webgl2'); const ext = gl && gl.getExtension('WEBGL_debug_renderer_info'); if (ext) gpu = gl.getParameter(ext.UNMASKED_RENDERER_WEBGL) || gpu; } catch {} return { ready: true, gpu }; })()",
  #|           returnByValue: true,
  #|           awaitPromise: false,
  #|         });
  #|         const val = r?.result?.value;
  #|         if (val && val.ready === true) {
  #|           if (!readySignaled) {
  #|             readySignaled = true;
  #|             onReady(String(val.gpu || "CDP WebGL2"));
  #|           }
  #|           return;
  #|         }
  #|       } catch {}
  #|       await new Promise((r) => setTimeout(r, 150));
  #|     }
  #|     if (!readySignaled && !rt.shuttingDown) {
  #|       onFatal("Timed out waiting for window.__SELUNECRAFT__.ready");
  #|     }
  #|   };
  #|
  #|   const tryConnect = () => {
  #|     if (rt.shuttingDown) return;
  #|     if (Date.now() >= deadline) {
  #|       if (!readySignaled) onFatal("Timed out connecting to Chromium CDP target");
  #|       return;
  #|     }
  #|     const req = http.get(`http://127.0.0.1:${debugPort}/json/list`, (res) => {
  #|       let raw = "";
  #|       res.setEncoding("utf8");
  #|       res.on("data", (d) => { raw += d; });
  #|       res.on("end", () => {
  #|         try {
  #|           const targets = JSON.parse(raw);
  #|           const page =
  #|             targets.find((t) => t.type === "page" && t.webSocketDebuggerUrl && String(t.url || "").startsWith(originPrefix)) ||
  #|             targets.find((t) => t.type === "page" && t.webSocketDebuggerUrl);
  #|           if (!page) { setTimeout(tryConnect, 120); return; }
  #|           const ws = new WebSocket(page.webSocketDebuggerUrl);
  #|           rt.cdpWs = ws;
  #|           ws.addEventListener("message", (ev) => {
  #|             const txt = String(ev.data);
  #|             let msg = null;
  #|             try { msg = JSON.parse(txt); } catch { return; }
  #|             if (typeof msg.id === "number" && rt.cdpPending.has(msg.id)) {
  #|               const p = rt.cdpPending.get(msg.id);
  #|               rt.cdpPending.delete(msg.id);
  #|               if (msg.error) p.bad(new Error(msg.error.message || "CDP error"));
  #|               else p.ok(msg.result || {});
  #|             } else if (typeof msg.method === "string") {
  #|               onCdpEvent(txt);
  #|             }
  #|           });
  #|           ws.addEventListener("open", async () => {
  #|             try {
  #|               await sendRpc(ws, "Runtime.enable", {});
  #|               await sendRpc(ws, "Log.enable", {});
  #|               await sendRpc(ws, "Page.enable", {});
  #|               pollGameReady(ws);
  #|             } catch (e) {
  #|               if (!readySignaled && !rt.shuttingDown) onFatal(String(e?.message || e));
  #|             }
  #|           });
  #|           ws.addEventListener("error", () => {
  #|             if (!readySignaled && !rt.shuttingDown) setTimeout(tryConnect, 180);
  #|           });
  #|           ws.addEventListener("close", () => {
  #|             for (const [, p] of rt.cdpPending) p.bad(new Error("CDP WebSocket closed"));
  #|             rt.cdpPending.clear();
  #|           });
  #|         } catch {
  #|           setTimeout(tryConnect, 120);
  #|         }
  #|       });
  #|     });
  #|     req.on("error", () => setTimeout(tryConnect, 120));
  #|   };
  #|   tryConnect();
  #| }

///|
extern "js" fn js_cdp_send_batch(
  debug_port : Int32,
  commands_json : FixedArray[String],
  hold_ms : Int32,
  on_done : (Bool, String) -> Unit,
) -> Unit =
  #| (debugPort, commandsJson, holdMs, onDone) => {
  #|   const rt = globalThis.__sc2DaemonRuntime || {};
  #|   const runOnPersistent = async () => {
  #|     let lastResult = null;
  #|     for (let i = 0; i < commandsJson.length; i++) {
  #|       const parsed = JSON.parse(commandsJson[i]);
  #|       lastResult = await rt.sendRpc(rt.cdpWs, parsed.method, parsed.params || {});
  #|       if (holdMs > 0 && i === Math.floor(commandsJson.length / 2) - 1) {
  #|         await new Promise((r) => setTimeout(r, holdMs));
  #|       }
  #|     }
  #|     onDone(true, JSON.stringify(lastResult || {}));
  #|   };
  #|   if (rt.cdpWs && rt.cdpWs.readyState === 1 && typeof rt.sendRpc === "function") {
  #|     runOnPersistent().catch((e) => onDone(false, String(e?.message || e)));
  #|     return;
  #|   }
  #|   const http = process.getBuiltinModule("node:http");
  #|   http.get(`http://127.0.0.1:${debugPort}/json/list`, (res) => {
  #|     let raw = "";
  #|     res.setEncoding("utf8");
  #|     res.on("data", (d) => { raw += d; });
  #|     res.on("end", async () => {
  #|       try {
  #|         const targets = JSON.parse(raw);
  #|         const page = targets.find((t) => t.type === "page" && t.webSocketDebuggerUrl);
  #|         if (!page) return onDone(false, "No CDP page target available");
  #|         const ws = new WebSocket(page.webSocketDebuggerUrl);
  #|         await new Promise((ok, bad) => { ws.onopen = ok; ws.onerror = bad; });
  #|         let lastResult = null;
  #|         const sendOne = (cmdStr) => new Promise((ok, bad) => {
  #|           const parsed = JSON.parse(cmdStr);
  #|           const handler = (ev) => {
  #|             const msg = JSON.parse(String(ev.data));
  #|             if (msg.id === parsed.id) {
  #|               ws.removeEventListener("message", handler);
  #|               if (msg.error) bad(new Error(msg.error.message || "CDP error"));
  #|               else ok(msg.result || {});
  #|             }
  #|           };
  #|           ws.addEventListener("message", handler);
  #|           ws.send(cmdStr);
  #|         });
  #|         for (let i = 0; i < commandsJson.length; i++) {
  #|           lastResult = await sendOne(commandsJson[i]);
  #|           if (holdMs > 0 && i === Math.floor(commandsJson.length / 2) - 1) {
  #|             await new Promise((r) => setTimeout(r, holdMs));
  #|           }
  #|         }
  #|         ws.close();
  #|         onDone(true, JSON.stringify(lastResult || {}));
  #|       } catch (e) {
  #|         onDone(false, String(e?.message || e));
  #|       }
  #|     });
  #|   }).on("error", (e) => onDone(false, String(e?.message || e)));
  #| }

///|
pub fn fs_exists(file_path : String) -> Bool {
  js_fs_exists(file_path)
}

///|
pub fn fs_file_size(file_path : String) -> Int32 {
  js_fs_file_size(file_path)
}

///|
pub fn fs_mkdir_parent(file_path : String) -> Unit {
  js_fs_mkdir_parent(file_path)
}

///|
/// Verify whether `base_dir` (or `base_dir/games/selunecraft`) contains a genuine
/// non-symlink `web/index.html`. Returns `None` instead of falling back to an
/// unverified working directory (`P0-5`).
pub fn find_game_dir_in(base_dir : String) -> String? {
  if base_dir.length() == 0 {
    return None
  }
  if js_is_regular_file_nofollow(base_dir + "/web/index.html") {
    return Some(base_dir)
  }
  let nested = base_dir + "/games/selunecraft"
  if js_is_regular_file_nofollow(nested + "/web/index.html") {
    return Some(nested)
  }
  None
}

///|
pub fn find_game_dir_checked() -> String? {
  match find_game_dir_in(js_cwd()) {
    Some(d) => return Some(d)
    None => ()
  }
  let mut probe = js_path_dirname(js_script_path())
  for _ in 0..<6 {
    if probe.length() <= 1 {
      break
    }
    match find_game_dir_in(probe) {
      Some(d) => return Some(d)
      None => ()
    }
    let parent = js_path_dirname(probe)
    if parent == probe {
      break
    }
    probe = parent
  }
  None
}

///|
pub fn find_game_dir() -> String {
  match find_game_dir_checked() {
    Some(d) => d
    None => ""
  }
}

///|
pub fn resolve_chromium_exe() -> String {
  let env1 = js_env("CHROMIUM_PATH")
  if env1.length() > 0 && js_fs_exists(env1) {
    return env1
  }
  let env2 = js_env("AGENT_BROWSER_EXECUTABLE_PATH")
  if env2.length() > 0 && js_fs_exists(env2) {
    return env2
  }
  for cand in chromium_executable_candidates() {
    if js_fs_exists(cand) {
      return cand
    }
  }
  ""
}

///|
/// Execute an `HttpRequestSpec` over Node `node:http` with optional Bearer token,
/// calling `on_done(status, body, err)`.
pub fn send_http_spec(
  spec : HttpRequestSpec,
  on_done : (Int32, String, String) -> Unit,
  auth_token? : String = "",
) -> Unit {
  let token = if auth_token.length() > 0 {
    auth_token
  } else {
    js_read_port_token(spec.port)
  }
  match serialize_http_body(spec) {
    Some(payload) =>
      js_http_request(
        spec.host,
        spec.port,
        spec.http_method.to_wire(),
        spec.route,
        payload,
        true,
        token,
        spec.timeout_ms,
        on_done,
      )
    None =>
      js_http_request(
        spec.host,
        spec.port,
        spec.http_method.to_wire(),
        spec.route,
        "",
        false,
        token,
        spec.timeout_ms,
        on_done,
      )
  }
}

///|
fn poll_health_until_ready(
  port : Int32,
  pid : Int32,
  deadline_ms : Double,
) -> Unit {
  let token = js_read_port_token(port)
  if token.length() < 32 {
    if js_now_ms() >= deadline_ms {
      js_eprintln(
        error_response_json("Timed out waiting for agent-player daemon auth token").stringify(),
      )
      js_exit(1)
    } else {
      js_set_timeout(health_poll_interval_ms, fn() {
        poll_health_until_ready(port, pid, deadline_ms)
      })
    }
    return
  }
  let req = build_health_request(port)
  send_http_spec(
    req,
    auth_token=token,
    fn(status, body, _err) {
      if status == 200 {
        match enrich_health_with_pid(body, pid, port) {
          Some(formatted) => {
            println(formatted)
            return
          }
          None => ()
        }
      }
      if js_now_ms() >= deadline_ms {
        js_eprintln(
          error_response_json("Timed out waiting for agent-player daemon readiness").stringify(),
        )
        js_exit(1)
      } else {
        js_set_timeout(health_poll_interval_ms, fn() {
          poll_health_until_ready(port, pid, deadline_ms)
        })
      }
    },
  )
}

///|
fn run_daemon_mode(opts : StartOptions) -> Unit {
  let game_dir = match find_game_dir_checked() {
    Some(d) => d
    None => {
      js_eprintln(
        error_response_json("Refusing to start daemon: could not locate verified SelûneCraft game root containing web/index.html").stringify(),
      )
      js_exit(1)
      return
    }
  }
  let exe = resolve_chromium_exe()
  if exe.length() == 0 {
    js_eprintln(
      error_response_json("Refusing to start daemon: Chromium executable not found").stringify(),
    )
    js_exit(1)
    return
  }
  let auth_token = js_random_hex_token()
  let token_path = js_write_port_token(opts.port, auth_token)
  if token_path.length() == 0 {
    js_eprintln(
      error_response_json("Failed to write private 0600 bearer token file").stringify(),
    )
    js_exit(1)
    return
  }
  js_register_signal_cleanup(opts.port)
  let debug_port = opts.port + 100
  js_start_static_server(
    game_dir,
    fn(p) { mime_type_for_path(p) },
    fn(p) { is_safe_relative_url_path(p) },
    fn(static_port) {
      let target_url = build_target_url(static_port, opts)
      let state : DaemonState = {
        target_url,
        gpu_renderer: "Initializing...",
        width: opts.width,
        height: opts.height,
        auth_token,
        ready: false,
        console_errors: [],
        page_errors: [],
      }
      let launch_args = build_cdp_chromium_launch_args(
        opts, debug_port, target_url,
      )
      let _ = js_spawn_owned_chromium(
        exe,
        FixedArray::from_array(launch_args),
        fn(_code) {
          state.ready = false
        },
      )
      js_cdp_connect_and_monitor(
        debug_port,
        target_url,
        fn(gpu) {
          state.gpu_renderer = gpu
          state.ready = true
        },
        fn(raw_event) {
          match extract_cdp_error_event(raw_event) {
            Some(("page", msg)) => state.page_errors.push(msg)
            Some(("console", msg)) => state.console_errors.push(msg)
            _ => ()
          }
        },
        fn(fatal_err) {
          state.page_errors.push(fatal_err)
          state.ready = false
        },
      )
      js_start_control_server(
        opts.port,
        fn(http_method, route, raw_body, auth_header, respond) {
          match
            route_daemon_request(
              state,
              http_method,
              route,
              raw_body,
              auth_header~,
            ) {
            Immediate(status~, payload~) =>
              respond(status, payload.stringify(indent=2))
            Shutdown(status~, payload~) => {
              respond(status, payload.stringify(indent=2))
              js_set_timeout(50, fn() { js_shutdown_daemon(opts.port) })
            }
            CaptureScreenshot(command~) => {
              let batch = FixedArray::from_array([command.to_json().stringify()])
              js_cdp_send_batch(debug_port, batch, 0, fn(ok, res_json) {
                if !ok {
                  respond(
                    500,
                    error_response_json(res_json).stringify(indent=2),
                  )
                  return
                }
                match parse_json_opt(res_json) {
                  Some(Object(m)) =>
                    match m.get("data") {
                      Some(String(b64)) => {
                        let out_obj : Map[String, Json] = Map([])
                        out_obj.set("ok", Json::boolean(true))
                        out_obj.set("mime", Json::string("image/png"))
                        out_obj.set("dataBase64", Json::string(b64))
                        respond(200, Json::object(out_obj).stringify())
                      }
                      _ =>
                        respond(
                          500,
                          error_response_json("Missing CDP screenshot data").stringify(
                            indent=2,
                          ),
                        )
                    }
                  _ =>
                    respond(
                      500,
                      error_response_json("Invalid CDP screenshot response").stringify(
                        indent=2,
                      ),
                    )
                }
              })
            }
            ExecuteCdp(route~, commands~, hold_ms~) => {
              let encoded : Array[String] = []
              for c in commands {
                encoded.push(c.to_json().stringify())
              }
              js_cdp_send_batch(
                debug_port,
                FixedArray::from_array(encoded),
                hold_ms,
                fn(ok, res_json) {
                  if !ok {
                    respond(
                      500,
                      error_response_json(res_json).stringify(indent=2),
                    )
                  } else {
                    let out_obj : Map[String, Json] = Map([])
                    out_obj.set("ok", Json::boolean(true))
                    out_obj.set("route", Json::string(route))
                    match parse_json_opt(res_json) {
                      Some(j) => out_obj.set("result", j)
                      None => out_obj.set("result", Json::string(res_json))
                    }
                    respond(200, Json::object(out_obj).stringify(indent=2))
                  }
                },
              )
            }
          }
        },
        fn() {
          let banner : Map[String, Json] = Map([])
          banner.set("ok", Json::boolean(true))
          banner.set("daemon", Json::boolean(true))
          banner.set("port", Json::number(opts.port.to_double()))
          banner.set("url", Json::string(target_url))
          println(Json::object(banner).stringify())
        },
      )
    },
  )
}

///|
/// Dispatch a parsed CLI argv array.
pub fn dispatch_cli(argv : Array[String]) -> Unit {
  match parse_cli(argv) {
    Err(err) => {
      js_eprintln(format_cli_error(err))
      js_exit(2)
    }
    Ok(Help) => println(usage_text())
    Ok(Start(opts)) => {
      js_delete_port_token(opts.port)
      let child_args = build_daemon_child_args(js_script_path(), opts)
      let fixed_args = FixedArray::from_array(child_args)
      let pid = js_spawn_detached("", fixed_args)
      let deadline = js_now_ms() + health_poll_timeout_ms.to_double()
      poll_health_until_ready(opts.port, pid, deadline)
    }
    Ok(Daemon(opts)) => run_daemon_mode(opts)
    Ok(Screenshot(port~, out~)) => {
      if out.length() == 0 {
        js_eprintln(error_response_json("Missing out path").stringify())
        js_exit(2)
        return
      }
      match build_http_request(Screenshot(port~, out~)) {
        None => ()
        Some(spec) =>
          send_http_spec(spec, fn(status, body, err) {
            if err.length() > 0 {
              js_eprintln(error_response_json(err).stringify())
              js_exit(1)
              return
            }
            if is_response_error(status, body) {
              println(format_response_body(body))
              js_exit(1)
              return
            }
            match parse_json_opt(body) {
              Some(Object(m)) =>
                match m.get("dataBase64") {
                  Some(String(b64)) => {
                    let written = js_fs_write_base64_nofollow(out, b64)
                    if written < 0 {
                      js_eprintln(
                        error_response_json("Refused writing screenshot (symlink or I/O error): " + out).stringify(),
                      )
                      js_exit(1)
                    } else {
                      let resp : ScreenshotResponse = {
                        ok: true,
                        path: out,
                        bytes: written,
                      }
                      println(resp.to_json().stringify(indent=2))
                    }
                  }
                  _ => {
                    js_eprintln(
                      error_response_json("Missing screenshot dataBase64 in daemon response").stringify(),
                    )
                    js_exit(1)
                  }
                }
              _ => {
                js_eprintln(
                  error_response_json("Invalid JSON screenshot response").stringify(),
                )
                js_exit(1)
              }
            }
          })
      }
    }
    Ok(cmd) =>
      match build_http_request(cmd) {
        None => ()
        Some(spec) =>
          send_http_spec(spec, fn(status, body, err) {
            if err.length() > 0 {
              js_eprintln(error_response_json(err).stringify())
              js_exit(1)
            } else {
              println(format_response_body(body))
              if is_response_error(status, body) {
                js_exit(1)
              }
            }
          })
      }
  }
}

///|
fn main {
  let raw = js_argv()
  let args : Array[String] = []
  for i = 0; i < raw.length(); i = i + 1 {
    args.push(raw[i])
  }
  dispatch_cli(args)
}
