///|
/// Pure MoonBit 1.0 RC1 (`--target js`) Verification Harness for SelûneCraft v2.
///
/// Replaces `web/smoke_test.py` and `verify_launcher.py` with zero Python dependencies.
/// Uses Node built-ins via clean `extern "js"` FFI to verify:
/// 1. JS syntax (`node --check`) and executable Wasm-GC artifact
/// 2. 256×256 8×8 procedural atlas + 32 block definitions + 4 crack decals + stride-10/11 normalizer
/// 3. Studio 26-cue 48 kHz `web/audio/manifest.json` & all 26 MP3 binaries on disk
/// 4. `play.sh` syntax & `--help` contract
/// 5. Live local HTTP 200 serving of all launcher, game, wasm, and 26 MP3 assets
/// 6. Live headless Chromium WebGL2 (SwiftShader) CDP checks for BOTH `index.html` launcher
///    and `web/index.html` game + `window.__selunecraftAudioDebug()` 3-bus equalpower mixer graph

///|
/// Resolve the `games/selunecraft` directory from cwd or module path.
extern "js" fn js_find_game_dir() -> String =
  #| () => {
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   const path = process.getBuiltinModule("node:path");
  #|   let cur = process.cwd();
  #|   for (let i = 0; i < 8; i++) {
  #|     if (fs.existsSync(path.join(cur, "web", "index.html")) && fs.existsSync(path.join(cur, "launcher.js"))) {
  #|       return cur;
  #|     }
  #|     if (fs.existsSync(path.join(cur, "games", "selunecraft", "web", "index.html"))) {
  #|       return path.join(cur, "games", "selunecraft");
  #|     }
  #|     const parent = path.dirname(cur);
  #|     if (parent === cur) break;
  #|     cur = parent;
  #|   }
  #|   return process.cwd();
  #| }

///|
/// Check syntax of all JS/MJS files and verify `web/selunecraft_wasm_gc.wasm` exists.
/// Returns JSON `{"ok":bool,"files":{...},"error":string}`.
extern "js" fn js_check_syntax_and_wasm(game_dir : String) -> String =
  #| (gameDir) => {
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   const path = process.getBuiltinModule("node:path");
  #|   const cp = process.getBuiltinModule("node:child_process");
  #|   const targets = [
  #|     "web/atlas.js",
  #|     "web/audio.js",
  #|     "web/webgl.js",
  #|     "web/ui.js",
  #|     "web/main.js",
  #|     "web/selunecraft_mbt.mjs",
  #|     "launcher.js",
  #|   ];
  #|   const files = {};
  #|   try {
  #|     for (const rel of targets) {
  #|       const abs = path.join(gameDir, rel);
  #|       if (!fs.existsSync(abs)) {
  #|         return JSON.stringify({ ok: false, files, error: `Missing JS file: ${rel}` });
  #|       }
  #|       cp.execFileSync(process.execPath, ["--check", abs], { stdio: "pipe" });
  #|       files[rel] = fs.statSync(abs).size;
  #|     }
  #|     const wasmPath = path.join(gameDir, "web", "selunecraft_wasm_gc.wasm");
  #|     if (!fs.existsSync(wasmPath) || fs.statSync(wasmPath).size < 1024) {
  #|       return JSON.stringify({ ok: false, files, error: "Missing or empty web/selunecraft_wasm_gc.wasm" });
  #|     }
  #|     files["web/selunecraft_wasm_gc.wasm"] = fs.statSync(wasmPath).size;
  #|     return JSON.stringify({ ok: true, files, error: "" });
  #|   } catch (e) {
  #|     return JSON.stringify({ ok: false, files, error: String(e?.stderr || e?.message || e) });
  #|   }
  #| }

///|
/// Read a UTF-8 file relative to `game_dir`.
extern "js" fn js_read_file_rel(game_dir : String, rel_path : String) -> String =
  #| (gameDir, relPath) => {
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   const path = process.getBuiltinModule("node:path");
  #|   try {
  #|     return fs.readFileSync(path.join(gameDir, relPath), "utf8");
  #|   } catch {
  #|     return "";
  #|   }
  #| }

///|
/// Return byte size of a file relative to `game_dir`, or `-1` if missing.
extern "js" fn js_file_size_rel(game_dir : String, rel_path : String) -> Int =
  #| (gameDir, relPath) => {
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   const path = process.getBuiltinModule("node:path");
  #|   try {
  #|     return fs.statSync(path.join(gameDir, relPath)).size | 0;
  #|   } catch {
  #|     return -1;
  #|   }
  #| }

///|
/// Return lowercase hex SHA-256 digest of a file relative to `game_dir`, or `""` if missing.
extern "js" fn js_file_sha256_rel(game_dir : String, rel_path : String) -> String =
  #| (gameDir, relPath) => {
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   const path = process.getBuiltinModule("node:path");
  #|   const crypto = process.getBuiltinModule("node:crypto");
  #|   try {
  #|     const data = fs.readFileSync(path.join(gameDir, relPath));
  #|     return crypto.createHash("sha256").update(data).digest("hex");
  #|   } catch {
  #|     return "";
  #|   }
  #| }

///|
/// Inspect the first MPEG audio frame header of a file relative to `game_dir`
/// and return its sample rate in Hz (e.g. `48000`), or `-1` on failure.
extern "js" fn js_mp3_sample_rate_rel(game_dir : String, rel_path : String) -> Int =
  #| (gameDir, relPath) => {
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   const path = process.getBuiltinModule("node:path");
  #|   try {
  #|     const buf = fs.readFileSync(path.join(gameDir, relPath));
  #|     let off = 0;
  #|     if (buf.length >= 10 && buf[0] === 0x49 && buf[1] === 0x44 && buf[2] === 0x33) {
  #|       off = 10 + (((buf[6] & 0x7f) << 21) | ((buf[7] & 0x7f) << 14) | ((buf[8] & 0x7f) << 7) | (buf[9] & 0x7f));
  #|     }
  #|     const rates = {
  #|       3: [44100, 48000, 32000],
  #|       2: [22050, 24000, 16000],
  #|       0: [11025, 12000, 8000],
  #|     };
  #|     for (let i = off; i + 4 <= buf.length; i++) {
  #|       if (buf[i] === 0xff && (buf[i + 1] & 0xe0) === 0xe0) {
  #|         const ver = (buf[i + 1] >> 3) & 0x03;
  #|         const layer = (buf[i + 1] >> 1) & 0x03;
  #|         const srIdx = (buf[i + 2] >> 2) & 0x03;
  #|         if (ver !== 1 && layer !== 0 && srIdx !== 3 && rates[ver]) {
  #|           return rates[ver][srIdx] | 0;
  #|         }
  #|       }
  #|     }
  #|     return -1;
  #|   } catch {
  #|     return -1;
  #|   }
  #| }

///|
/// Verify `play.sh` bash syntax and `--help` output.
extern "js" fn js_check_play_sh(game_dir : String) -> String =
  #| (gameDir) => {
  #|   const path = process.getBuiltinModule("node:path");
  #|   const cp = process.getBuiltinModule("node:child_process");
  #|   const script = path.join(gameDir, "play.sh");
  #|   try {
  #|     cp.execFileSync("bash", ["-n", script], { stdio: "pipe" });
  #|     const out = cp.execFileSync(script, ["--help"], { encoding: "utf8", stdio: "pipe" });
  #|     const ok = out.includes("--direct") && out.includes("--no-open");
  #|     return JSON.stringify({ ok, error: ok ? "" : "play.sh --help missing expected flags" });
  #|   } catch (e) {
  #|     return JSON.stringify({ ok: false, error: String(e?.stderr || e?.message || e) });
  #|   }
  #| }

///|
/// Verify Node ESM execution of `web/atlas.js`, `web/webgl.js` stride normalizer,
/// and `web/selunecraft_mbt.mjs` engine chunk meshing.
extern "js" fn js_check_node_esm_and_atlas(game_dir : String) -> String =
  #| (gameDir) => {
  #|   const cp = process.getBuiltinModule("node:child_process");
  #|   const script = `
  #|     import { readFileSync } from "node:fs";
  #|     import * as mbt from "./web/selunecraft_mbt.mjs";
  #|     import {
  #|       buildAtlasPixels, ATLAS_SIZE, TILES_PER_ROW, TOTAL_TILES, TILE_CELL,
  #|       TILE_PAD, TILE_SIZE, TILE_CRACK_BASE, BLOCK_NAMES, HOTBAR_ITEMS
  #|     } from "./web/atlas.js";
  #|     import { normalizeVertexStride11, FLOATS_PER_VERTEX } from "./web/webgl.js";
  #|
  #|     if (ATLAS_SIZE !== 256 || TILES_PER_ROW !== 8 || TOTAL_TILES !== 64) {
  #|       throw new Error("Expected 256x256 8x8 64-tile atlas, got " + ATLAS_SIZE + "/" + TILES_PER_ROW);
  #|     }
  #|     if (TILE_CRACK_BASE !== 60) throw new Error("Expected crack base 60");
  #|     if (FLOATS_PER_VERTEX !== 11) throw new Error("Expected FLOATS_PER_VERTEX === 11");
  #|     if (Object.keys(BLOCK_NAMES).length !== 32) {
  #|       throw new Error("Expected 32 block names, got " + Object.keys(BLOCK_NAMES).length);
  #|     }
  #|     if (HOTBAR_ITEMS.length !== 9) throw new Error("Expected 9 hotbar items");
  #|
  #|     const px = buildAtlasPixels();
  #|     if (px.length !== ATLAS_SIZE * ATLAS_SIZE * 4) throw new Error("Atlas byte length mismatch");
  #|     // Verify all 4 crack decal tiles (60..63) have both opaque crack pixels and transparent pores
  #|     const crackOpaque = [];
  #|     for (let s = 0; s < 4; s++) {
  #|       const tid = TILE_CRACK_BASE + s;
  #|       const tx = (tid % TILES_PER_ROW) * TILE_CELL + TILE_PAD;
  #|       const ty = Math.floor(tid / TILES_PER_ROW) * TILE_CELL + TILE_PAD;
  #|       let op = 0, tr = 0;
  #|       for (let y = 0; y < TILE_SIZE; y++) {
  #|         for (let x = 0; x < TILE_SIZE; x++) {
  #|           const a = px[((ty + y) * ATLAS_SIZE + (tx + x)) * 4 + 3];
  #|           if (a > 100) op++; else tr++;
  #|         }
  #|       }
  #|       if (op < 10 || tr < 10) throw new Error("Crack decal stage " + (s + 1) + " invalid: op=" + op + " tr=" + tr);
  #|       crackOpaque.push(op);
  #|     }
  #|
  #|     // Verify stride-10 -> stride-11 graceful upconversion AND native stride-11 passthrough
  #|     const v10 = new Float32Array([1, 2, 3, 0, 1, 3, 0.8, 1.0, 0.0, 0.5]);
  #|     const up = normalizeVertexStride11(v10, 10);
  #|     if (up.length !== 11 || Math.abs(up[9] - 7.5) > 0.01 || up[10] !== 15.0) {
  #|       throw new Error("Stride-10 upconversion failed: " + Array.from(up));
  #|     }
  #|     const v11 = new Float32Array([1, 2, 3, 0, 1, 15, 0.9, 1.0, 0.0, 12.0, 14.0]);
  #|     const pass = normalizeVertexStride11(v11, 11);
  #|     if (pass.length !== 11 || pass[9] !== 12.0 || pass[10] !== 14.0) {
  #|       throw new Error("Stride-11 passthrough failed");
  #|     }
  #|
  #|     // Verify current MoonBit ESM engine meshes 49 chunks cleanly
  #|     const s0 = JSON.parse(mbt.mc_init(42));
  #|     let meshed = 0, totalQuads = 0;
  #|     for (;;) {
  #|       const raw = mbt.mc_pop_chunk_mesh();
  #|       if (!raw) break;
  #|       const m = JSON.parse(raw);
  #|       const stride = m.stride === 11 ? 11 : 10;
  #|       if (m.solid.length % stride !== 0) throw new Error("Invalid solid stride in chunk " + m.idx);
  #|       meshed++;
  #|       totalQuads += (m.quads || 0);
  #|     }
  #|     if (meshed !== 49) throw new Error("Expected 49 chunks meshed, got " + meshed);
  #|
  #|     const { instance } = await WebAssembly.instantiate(readFileSync("web/selunecraft_wasm_gc.wasm"));
  #|     const wasm = instance.exports;
  #|     for (const engine of [mbt, wasm]) {
  #|       engine.mc_new_world_with_journey(0, 42, 0, 0);
  #|       if (engine.mc_held_gear_id() !== 12) throw new Error("Survival starter sword gear missing");
  #|       engine.mc_set_slot(3);
  #|       if (engine.mc_held_gear_id() !== 17) throw new Error("Survival torch gear missing");
  #|     }

  #|
  #|     console.log(JSON.stringify({
  #|       ok: true,
  #|       atlasSize: ATLAS_SIZE,
  #|       totalTiles: TOTAL_TILES,
  #|       blockCount: Object.keys(BLOCK_NAMES).length,
  #|       crackOpaque,
  #|       meshedChunks: meshed,
  #|       totalQuads,
  #|       hasV2Exports: typeof mbt.mc_new_world === "function",
  #|       error: "",
  #|     }));
  #|   `;
  #|   try {
  #|     const out = cp.execFileSync(process.execPath, ["--input-type=module", "-e", script], {
  #|       cwd: gameDir,
  #|       encoding: "utf8",
  #|       timeout: 30000,
  #|     });
  #|     return out.trim();
  #|   } catch (e) {
  #|     return JSON.stringify({ ok: false, error: String(e?.stderr || e?.message || e) });
  #|   }
  #| }

///|
/// Spin up a local Node HTTP server over `game_dir`, verify HTTP 200 OK for all web + 26 MP3 assets,
/// and drive headless Chromium WebGL2 (SwiftShader) via CDP (or Playwright if installed) to verify:
///   - Launcher (`index.html`): artwork, desktop/mobile overflow, theme persistence, Survival/Creative URL builder, embedded iframe stage
///   - Game (`web/index.html`): 49/49 chunks, 9-pass WebGL2, 26-cue 48 kHz Studio Audio mixer graph (`__selunecraftAudioDebug`),
///     Inventory (`E`), `R` 2s guard, Bench Drawer (`B`) + independent 5x micro-bench, `T` sky toggle, save payload, URL query params
extern "js" fn js_run_http_and_chromium(game_dir : String) -> String =
  #| (gameDir) => {
  #|   const cp = process.getBuiltinModule("node:child_process");
  #|   const driver = `
  #|     import http from "node:http";
  #|     import fs from "node:fs";
  #|     import os from "node:os";
  #|     import path from "node:path";
  #|     import crypto from "node:crypto";
  #|     import { spawn } from "node:child_process";
  #|
  #|     const GAME_DIR = process.argv[1];
  #|     const MIME = {
  #|       ".html": "text/html; charset=utf-8",
  #|       ".css": "text/css; charset=utf-8",
  #|       ".js": "application/javascript; charset=utf-8",
  #|       ".mjs": "application/javascript; charset=utf-8",
  #|       ".json": "application/json; charset=utf-8",
  #|       ".wasm": "application/wasm",
  #|       ".png": "image/png",
  #|       ".jpg": "image/jpeg",
  #|       ".svg": "image/svg+xml",
  #|       ".mp3": "audio/mpeg",
  #|       ".md": "text/plain; charset=utf-8",
  #|     };
  #|
  #|     function buildStrictWebCsp(htmlContent) {
  #|       const openTag = '<script type="importmap">';
  #|       const sIdx = htmlContent.indexOf(openTag);
  #|       const eIdx = sIdx >= 0 ? htmlContent.indexOf("</script>", sIdx + openTag.length) : -1;
  #|       const importMapBody = sIdx >= 0 && eIdx > sIdx ? htmlContent.slice(sIdx + openTag.length, eIdx) : "";
  #|       const importMapHash = importMapBody
  #|         ? " 'sha256-" + crypto.createHash("sha256").update(importMapBody, "utf8").digest("base64") + "'"
  #|         : "";
  #|       return "default-src 'self'; " +
  #|         "script-src 'self'" + importMapHash + "; " +
  #|         "style-src 'self'; " +
  #|         "img-src 'self' data:; " +
  #|         "media-src 'self' blob:; " +
  #|         "connect-src 'self'; " +
  #|         "object-src 'none'; " +
  #|         "base-uri 'self'";
  #|     }
  #|
  #|     function buildStrictLauncherCsp() {
  #|       return "default-src 'self'; " +
  #|         "script-src 'self'; " +
  #|         "style-src 'self'; " +
  #|         "img-src 'self' data:; " +
  #|         "media-src 'self' blob:; " +
  #|         "connect-src 'self'; " +
  #|         "frame-src 'self'; " +
  #|         "object-src 'none'; " +
  #|         "base-uri 'self'";
  #|     }
  #|
  #|     function startServer(rootDir) {
  #|       const webHtml = fs.readFileSync(path.join(rootDir, "web", "index.html"), "utf8");
  #|       const strictWebCsp = buildStrictWebCsp(webHtml);
  #|       const strictLauncherCsp = buildStrictLauncherCsp();
  #|       return new Promise((resolve, reject) => {
  #|         const server = http.createServer((req, res) => {
  #|           const urlPath = decodeURIComponent((req.url || "/").split("?")[0]);
  #|           const rel = urlPath.replace(/^\\/+/, "") || "index.html";
  #|           const abs = path.resolve(rootDir, rel);
  #|           if (!abs.startsWith(path.resolve(rootDir))) {
  #|             res.writeHead(403); res.end("Forbidden"); return;
  #|           }
  #|           if (!fs.existsSync(abs) || fs.statSync(abs).isDirectory()) {
  #|             res.writeHead(404); res.end("Not Found"); return;
  #|           }
  #|           const ext = path.extname(abs).toLowerCase();
  #|           const stat = fs.statSync(abs);
  #|           const headers = { "Content-Type": MIME[ext] || "application/octet-stream", "Content-Length": stat.size };
  #|           if (rel === "web/index.html") {
  #|             headers["Content-Security-Policy"] = strictWebCsp;
  #|           } else if (rel === "index.html") {
  #|             headers["Content-Security-Policy"] = strictLauncherCsp;
  #|           }
  #|           res.writeHead(200, headers);
  #|           if (req.method === "HEAD") { res.end(); return; }
  #|           fs.createReadStream(abs).pipe(res);
  #|         });
  #|         server.on("error", reject);
  #|         server.listen(0, "127.0.0.1", () => {
  #|           const addr = server.address();
  #|           resolve({ server, port: addr.port, strictWebCsp, strictLauncherCsp });
  #|         });
  #|       });
  #|     }
  #|
  #|     function findChromiumBinary() {
  #|       const home = os.homedir();
  #|       const envBin = process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH || process.env.CHROMIUM_BIN;
  #|       const candidates = [];
  #|       if (envBin) candidates.push(envBin);
  #|       for (const base of [path.join(home, ".cache", "ms-playwright"), path.join(home, ".cache", "scrapling-browsers")]) {
  #|         if (fs.existsSync(base)) {
  #|           for (const entry of fs.readdirSync(base).sort().reverse()) {
  #|             if (entry.startsWith("chromium-")) {
  #|               candidates.push(path.join(base, entry, "chrome-linux-arm64", "chrome"));
  #|               candidates.push(path.join(base, entry, "chrome-linux", "chrome"));
  #|               candidates.push(path.join(base, entry, "chrome-linux64", "chrome"));
  #|             }
  #|           }
  #|         }
  #|       }
  #|       candidates.push("/usr/lib/chromium/chromium", "/usr/bin/chromium", "/usr/bin/chromium-browser", "/usr/bin/google-chrome");
  #|       return candidates.find((p) => p && fs.existsSync(p)) || null;
  #|     }
  #|
  #|     class CdpClient {
  #|       constructor(wsUrl) {
  #|         this.ws = new WebSocket(wsUrl);
  #|         this.nextId = 1;
  #|         this.pending = new Map();
  #|         this.listeners = new Map();
  #|         this.ready = new Promise((res, rej) => {
  #|           this.ws.addEventListener("open", res);
  #|           this.ws.addEventListener("error", rej);
  #|         });
  #|         this.ws.addEventListener("message", (ev) => {
  #|           const msg = JSON.parse(String(ev.data));
  #|           if (msg.id && this.pending.has(msg.id)) {
  #|             const { res, rej } = this.pending.get(msg.id);
  #|             this.pending.delete(msg.id);
  #|             if (msg.error) rej(new Error(msg.error.message || JSON.stringify(msg.error)));
  #|             else res(msg.result);
  #|           } else if (msg.method) {
  #|             const arr = this.listeners.get(msg.method);
  #|             if (arr) for (const fn of arr) fn(msg.params, msg.sessionId);
  #|           }
  #|         });
  #|       }
  #|       on(method, fn) {
  #|         if (!this.listeners.has(method)) this.listeners.set(method, []);
  #|         this.listeners.get(method).push(fn);
  #|       }
  #|       send(method, params = {}, sessionId = undefined) {
  #|         const id = this.nextId++;
  #|         const payload = sessionId ? { id, method, params, sessionId } : { id, method, params };
  #|         return new Promise((res, rej) => {
  #|           this.pending.set(id, { res, rej });
  #|           this.ws.send(JSON.stringify(payload));
  #|         });
  #|       }
  #|       close() {
  #|         try { this.ws.close(); } catch {}
  #|       }
  #|     }
  #|
  #|     async function launchChromiumCdp(bin) {
  #|       const proc = spawn(bin, [
  #|         "--headless=new",
  #|         "--no-sandbox",
  #|         "--disable-gpu-sandbox",
  #|         "--remote-debugging-port=0",
  #|         "--use-gl=angle",
  #|         "--use-angle=swiftshader",
  #|         "--enable-unsafe-swiftshader",
  #|         "--enable-webgl",
  #|         "--ignore-gpu-blocklist",
  #|         "about:blank",
  #|       ], { stdio: ["ignore", "pipe", "pipe"] });
  #|
  #|       const wsUrl = await new Promise((resolve, reject) => {
  #|         let buf = "";
  #|         const timer = setTimeout(() => reject(new Error("Chromium CDP startup timed out: " + buf.slice(0, 400))), 12000);
  #|         proc.stderr.on("data", (chunk) => {
  #|           buf += chunk.toString();
  #|           const m = buf.match(/DevTools listening on (ws:\\/\\/[^\\s]+)/);
  #|           if (m) { clearTimeout(timer); resolve(m[1]); }
  #|         });
  #|         proc.on("exit", (code) => { clearTimeout(timer); reject(new Error("Chromium exited early: " + code)); });
  #|       });
  #|       const cdp = new CdpClient(wsUrl);
  #|       await cdp.ready;
  #|       return { proc, cdp };
  #|     }
  #|
  #|     const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  #|
  #|     async function openPage(cdp, width = 1280, height = 720) {
  #|       const { targetId } = await cdp.send("Target.createTarget", { url: "about:blank" });
  #|       const { sessionId } = await cdp.send("Target.attachToTarget", { targetId, flatten: true });
  #|       await cdp.send("Page.enable", {}, sessionId);
  #|       await cdp.send("Runtime.enable", {}, sessionId);
  #|       await cdp.send("Network.enable", {}, sessionId);
  #|       await cdp.send("Page.addScriptToEvaluateOnNewDocument", {
  #|         source: "window.__SC_CSP_VIOLATIONS__ = []; document.addEventListener('securitypolicyviolation', (e) => { window.__SC_CSP_VIOLATIONS__.push({ directive: e.violatedDirective, effective: e.effectiveDirective, blocked: e.blockedURI, sample: e.sample || '' }); });",
  #|       }, sessionId);
  #|       await cdp.send("Emulation.setDeviceMetricsOverride", { width, height, deviceScaleFactor: 1, mobile: false }, sessionId);
  #|
  #|       const consoleErrors = [];
  #|       const pageErrors = [];
  #|       const badResponses = [];
  #|       const failedRequests = [];
  #|
  #|       cdp.on("Runtime.exceptionThrown", (p, sid) => {
  #|         if (sid === sessionId) pageErrors.push(p.exceptionDetails?.exception?.description || p.exceptionDetails?.text || "exception");
  #|       });
  #|       cdp.on("Runtime.consoleAPICalled", (p, sid) => {
  #|         if (sid === sessionId && p.type === "error") {
  #|           consoleErrors.push((p.args || []).map((a) => a.value ?? a.description ?? "").join(" "));
  #|         }
  #|       });
  #|       cdp.on("Network.responseReceived", (p, sid) => {
  #|         if (sid === sessionId && p.response && p.response.status >= 400) {
  #|           badResponses.push(p.response.status + " " + p.response.url);
  #|         }
  #|       });
  #|       cdp.on("Network.loadingFailed", (p, sid) => {
  #|         if (sid === sessionId && p.errorText && !p.errorText.includes("ERR_ABORTED")) {
  #|           failedRequests.push(p.errorText);
  #|         }
  #|       });
  #|
  #|       const evalJs = async (expression) => {
  #|         const r = await cdp.send("Runtime.evaluate", { expression, awaitPromise: true, returnByValue: true }, sessionId);
  #|         if (r.exceptionDetails) {
  #|           throw new Error("evalJs error: " + (r.exceptionDetails.exception?.description || r.exceptionDetails.text));
  #|         }
  #|         return r.result ? r.result.value : undefined;
  #|       };
  #|
  #|       const waitFor = async (expr, timeoutMs = 25000) => {
  #|         const deadline = Date.now() + timeoutMs;
  #|         while (Date.now() < deadline) {
  #|           const val = await evalJs(expr);
  #|           if (val) return val;
  #|           await sleep(100);
  #|         }
  #|         throw new Error("Timeout waiting for: " + expr);
  #|       };
  #|
  #|       const goto = async (url) => {
  #|         await cdp.send("Page.navigate", { url }, sessionId);
  #|         await waitFor("document.readyState === 'complete'", 15000);
  #|         await sleep(200);
  #|       };
  #|
  #|       const pressKey = async (code, key, modifiers = 0) => {
  #|         await cdp.send("Input.dispatchKeyEvent", { type: "rawKeyDown", code, key, modifiers }, sessionId);
  #|         await cdp.send("Input.dispatchKeyEvent", { type: "keyUp", code, key, modifiers }, sessionId);
  #|       };
  #|
  #|       const clickSelector = async (sel, { frame = null, shift = false } = {}) => {
  #|         const pt = await evalJs(\`(() => {
  #|           const frameSelector = \${JSON.stringify(frame)};
  #|           const frame = frameSelector && document.querySelector(frameSelector);
  #|           const doc = frame?.contentDocument ?? document;
  #|           const el = doc.querySelector(\${JSON.stringify(sel)});
  #|           if (!el) return null;
  #|           el.scrollIntoView({ block: "center", behavior: "instant" });
  #|           const r = el.getBoundingClientRect();
  #|           const offset = frame?.getBoundingClientRect();
  #|           return { x: (offset?.left ?? 0) + r.left + r.width / 2, y: (offset?.top ?? 0) + r.top + r.height / 2 };
  #|         })()\`);
  #|         if (!pt) throw new Error("clickSelector not found: " + sel);
  #|         await cdp.send("Input.dispatchMouseEvent", { type: "mousePressed", x: pt.x, y: pt.y, button: "left", clickCount: 1, modifiers: shift ? 8 : 0 }, sessionId);
  #|         await cdp.send("Input.dispatchMouseEvent", { type: "mouseReleased", x: pt.x, y: pt.y, button: "left", clickCount: 1, modifiers: shift ? 8 : 0 }, sessionId);
  #|       };
  #|
  #|       const close = async () => {
  #|         try { await cdp.send("Target.closeTarget", { targetId }); } catch {}
  #|       };
  #|
  #|       return { sessionId, evalJs, waitFor, goto, pressKey, clickSelector, close, consoleErrors, pageErrors, badResponses, failedRequests };
  #|     }
  #|
  #|     async function checkDefaultLaunch(page) {
  #|       const inGame = (fn, ...args) =>
  #|         "(" + fn + ")(document.getElementById('game-iframe').contentWindow"
  #|           + args.map((arg) => ", " + JSON.stringify(arg)).join("") + ")";
  #|       const read = (fn, ...args) => page.evalJs(inGame(fn, ...args));
  #|       const wait = (fn, ...args) => page.waitFor(inGame(fn, ...args));
  #|       const aimAt = (x, y, z) => read((win, x, y, z) => {
  #|         const game = win.__SELUNECRAFT__;
  #|         const state = game.getState();
  #|         const camera = game.getCamera();
  #|         const yaw = Math.atan2(x - state.x, z - state.z);
  #|         const pitch = Math.atan2(y - state.eyeY, Math.hypot(x - state.x, z - state.z));
  #|         const turn = Math.atan2(Math.sin(yaw - camera.targetYaw), Math.cos(yaw - camera.targetYaw));
  #|         const tilt = pitch - camera.targetPitch;
  #|         const steps = Math.ceil(Math.max(Math.abs(turn), Math.abs(tilt)) / 0.1) || 1;
  #|         // CDP sends unreliable movementX/Y under pointer lock. Only camera aim uses explicit PointerEvent deltas.
  #|         win.dispatchEvent(new win.PointerEvent("pointermove", { pointerId: 1 }));
  #|         for (let i = 0; i < steps; i++) {
  #|           win.dispatchEvent(new win.PointerEvent("pointermove", {
  #|             pointerId: 1,
  #|             movementX: Math.round(-turn / steps / 0.002),
  #|             movementY: Math.round(-tilt / steps / 0.002),
  #|           }));
  #|         }
  #|       }, x, y, z);
  #|
  #|       await page.clickSelector("#btn-launch-embed");
  #|       const launch = await wait(win => {
  #|         const game = win.__SELUNECRAFT__;
  #|         const state = game?.getState();
  #|         if (!game?.ready || win.document.querySelector("#hud-chunks")?.textContent.trim() !== "49 / 49") return;
  #|         return {
  #|           survival: state.mode === "survival",
  #|           autostart: win.document.querySelector("#title-overlay").classList.contains("hidden"),
  #|           inactiveSave: !game.getWorldEnteredOrLoaded(),
  #|           journey: state.progression,
  #|           title: win.document.querySelector("#journey-title")?.textContent.trim(),
  #|           journeyVisible: !win.document.querySelector("#journey")?.classList.contains("hidden"),
  #|           faultHooksAbsent: typeof win.__selunecraftFaultHooks === "undefined",
  #|         };
  #|       });
  #|       if (!launch.survival || !launch.autostart || !launch.inactiveSave)
  #|         throw new Error("Default embedded Survival did not passively enter the world: " + JSON.stringify(launch));
  #|       if (!launch.faultHooksAbsent)
  #|         throw new Error("Production bundle MUST NOT expose window.__selunecraftFaultHooks without ?selune_harness=1!");
  #|       if (!launch.journeyVisible || launch.journey?.stage !== "supplies" || launch.title !== "Prospector's Camp")
  #|         throw new Error("New Survival world has no journey HUD: " + JSON.stringify(launch));
  #|
  #|       const audioPromptHit = await read(win => {
  #|         const prompt = win.document.querySelector("#audio-unlock-banner");
  #|         const rect = prompt.getBoundingClientRect();
  #|         const hit = win.document.elementFromPoint(rect.left + rect.width / 2, rect.top + rect.height / 2);
  #|         return prompt.contains(hit);
  #|       });
  #|       if (!audioPromptHit) throw new Error("The embedded audio prompt cannot be clicked");
  #|       await page.clickSelector("#audio-unlock-banner", { frame: "#game-iframe" });
  #|       const audio = await wait(win => {
  #|         const audio = win.__selunecraftAudioDebug?.();
  #|         if (audio?.contextState === "running" && audio.loadedCues === 26
  #|           && audio.failedDecodeIds.length === 0
  #|           && ((audio.meters?.signalPresent && audio.meters.musicRms > 0.001) || audio.ostDeckPlaying)) return audio.meters;
  #|       });
  #|       await wait(win => win.document.pointerLockElement?.id === "gl-canvas");
  #|       const held = (win, gearId, action) => {
  #|         const render = win.__SELUNECRAFT__.getRenderStats();
  #|         return render?.heldGearId === gearId && render?.gearAction === action;
  #|       };
  #|       await wait(held, 12, "idle");
  #|       await page.clickSelector("#game-iframe");
  #|       await wait(held, 12, "attack");
  #|       await wait(held, 12, "idle");
  #|       await page.pressKey("Digit3", "3");
  #|       await wait(held, 2, "idle");
  #|       await page.pressKey("KeyQ", "q");
  #|       const droppedGear = await wait(win => win.__SELUNECRAFT__.getRenderStats()?.renderedGearDrops);
  #|
  #|       await page.pressKey("Digit4", "4");
  #|       await wait(held, 17, "idle");
  #|       await aimAt(56.5, 18.5, 59.5);
  #|       const target = await wait(win => {
  #|         const s = win.__SELUNECRAFT__.getState();
  #|         if (s.bx === 56 && s.by === 18 && s.bz === 59 && s.pz === 58) return s;
  #|       });
  #|       await page.pressKey("KeyP", "p");
  #|       await wait(held, 17, "use");
  #|       const torch = await wait((win, previousPlaced, previousStock) => {
  #|         const game = win.__SELUNECRAFT__;
  #|         const state = game.getState();
  #|         if (state.placed !== previousPlaced + 1 || state.selectedCount !== previousStock - 1) return;
  #|         const save = JSON.parse(game.buildSavePayload());
  #|         const voxel = (18 * 112 + 58) * 112 + 56;
  #|         return save.voxel_delta.find(([index, block]) => index === voxel && block === 21);
  #|       }, target.placed, target.selectedCount);
  #|       if (torch[2] !== 11) throw new Error("Torch did not attach to the north wall: " + JSON.stringify(torch));
  #|
  #|       await aimAt(launch.journey.x, launch.journey.y, launch.journey.z);
  #|       await wait((win, at) => {
  #|         const s = win.__SELUNECRAFT__.getState();
  #|         return s.bx === Math.floor(at.x) && s.by === Math.floor(at.y) && s.bz === Math.floor(at.z);
  #|       }, launch.journey);
  #|       await page.pressKey("KeyP", "p");
  #|       await wait(win => !win.document.pointerLockElement
  #|         && !win.document.querySelector("#screen-chest").classList.contains("hidden"));
  #|       const chestItems = await read(win =>
  #|         [...win.document.querySelectorAll("#chest-storage-grid button[title]")].map(el => el.title));
  #|       for (const item of ["Raw Moonsteel", "Coal", "Stick"]) {
  #|         const selector = '#chest-storage-grid button[title^="' + item + '"]';
  #|         await page.clickSelector(selector, { frame: "#game-iframe", shift: true });
  #|         await wait((win, selector) => !win.document.querySelector(selector), selector);
  #|       }
  #|       await page.clickSelector("#screen-chest [data-close-screen]", { frame: "#game-iframe" });
  #|       await wait(win => win.document.querySelector("#screen-chest").classList.contains("hidden"));
  #|       const smelt = await wait(win => {
  #|         const journey = win.__SELUNECRAFT__.getState().progression;
  #|         const hint = win.document.querySelector("#journey-hint")?.textContent.trim();
  #|         if (journey.stage === "smelt" && hint === journey.hint) return journey;
  #|       });
  #|
  #|       await read(win => win.document.exitPointerLock());
  #|       await page.evalJs("document.getElementById('btn-stage-exit').click()");
  #|       return { launch, audio, droppedGear, torch, chestItems, smelt };
  #|     }
  #|
  #|     async function run() {
  #|       const { server, port, strictWebCsp, strictLauncherCsp } = await startServer(GAME_DIR);
  #|       const cspHasNoUnsafe = !strictWebCsp.includes("unsafe-") && !strictLauncherCsp.includes("unsafe-");
  #|       let browserProc = null;
  #|       let cdp = null;
  #|       try {
  #|         const baseUrl = "http://127.0.0.1:" + port;
  #|         const manifest = JSON.parse(fs.readFileSync(path.join(GAME_DIR, "web", "audio", "manifest.json"), "utf8"));
  #|         const cueEntries = Object.values(manifest.cues || {});
  #|
  #|         // 1. Verify HTTP 200 for core assets + all 26 MP3 cues
  #|         const staticAssets = [
  #|           "index.html", "launcher.css", "launcher.js",
  #|           "web/index.html", "web/styles.css", "web/atlas.js", "web/audio.js",
  #|           "web/webgl.js", "web/ui.js", "web/main.js",
  #|           "web/selunecraft_mbt.mjs", "web/selunecraft_wasm_gc.wasm",
  #|           "web/audio/manifest.json",
  #|           "assets/selunecraft-logo.png", "assets/selunecraft-icon.png",
  #|           "assets/selunecraft-v2-keyart.png",
  #|           "assets/biome-moonmeadow.png",
  #|           "assets/biome-silverpine.png",
  #|           "assets/biome-starlight-canyon.png",
  #|         ];
  #|         for (const rel of staticAssets) {
  #|           const resp = await fetch(baseUrl + "/" + rel);
  #|           if (resp.status !== 200) throw new Error("HTTP " + resp.status + " for " + rel);
  #|         }
  #|         let mp3HttpOk = 0;
  #|         for (const cue of cueEntries) {
  #|           const resp = await fetch(baseUrl + "/web/audio/" + cue.filename);
  #|           const buf = await resp.arrayBuffer();
  #|           if (resp.status !== 200 || buf.byteLength !== cue.bytes) {
  #|             throw new Error("MP3 HTTP mismatch for " + cue.filename + ": status=" + resp.status + " len=" + buf.byteLength);
  #|           }
  #|           mp3HttpOk++;
  #|         }
  #|
  #|         // 2. Launch headless Chromium WebGL2
  #|         const bin = findChromiumBinary();
  #|         if (!bin) throw new Error("No Chromium binary found on machine");
  #|         const launched = await launchChromiumCdp(bin);
  #|         browserProc = launched.proc;
  #|         cdp = launched.cdp;
  #|
  #|         // --- Check A: SelûneCraft v2 HTML Launcher (index.html) ---
  #|         const pLaunch = await openPage(cdp, 1280, 800);
  #|         await pLaunch.goto(baseUrl + "/index.html");
  #|         const defaultLaunch = await checkDefaultLaunch(pLaunch);
  #|         const launcherMetrics = await pLaunch.evalJs(\`(() => {
  #|           const imgs = Array.from(document.querySelectorAll("img"));
  #|           const brokenImgs = imgs.filter((i) => !i.complete || i.naturalWidth === 0).map((i) => i.getAttribute("src"));
  #|           const deskOverflow = document.documentElement.scrollWidth > document.documentElement.clientWidth;
  #|           const badges = document.querySelectorAll(".v2-badge").length;
  #|           const hasAudioShowcase = Boolean(document.querySelector(".audio-showcase"));
  #|           const theme0 = document.documentElement.getAttribute("data-theme");
  #|           document.getElementById("theme-toggle").click();
  #|           const theme1 = document.documentElement.getAttribute("data-theme");
  #|           const themeLs = localStorage.getItem("selunecraft-launcher-theme");
  #|           document.getElementById("theme-toggle").click();
  #|           const theme2 = document.documentElement.getAttribute("data-theme");
  #|
  #|           document.querySelector('[data-seed-preset="1337"]').click();
  #|           const cr = document.querySelector('input[name="mode"][value="creative"]');
  #|           cr.checked = true; cr.dispatchEvent(new Event("change", { bubbles: true }));
  #|           const df = document.querySelector('input[name="difficulty"][value="astral"]');
  #|           df.checked = true; df.dispatchEvent(new Event("change", { bubbles: true }));
  #|           const td = document.querySelector('input[name="tod"][value="twilight"]');
  #|           td.checked = true; td.dispatchEvent(new Event("change", { bubbles: true }));
  #|           const bn = document.getElementById("opt-bench");
  #|           bn.checked = true; bn.dispatchEvent(new Event("change", { bubbles: true }));
  #|
  #|           const computedUrl = document.getElementById("launch-url-preview").textContent.trim();
  #|           const tabHref = document.getElementById("btn-launch-tab").getAttribute("href");
  #|           return { imgCount: imgs.length, brokenImgs, deskOverflow, badges, hasAudioShowcase, themeCycle: [theme0, theme1, theme2], themeLs, computedUrl, tabHref, gameUrl: document.body.dataset.gameUrl };
  #|         })()\`);
  #|
  #|         // Mobile 375x812 overflow check
  #|         await cdp.send("Emulation.setDeviceMetricsOverride", { width: 375, height: 812, deviceScaleFactor: 1, mobile: true }, pLaunch.sessionId);
  #|         await sleep(120);
  #|         const mobOverflow = await pLaunch.evalJs("document.documentElement.scrollWidth > document.documentElement.clientWidth");
  #|         await cdp.send("Emulation.setDeviceMetricsOverride", { width: 1280, height: 800, deviceScaleFactor: 1, mobile: false }, pLaunch.sessionId);
  #|         await sleep(80);
  #|
  #|         // Embedded stage mount & exit
  #|         await pLaunch.evalJs("document.getElementById('btn-launch-embed').click()");
  #|         await pLaunch.waitFor("(() => { const sh = document.getElementById('stage-shell'); const f = document.getElementById('game-iframe'); const c = f && f.contentDocument && f.contentDocument.getElementById('gl-canvas'); return sh && !sh.hidden && c && c.width > 0 && c.height > 0; })()", 20000);
  #|         await pLaunch.evalJs("document.getElementById('btn-stage-exit').click()");
  #|         const stageClosed = await pLaunch.evalJs("document.getElementById('stage-shell').hidden === true");
  #|         const launcherCsp = await pLaunch.evalJs("(window.__SC_CSP_VIOLATIONS__ || []).slice()");
  #|         await pLaunch.close();
  #|
  #|         // --- Check B: SelûneCraft v2 Game (web/index.html) ---
  #|         const pGame = await openPage(cdp, 1280, 720);
  #|         await pGame.goto(baseUrl + "/web/index.html");
  #|         await pGame.waitFor("document.getElementById('hud-chunks')?.textContent?.trim() === '49 / 49'", 25000);
  #|
  #|         // Verify World Creation controls, 4 biome/keyart thumbnails & enter world via trusted gesture
  #|         const prePlay = await pGame.evalJs(\`(() => {
  #|           const imgs = Array.from(document.querySelectorAll("#title-overlay img"));
  #|           const brokenImgs = imgs.filter((i) => !i.complete || i.naturalWidth === 0).map((i) => i.getAttribute("src"));
  #|           return {
  #|             btnEnabled: !document.getElementById("btn-play").disabled,
  #|             backLink: document.getElementById("back-docs-link").getAttribute("href"),
  #|             presetCount: document.querySelectorAll("[data-seed-preset]").length,
  #|             artImgCount: imgs.length,
  #|             brokenArtImgs: brokenImgs,
  #|             hasSurvivalBtn: Boolean(document.getElementById("mode-survival-btn")),
  #|             hasCreativeBtn: Boolean(document.getElementById("mode-creative-btn")),
  #|             hasSettingsSliders: Boolean(document.getElementById("opt-fov") && document.getElementById("opt-render-dist") && document.getElementById("opt-vol-master") && document.getElementById("opt-vol-music") && document.getElementById("opt-vol-ambience") && document.getElementById("opt-vol-sfx")),
  #|           };
  #|         })()\`);
  #|
  #|         // Real trusted CDP click on Enter World under normal Chromium autoplay enforcement!
  #|         await pGame.clickSelector("#btn-play");
  #|         await sleep(250);
  #|         const overlayHidden = await pGame.evalJs("document.getElementById('title-overlay').classList.contains('hidden')");
  #|         await pGame.waitFor("(() => { const d = window.__selunecraftAudioDebug?.(); return d && d.manifestLoaded && d.contextState === 'running' && d.loadedCues >= 26 && d.failedDecodeIds.length === 0 && ((d.meters && d.meters.signalPresent) || d.ostDeckPlaying) && (d.ostDeckPlaying || (d.meters && d.meters.musicRms > 0.001)); })()", 15000);
  #|         await sleep(120);
  #|         const audioDebug = await pGame.evalJs("window.__selunecraftAudioDebug()");
  #|
  #|         // Verify W + look zero-lag continuity (both pointer-locked and unlocked drag paths) and KeyT repeat guard
  #|         const lookMoveBefore = await pGame.evalJs("({ st: window.__SELUNECRAFT__.getState(), cam: window.__SELUNECRAFT__.getCamera() })");
  #|         await pGame.evalJs(\`(() => {
  #|           const c = document.getElementById("gl-canvas");
  #|           window.dispatchEvent(new KeyboardEvent("keydown", { code: "KeyW", key: "w", bubbles: true }));
  #|           if (document.pointerLockElement === c) {
  #|             // First sample clears pointer-lock acquisition grace flag; subsequent samples apply 1:1
  #|             window.dispatchEvent(new PointerEvent("pointermove", { pointerId: 1, movementX: 0, movementY: 0, bubbles: true }));
  #|             window.dispatchEvent(new PointerEvent("pointermove", { pointerId: 1, movementX: 45, movementY: -15, bubbles: true }));
  #|             window.dispatchEvent(new PointerEvent("pointermove", { pointerId: 1, movementX: 45, movementY: -10, bubbles: true }));
  #|           } else {
  #|             c.dispatchEvent(new PointerEvent("pointerdown", { pointerId: 1, button: 2, buttons: 2, clientX: 600, clientY: 360, bubbles: true }));
  #|             window.dispatchEvent(new PointerEvent("pointermove", { pointerId: 1, buttons: 2, clientX: 640, clientY: 345, bubbles: true }));
  #|             window.dispatchEvent(new PointerEvent("pointermove", { pointerId: 1, buttons: 2, clientX: 680, clientY: 335, bubbles: true }));
  #|           }
  #|         })()\`);
  #|         // Sample the simulation after it consumes input. Software WebGL may delay the next frame.
  #|         await pGame.waitFor("(() => {" +
  #|           "const game = window.__SELUNECRAFT__, st = game.getState(), cam = game.getCamera();" +
  #|           "return Math.hypot(st.x - " + lookMoveBefore.st.x + ", st.z - " + lookMoveBefore.st.z + ") > 0.05" +
  #|           " && Math.abs(cam.yaw - " + lookMoveBefore.cam.yaw + ") > 0.05" +
  #|           " && Math.abs(cam.yaw - cam.targetYaw) < 1e-6; })()", 4000);
  #|         const lookMoveDuring = await pGame.evalJs("({ st: window.__SELUNECRAFT__.getState(), cam: window.__SELUNECRAFT__.getCamera() })");
  #|         // Fire 1 initial KeyT + 3 auto-repeat KeyT events: must flip sky ONCE (to ASTRAL MIDNIGHT)
  #|         await pGame.evalJs(\`(() => {
  #|           window.dispatchEvent(new KeyboardEvent("keydown", { code: "KeyT", key: "t", repeat: false, bubbles: true }));
  #|           window.dispatchEvent(new KeyboardEvent("keydown", { code: "KeyT", key: "t", repeat: true, bubbles: true }));
  #|           window.dispatchEvent(new KeyboardEvent("keydown", { code: "KeyT", key: "t", repeat: true, bubbles: true }));
  #|           window.dispatchEvent(new KeyboardEvent("keydown", { code: "KeyT", key: "t", repeat: true, bubbles: true }));
  #|           window.dispatchEvent(new KeyboardEvent("keyup", { code: "KeyT", key: "t", bubbles: true }));
  #|           window.dispatchEvent(new PointerEvent("pointerup", { pointerId: 1, button: 2, bubbles: true }));
  #|           window.dispatchEvent(new KeyboardEvent("keyup", { code: "KeyW", key: "w", bubbles: true }));
  #|         })()\`);
  #|         await sleep(180);
  #|         const afterToggle = await pGame.evalJs(\`({
  #|           sky: document.getElementById("hud-sky").textContent.trim(),
  #|           cam: window.__SELUNECRAFT__.getCamera(),
  #|           audio: window.__selunecraftAudioDebug(),
  #|         })\`);
  #|         // Flip sky back to DAY so the later explicit KeyT check below verifies DAY -> ASTRAL MIDNIGHT cleanly
  #|         await pGame.pressKey("KeyT", "t");
  #|         await sleep(120);
  #|
  #|         // Open Inventory (E) -> verify 2x2 craft grid + 27 backpack + 9 hotbar -> Esc close
  #|         await pGame.pressKey("KeyE", "e");
  #|         await sleep(120);
  #|         // Sticks and planks share a world tile. Check the browser's crafting icon path,
  #|         // plus Survival Depth shared-block items (half blocks and starroot cuttings).
  #|         const stickIconsOk = await pGame.evalJs(\`(async () => {
  #|           const { renderItemIconDataUrl } = await import('./atlas.js');
  #|           const engine = await import('./selunecraft_mbt.mjs?stick-crafting-test');
  #|           engine.mc_load(JSON.stringify({schema: 'selunecraft-save/2', mode: 'survival',
  #|             seed: '42', craft_grid: [[0, 'planks', 1], [2, 'planks', 1]]}));
  #|           const inventory = () => JSON.parse(engine.mc_ui_frame_vm('inventory', 0, 0, 0, false, '')).inventory;
  #|           const {craftGrid, craftPreview} = inventory();
  #|           const icon = slot => renderItemIconDataUrl(null, slot);
  #|           const preview = icon(craftPreview);
  #|           if (craftPreview.id !== 'stick' || preview === icon(craftGrid[0]) || engine.mc_craft_confirm(2) !== 4) return false;
  #|           const sticks = inventory().hotbar.find(slot => slot.id === 'stick');
  #|           const slabUrl = icon({ blockId: 14, tile: 16, id: 'moonwood_slab' });
  #|           const planksUrl = icon({ blockId: 14, tile: 16, id: 'planks' });
  #|           const cuttingUrl = icon({ blockId: 30, tile: 42, id: 'starroot_cutting' });
  #|           const starrootBlockUrl = icon({ blockId: 30, tile: 42, id: 'starroot_block' });
  #|           return sticks?.count === 4 && preview.startsWith('data:image/png') && icon(sticks) === preview &&
  #|             slabUrl.startsWith('data:image/png') && slabUrl !== planksUrl &&
  #|             cuttingUrl.startsWith('data:image/png') && cuttingUrl !== starrootBlockUrl;
  #|         })()\`);
  #|         if (!stickIconsOk) throw new Error("Crafting sticks, slabs, and cuttings must show distinct icons in preview and inventory");
  #|         const invCheck = await pGame.evalJs(\`(() => ({
  #|           open: !document.getElementById("screen-inventory").classList.contains("hidden"),
  #|           craft2x2: document.querySelectorAll("#inv-craft-grid .inv-slot").length,
  #|           backpack: document.querySelectorAll("#inv-backpack-grid .inv-slot").length,
  #|           hotbar: document.querySelectorAll("#inv-hotbar-grid .inv-slot").length,
  #|         }))()\`);
  #|         await pGame.pressKey("Escape", "Escape");
  #|         await sleep(120);
  #|         const invClosed = await pGame.evalJs("document.getElementById('screen-inventory').classList.contains('hidden')");
  #|
  #|         // R guard toast routed through unified Jenevelle kit Toast queue without regenerating seed (SCJ-015)
  #|         const seedBeforeR = await pGame.evalJs("document.getElementById('hud-seed').textContent.trim()");
  #|         await pGame.pressKey("KeyR", "r");
  #|         await sleep(120);
  #|         const seedAfterR = await pGame.evalJs("document.getElementById('hud-seed').textContent.trim()");
  #|         const rToast = await pGame.evalJs("document.getElementById('sc-toast-region')?.textContent?.trim() || ''");
  #|         const legacyHudToastHidden = await pGame.evalJs("Boolean(document.getElementById('hud-toast')?.classList.contains('hidden'))");
  #|
  #|         // Bench Drawer (B) + 5x median micro-bench
  #|         await pGame.pressKey("KeyB", "b");
  #|         await sleep(320);
  #|         const benchOpen = await pGame.evalJs("!document.getElementById('bench-drawer').classList.contains('collapsed')");
  #|         await pGame.evalJs("document.getElementById('btn-run-microbench').click()");
  #|         await pGame.waitFor("Boolean(document.getElementById('microbench-out')?.getAttribute('data-json'))", 10000);
  #|         const microData = await pGame.evalJs("JSON.parse(document.getElementById('microbench-out').getAttribute('data-json'))");
  #|
  #|         // Toggle Day <-> Astral Midnight (T) + Select Slot 7 (Starlight Glass)
  #|         await pGame.pressKey("KeyT", "t");
  #|         await sleep(200);
  #|         const skyText = await pGame.evalJs("document.getElementById('hud-sky').textContent.trim()");
  #|         await pGame.pressKey("Digit7", "7");
  #|         await sleep(120);
  #|         const hotbarLabel = await pGame.evalJs("document.getElementById('hotbar-label').textContent.trim()");
  #|
  #|         // Vitals, lunar phase, WebGL2 stats, save schema, IndexedDB commit & strict CSP check
  #|         const gameHud = await pGame.evalJs(\`(async () => {
  #|           const c = document.getElementById("gl-canvas");
  #|           const save = JSON.parse(window.__SELUNECRAFT__.buildSavePayload());
  #|           await window.__SELUNECRAFT_MBT__.waitStoreReady();
  #|           const saveRaw = await window.__SELUNECRAFT__.saveWorld();
  #|           const saveRes = typeof saveRaw === "string" ? JSON.parse(saveRaw) : saveRaw;
  #|           const listed = JSON.parse(await window.__SELUNECRAFT_MBT__.listWorldsAsync());
  #|           return {
  #|             chunks: document.getElementById("hud-chunks").textContent.trim(),
  #|             quads: document.getElementById("hud-quads").textContent.trim(),
  #|             glassQuads: Number(c.getAttribute("data-glass-quads") || 0),
  #|             passCount: Number(c.getAttribute("data-pass-count") || 0),
  #|             eyeInWaterExported: c.getAttribute("data-eye-in-water-exported") === "true",
  #|             heartsCount: document.querySelectorAll("#vitals-hearts .vital-icon").length,
  #|             hungerCount: document.querySelectorAll("#vitals-hunger .vital-icon").length,
  #|             lunarName: document.getElementById("hud-lunar-name").textContent.trim(),
  #|             saveSchema: save.schema,
  #|             saveStored: Boolean(saveRes?.ok && saveRes?.rev >= 1 && (listed?.slots || []).some((s) => s.id === saveRes.worldId)),
  #|             savedWorldId: saveRes?.worldId || "",
  #|             noInjectedStyle: !document.getElementById("selunecraft-mbt-styles"),
  #|             cspViolations: (window.__SC_CSP_VIOLATIONS__ || []).slice(),
  #|           };
  #|         })()\`);
  #|         await pGame.close();
  #|
  #|         // --- Check C: URL Query Param Contract & Passive Autostart IndexedDB Protection ---
  #|         const pQuery = await openPage(cdp, 1280, 720);
  #|         await pQuery.goto(baseUrl + "/web/index.html?seed=77&mode=creative&tod=night&bench=1&autostart=1");
  #|         await pQuery.waitFor("document.getElementById('hud-chunks')?.textContent?.trim() === '49 / 49'", 25000);
  #|         await pQuery.evalJs("window.__SELUNECRAFT_MBT__.waitStoreReady()");
  #|         await sleep(150);
  #|         const queryCheck = await pQuery.evalJs(\`(async () => {
  #|           const beforeSlots = JSON.parse(await window.__SELUNECRAFT_MBT__.listWorldsAsync()).slots || [];
  #|           // Passive autostart must NOT write on pagehide before player interaction
  #|           window.dispatchEvent(new PageTransitionEvent("pagehide"));
  #|           await new Promise((r) => setTimeout(r, 120));
  #|           const afterPassiveSlots = JSON.parse(await window.__SELUNECRAFT_MBT__.listWorldsAsync()).slots || [];
  #|           return {
  #|             seed: document.getElementById("hud-seed").textContent.trim(),
  #|             sky: document.getElementById("hud-sky").textContent.trim(),
  #|             mode: document.getElementById("hud-mode").textContent.trim(),
  #|             drawer: !document.getElementById("bench-drawer").classList.contains("collapsed"),
  #|             autostart: document.getElementById("title-overlay").classList.contains("hidden"),
  #|             passiveAutosaveArmed: window.__SELUNECRAFT__.getWorldEnteredOrLoaded(),
  #|             passiveNoWrite: afterPassiveSlots.length === beforeSlots.length && !afterPassiveSlots.some((s) => s.seed === "77"),
  #|           };
  #|         })()\`);
  #|         await pQuery.clickSelector("#gl-canvas");
  #|         queryCheck.canvasAudioUnlocked = await pQuery.waitFor(
  #|           "(() => { const audio = window.__selunecraftAudioDebug?.(); return audio?.contextState === 'running' && ((audio.meters?.signalPresent && audio.meters.musicRms > 0.001) || audio.ostDeckPlaying); })()",
  #|           15000,
  #|         );
  #|         queryCheck.preservedSave = await pQuery.evalJs(\`(async () => {
  #|           const savedId = \${JSON.stringify(gameHud.savedWorldId)};
  #|           const beforeList = JSON.parse(await window.__SELUNECRAFT_MBT__.listWorldsAsync()).slots || [];
  #|           const beforeSlot = beforeList.find((s) => s.id === savedId);
  #|           if (!beforeSlot || beforeSlot.seed === "77" || !window.__SELUNECRAFT__.getWorldEnteredOrLoaded()) return false;
  #|           window.dispatchEvent(new PageTransitionEvent("pagehide"));
  #|           await new Promise((r) => setTimeout(r, 150));
  #|           window.__SELUNECRAFT__.showPauseOverlay();
  #|           const afterList = JSON.parse(await window.__SELUNECRAFT_MBT__.listWorldsAsync()).slots || [];
  #|           const afterSlot = afterList.find((s) => s.id === savedId);
  #|           return Boolean(afterSlot) && afterSlot.worldHash === beforeSlot.worldHash &&
  #|             afterSlot.rev === beforeSlot.rev &&
  #|             !document.getElementById("btn-resume-save").classList.contains("hidden");
  #|         })()\`);
  #|         const queryCsp = await pQuery.evalJs("(window.__SC_CSP_VIOLATIONS__ || []).slice()");
  #|         await pQuery.close();
  #|
  #|         // --- Check D: IndexedDB Persistence, Reload, Two-Tab CAS Conflict, Offline & SHA-256 Backup ---
  #|         const pIdbA = await openPage(cdp, 1280, 720);
  #|         await pIdbA.goto(baseUrl + "/web/index.html");
  #|         await pIdbA.waitFor("document.getElementById('hud-chunks')?.textContent?.trim() === '49 / 49'", 25000);
  #|         await pIdbA.evalJs("window.__SELUNECRAFT_MBT__.waitStoreReady()");
  #|         await pIdbA.clickSelector("#btn-play");
  #|         await sleep(200);
  #|         const idbSaved1 = await pIdbA.evalJs(\`(async () => {
  #|           // Make a real gameplay edit (switch to torch slot 4, drop/modify or place) and save to IDB
  #|           window.__SELUNECRAFT_MBT__.setWorldIdentityForTest(JSON.stringify({ worldId: "w-e2e-cas", worldName: "Shrine Keep" }));
  #|           window.__SELUNECRAFT__.breakBlock();
  #|           const diagBefore = JSON.parse(window.__SELUNECRAFT_MBT__.hostDiagnostics());
  #|           const res = JSON.parse(await window.__SELUNECRAFT_MBT__.saveWorldAsync("manual"));
  #|           const diagAfter = JSON.parse(window.__SELUNECRAFT_MBT__.hostDiagnostics());
  #|           const storage = JSON.parse(await window.__SELUNECRAFT_MBT__.storageStatusAsync());
  #|           return { res, diagBefore, diagAfter, storage };
  #|         })()\`);
  #|         // Reload Tab A and click Resume Saved World (verifying trusted gesture AudioContext unlock + full state restore!)
  #|         await pIdbA.goto(baseUrl + "/web/index.html");
  #|         await pIdbA.waitFor("document.getElementById('hud-chunks')?.textContent?.trim() === '49 / 49'", 25000);
  #|         await pIdbA.evalJs("window.__SELUNECRAFT_MBT__.waitStoreReady()");
  #|         await pIdbA.waitFor("!document.getElementById('btn-resume-save').classList.contains('hidden')", 10000);
  #|         await pIdbA.clickSelector("#btn-resume-save");
  #|         await pIdbA.waitFor("JSON.parse(window.__SELUNECRAFT_MBT__.hostDiagnostics()).worldId === 'w-e2e-cas' && document.getElementById('title-overlay').classList.contains('hidden')", 15000);
  #|         await pIdbA.waitFor("window.__selunecraftAudioDebug?.()?.contextState === 'running'", 15000);
  #|         const idbReloaded = await pIdbA.evalJs("JSON.parse(window.__SELUNECRAFT_MBT__.hostDiagnostics())");
  #|
  #|         // Open Tab B on same origin with a BroadcastChannel drop interceptor (SCJ-005),
  #|         // load w-e2e-cas at current rev, drop BC notice delivery in Tab B while Tab A commits next rev,
  #|         // verify Tab B receives 0 notices AND its stale write is rejected by IndexedDB ThenStep CAS!
  #|         const pIdbB = await openPage(cdp, 1280, 720);
  #|         await cdp.send("Page.addScriptToEvaluateOnNewDocument", {
  #|           source: "(() => { const OrigBC = window.BroadcastChannel; if (!OrigBC) return; window.__SC_DROP_BC__ = false; window.__SC_DROPPED_BC_COUNT__ = 0; window.BroadcastChannel = class extends OrigBC { addEventListener(type, listener, opts) { if (type === 'message' && typeof listener === 'function') { return super.addEventListener(type, (ev) => { if (window.__SC_DROP_BC__) { window.__SC_DROPPED_BC_COUNT__++; return; } return listener.call(this, ev); }, opts); } return super.addEventListener(type, listener, opts); } set onmessage(fn) { super.onmessage = fn ? (ev) => { if (window.__SC_DROP_BC__) { window.__SC_DROPPED_BC_COUNT__++; return; } return fn.call(this, ev); } : null; } }; })();",
  #|         }, pIdbB.sessionId);
  #|         await pIdbB.goto(baseUrl + "/web/index.html");
  #|         await pIdbB.waitFor("document.getElementById('hud-chunks')?.textContent?.trim() === '49 / 49'", 25000);
  #|         await pIdbB.evalJs("window.__SELUNECRAFT_MBT__.waitStoreReady()");
  #|         await sleep(150);
  #|         const tabBLoad1 = await pIdbB.evalJs(\`(async () => JSON.parse(await window.__SELUNECRAFT_MBT__.loadWorldAsync(JSON.stringify({ worldId: "w-e2e-cas", enter: false }))))()\`);
  #|         const remoteBeforeDrop = await pIdbB.evalJs("(() => { window.__SC_DROP_BC__ = true; window.__SC_DROPPED_BC_COUNT__ = 0; return JSON.parse(window.__SELUNECRAFT_MBT__.hostDiagnostics()).remoteRevisionEvents; })()");
  #|         const tabASave2 = await pIdbA.evalJs(\`(async () => JSON.parse(await window.__SELUNECRAFT_MBT__.saveWorldAsync("manual")))()\`);
  #|         await sleep(220);
  #|         const expectedStaleRev = tabBLoad1.rev | 0;
  #|         const tabBReconcile = await pIdbB.evalJs(\`(async () => {
  #|           const droppedNoticeCount = window.__SC_DROPPED_BC_COUNT__ || 0;
  #|           const remoteAfterDrop = JSON.parse(window.__SELUNECRAFT_MBT__.hostDiagnostics()).remoteRevisionEvents;
  #|           // Attempt stale write from Tab B's actual stale local saveRev BEFORE reconciling -> ThenStep CAS MUST reject!
  #|           const staleRes = JSON.parse(await window.__SELUNECRAFT_MBT__.saveWorldAsync(JSON.stringify({ force: true, viaMenu: true })));
  #|           window.__SELUNECRAFT_MBT__.openMenuModal("worlds");
  #|           const conflictBanner = Boolean(document.getElementById("sc-save-conflict-banner"));
  #|           window.__SELUNECRAFT_MBT__.closeMenuModals();
  #|           // Re-enable BC and reconcile directory on focus -> sees Tab A's committed rev!
  #|           window.__SC_DROP_BC__ = false;
  #|           const rec = JSON.parse(await window.__SELUNECRAFT_MBT__.reconcileOnFocusAsync());
  #|           const slotAfter = (rec.directory?.slots || []).find((s) => s.id === "w-e2e-cas");
  #|           // Export in-memory SHA-256 backup, test corrupt rejection, and re-import valid backup + legacy JSON
  #|           const exp = await window.__SELUNECRAFT_MBT__.exportWorldAsync(JSON.stringify({ worldId: "w-e2e-cas", inMemory: true, download: false }));
  #|           const magic = String.fromCharCode(...Array.from(exp.bytes.slice(0, 5)));
  #|           const corrupt = new Uint8Array(exp.bytes);
  #|           corrupt[corrupt.length - 1] ^= 0xff;
  #|           const corruptRes = JSON.parse(await window.__SELUNECRAFT_MBT__.importWorldBackupAsync(corrupt, JSON.stringify({ loadAfter: false })));
  #|           const importRes = JSON.parse(await window.__SELUNECRAFT_MBT__.importWorldBackupAsync(exp.bytes, JSON.stringify({ loadAfter: true })));
  #|           const afterImportDiag = JSON.parse(window.__SELUNECRAFT_MBT__.hostDiagnostics());
  #|           const legacyJson = window.__SELUNECRAFT__.buildSavePayload();
  #|           const legacyRes = JSON.parse(await window.__SELUNECRAFT_MBT__.importWorldBackupAsync(legacyJson, JSON.stringify({ loadAfter: false })));
  #|           return {
  #|             droppedNoticeOk: droppedNoticeCount >= 1 && remoteAfterDrop === \${remoteBeforeDrop},
  #|             droppedNoticeCount,
  #|             reconciledRev: slotAfter?.rev || 0,
  #|             staleRes,
  #|             conflictBanner,
  #|             exportOk: Boolean(exp.ok && exp.sha256?.length === 64 && magic === "SLNBK" && exp.bytes.length > 64),
  #|             corruptRejected: corruptRes.ok === false,
  #|             importRes,
  #|             importHashMatches: importRes.ok && afterImportDiag.worldHash === exp.worldHash && importRes.worldId !== "w-e2e-cas",
  #|             legacyImportOk: legacyRes.ok === true && legacyRes.sourceFormat === "selunecraft-save/2",
  #|           };
  #|         })()\`);
  #|
  #|         // Offline save + real UI #btn-resume-save click on Tab A while network is disabled (SCJ-006, SCJ-010)
  #|         await cdp.send("Network.emulateNetworkConditions", { offline: true, latency: 0, downloadThroughput: 0, uploadThroughput: 0 }, pIdbA.sessionId);
  #|         const expectedOfflineRev = (tabASave2.rev | 0) + 1;
  #|         const offlineSavePrep = await pIdbA.evalJs(\`(async () => {
  #|           const s = JSON.parse(await window.__SELUNECRAFT_MBT__.saveWorldAsync("force"));
  #|           const diagAfterSave = JSON.parse(window.__SELUNECRAFT_MBT__.hostDiagnostics());
  #|           window.__SELUNECRAFT__.showPauseOverlay(true);
  #|           window.__SELUNECRAFT_MBT__.setWorldIdentityForTest(JSON.stringify({ worldId: "w-offline-temp", worldName: "Temp", saveRev: 0 }));
  #|           window.__SC_RESUME_GESTURE_LOCK_REQUESTED__ = false;
  #|           return { saveOk: s.ok === true && s.rev === \${expectedOfflineRev}, savedHash: diagAfterSave.worldHash, s };
  #|         })()\`);
  #|         await pIdbA.waitFor("!document.getElementById('btn-resume-save').classList.contains('hidden')", 8000);
  #|         await pIdbA.clickSelector("#btn-resume-save");
  #|         await pIdbA.waitFor("JSON.parse(window.__SELUNECRAFT_MBT__.hostDiagnostics()).worldId === 'w-e2e-cas' && document.getElementById('title-overlay').classList.contains('hidden')", 15000);
  #|         const offlineResumeAfter = await pIdbA.evalJs("({ diag: JSON.parse(window.__SELUNECRAFT_MBT__.hostDiagnostics()), syncLockRequested: Boolean(window.__SC_RESUME_GESTURE_LOCK_REQUESTED__) })");
  #|         const offlineCheck = {
  #|           saveOk: offlineSavePrep.saveOk,
  #|           loadOk: offlineResumeAfter.diag.worldId === "w-e2e-cas" && offlineResumeAfter.diag.saveRev === expectedOfflineRev && offlineResumeAfter.diag.worldHash === offlineSavePrep.savedHash && offlineResumeAfter.syncLockRequested === true,
  #|           s: offlineSavePrep.s,
  #|           resumeDiag: offlineResumeAfter,
  #|         };
  #|         await cdp.send("Network.emulateNetworkConditions", { offline: false, latency: 0, downloadThroughput: -1, uploadThroughput: -1 }, pIdbA.sessionId);
  #|         const idbCspA = await pIdbA.evalJs("(window.__SC_CSP_VIOLATIONS__ || []).slice()");
  #|         const idbCspB = await pIdbB.evalJs("(window.__SC_CSP_VIOLATIONS__ || []).slice()");
  #|         await pIdbB.close();
  #|         await pIdbA.close();
  #|
  #|         // --- Check E: Accessible Jenevelle Dialog / FocusTrap / Tabs / Menu / Toast / Inert / XSS / Remount ---
  #|         const pWidgets = await openPage(cdp, 1280, 720);
  #|         await pWidgets.goto(baseUrl + "/web/index.html");
  #|         await pWidgets.waitFor("document.getElementById('hud-chunks')?.textContent?.trim() === '49 / 49'", 25000);
  #|         await pWidgets.evalJs("window.__SELUNECRAFT_MBT__.waitStoreReady()");
  #|         const xssPayload = "<img src=x onerror=alert(1)> Astral Base";
  #|         await pWidgets.evalJs(\`(async () => {
  #|           window.__SELUNECRAFT_MBT__.setWorldIdentityForTest(JSON.stringify({ worldId: "w-xss-test", worldName: \${JSON.stringify(xssPayload)}, saveRev: 0 }));
  #|           await window.__SELUNECRAFT_MBT__.saveWorldAsync("force");
  #|         })()\`);
  #|         await pWidgets.clickSelector("#btn-play");
  #|         await sleep(200);
  #|         await pWidgets.evalJs("if (document.pointerLockElement) document.exitPointerLock();");
  #|         await sleep(260);
  #|
  #|         // Press Escape during gameplay -> opens accessible Jenevelle Pause Dialog + makes background inert
  #|         await pWidgets.pressKey("Escape", "Escape");
  #|         await sleep(100);
  #|         const pauseCheck = await pWidgets.evalJs(\`(() => {
  #|           const dlg = document.getElementById("sc-dialog-pause");
  #|           const bgCanvas = document.getElementById("gl-canvas");
  #|           const bgHud = document.getElementById("hud-left");
  #|           return {
  #|             open: Boolean(dlg),
  #|             role: dlg?.getAttribute("role") || "",
  #|             ariaModal: dlg?.getAttribute("aria-modal") || "",
  #|             labelledBy: dlg?.getAttribute("aria-labelledby") || "",
  #|             bgInert: Boolean(bgCanvas?.hasAttribute("inert") && bgHud?.hasAttribute("inert")),
  #|             focusInDialog: Boolean(dlg && dlg.contains(document.activeElement)),
  #|           };
  #|         })()\`);
  #|
  #|         // FocusTrap Tab & Shift+Tab wrap inside Pause Dialog
  #|         const visitedIds = [];
  #|         for (let i = 0; i < 9; i++) {
  #|           await pWidgets.pressKey("Tab", "Tab");
  #|           const aid = await pWidgets.evalJs("document.activeElement?.id || ''");
  #|           visitedIds.push(aid);
  #|         }
  #|         const focusTrapInside = await pWidgets.evalJs("Boolean(document.getElementById('sc-dialog-pause')?.contains(document.activeElement))");
  #|         await pWidgets.pressKey("Tab", "Tab", 8); // Shift+Tab
  #|         const focusTrapShiftInside = await pWidgets.evalJs("Boolean(document.getElementById('sc-dialog-pause')?.contains(document.activeElement))");
  #|
  #|         // Open Settings modal stacked on Pause -> activate live FOV control & assert value changes -> Escape closes ONLY Settings and restores focus
  #|         const fovBeforeSettings = await pWidgets.evalJs("window.__SELUNECRAFT__.getSettings().fov");
  #|         await pWidgets.clickSelector("#sc-pause-settings");
  #|         await sleep(100);
  #|         const settingsOpen = await pWidgets.evalJs("Boolean(document.getElementById('sc-dialog-settings')) && document.getElementById('sc-dialog-pause')?.hasAttribute('inert')");
  #|         await pWidgets.clickSelector("#sc-settings-fov");
  #|         await sleep(80);
  #|         const settingsLiveMutation = await pWidgets.evalJs(\`(() => {
  #|           const liveFov = window.__SELUNECRAFT__.getSettings().fov;
  #|           const btnText = document.getElementById("sc-settings-fov")?.textContent || "";
  #|           return { liveFov, changed: liveFov !== \${fovBeforeSettings}, btnTextMatches: btnText.includes(String(liveFov)) };
  #|         })()\`);
  #|         await pWidgets.pressKey("Escape", "Escape");
  #|         await sleep(100);
  #|         const settingsClosedFocus = await pWidgets.evalJs("({ settingsGone: !document.getElementById('sc-dialog-settings'), pauseStillOpen: Boolean(document.getElementById('sc-dialog-pause')), activeId: document.activeElement?.id || '' })");
  #|
  #|         // Open Recipe Journal Tabs -> verify ARIA tablist/tab/tabpanel + ArrowRight focus + Enter manual select
  #|         await pWidgets.clickSelector("#sc-pause-recipes");
  #|         await sleep(100);
  #|         const tabsInitial = await pWidgets.evalJs(\`(() => {
  #|           const list = document.querySelector("#sc-dialog-recipes [role='tablist']");
  #|           const tabs = Array.from(document.querySelectorAll("#sc-dialog-recipes [role='tab']"));
  #|           const panels = Array.from(document.querySelectorAll("#sc-dialog-recipes [role='tabpanel']"));
  #|           document.getElementById("sc-recipe-tab-inventory")?.focus();
  #|           return {
  #|             hasTablist: Boolean(list),
  #|             tabCount: tabs.length,
  #|             panelCount: panels.length,
  #|             linked: tabs.every((t) => Boolean(t.getAttribute("aria-controls") && document.getElementById(t.getAttribute("aria-controls")))),
  #|           };
  #|         })()\`);
  #|         await pWidgets.pressKey("ArrowRight", "ArrowRight");
  #|         await sleep(60);
  #|         const tabMovedManual = await pWidgets.evalJs("({ activeId: document.activeElement?.id || '', tableSelectedBeforeEnter: document.getElementById('sc-recipe-tab-table')?.getAttribute('aria-selected') })");
  #|         await pWidgets.pressKey("Enter", "Enter");
  #|         await sleep(60);
  #|         const tabSelectedAfterEnter = await pWidgets.evalJs("document.getElementById('sc-recipe-tab-table')?.getAttribute('aria-selected') === 'true'");
  #|         await pWidgets.pressKey("Escape", "Escape");
  #|         await sleep(80);
  #|
  #|         // Open World Slots -> verify quota bar, XSS inert text (0 <img>), labeled World Action Menu + Escape restore + Toast live region
  #|         await pWidgets.clickSelector("#sc-pause-worlds");
  #|         await sleep(150);
  #|         const worldsCheck = await pWidgets.evalJs(\`(() => {
  #|           const root = document.getElementById("sc-menu-root");
  #|           const listText = document.getElementById("sc-world-slots-list")?.textContent || "";
  #|           return {
  #|             hasQuotaBar: Boolean(document.getElementById("sc-storage-quota-bar")),
  #|             xssTextPresent: listText.includes(\${JSON.stringify(xssPayload)}),
  #|             zeroInjectedImgs: root ? root.querySelectorAll("img").length === 0 : false,
  #|             hasTrigger: Boolean(document.getElementById("sc-world-menu-trigger-w-xss-test")),
  #|           };
  #|         })()\`);
  #|         await pWidgets.clickSelector("#sc-world-menu-trigger-w-xss-test");
  #|         await sleep(80);
  #|         const menuOpenCheck = await pWidgets.evalJs(\`(() => {
  #|           const menu = document.getElementById("sc-world-menu-w-xss-test");
  #|           const items = menu ? Array.from(menu.querySelectorAll("[role='menuitem']")) : [];
  #|           const trig = document.getElementById("sc-world-menu-trigger-w-xss-test");
  #|           return {
  #|             open: Boolean(menu && menu.getAttribute("role") === "menu"),
  #|             expanded: trig?.getAttribute("aria-expanded") === "true",
  #|             itemCount: items.length,
  #|           };
  #|         })()\`);
  #|         await pWidgets.pressKey("Escape", "Escape");
  #|         await sleep(80);
  #|         const menuEscCheck = await pWidgets.evalJs("({ menuClosed: !document.getElementById('sc-world-menu-w-xss-test'), worldsStillOpen: Boolean(document.getElementById('sc-dialog-worlds')), focusRestored: document.activeElement?.id === 'sc-world-menu-trigger-w-xss-test' })");
  #|
  #|         // Toast live regions (polite status + assertive alert) without stealing focus AND dismiss buttons non-focusable during open modal (SCJ-012, SCJ-015)
  #|         const toastCheck = await pWidgets.evalJs(\`(() => {
  #|           const focusBefore = document.activeElement?.id || "";
  #|           window.__SELUNECRAFT_MBT__.enqueueMenuToast(JSON.stringify({ message: "Routine notice", level: "info", durationMs: 4000, dedupeKey: "e2e-polite" }));
  #|           window.__SELUNECRAFT_MBT__.enqueueMenuToast(JSON.stringify({ message: "Alert notice", level: "error", durationMs: 4000, dedupeKey: "e2e-alert" }));
  #|           const reg = document.getElementById("sc-toast-region");
  #|           const polite = Boolean(reg?.querySelector("[role='status'][aria-live='polite']"));
  #|           const alert = Boolean(reg?.querySelector("[role='alert'][aria-live='assertive']"));
  #|           const dismissBtns = reg ? Array.from(reg.querySelectorAll(".sc-toast-dismiss")) : [];
  #|           const dismissContained = dismissBtns.length >= 2 && dismissBtns.every((b) => b.getAttribute("tabindex") === "-1" && b.disabled === true);
  #|           const focusAfter = document.activeElement?.id || "";
  #|           return { polite, alert, dismissContained, focusUnchanged: focusBefore === focusAfter };
  #|         })()\`);
  #|
  #|         // Close World Slots + Pause with Escape -> verify background inert cleared
  #|         await pWidgets.pressKey("Escape", "Escape");
  #|         await sleep(80);
  #|         await pWidgets.pressKey("Escape", "Escape");
  #|         await sleep(80);
  #|         const allModalsClosedInertCleared = await pWidgets.evalJs("!document.getElementById('sc-dialog-pause') && !document.getElementById('gl-canvas').hasAttribute('inert')");
  #|
  #|         // Double remount check WITH pending async load (SCJ-018): zero duplicate listeners,
  #|         // zero leaked intervals, exact-once transition, AND late load CANNOT overwrite active world!
  #|         const remountCheck = await pWidgets.evalJs(\`(async () => {
  #|           window.__SELUNECRAFT_MBT__.setWorldIdentityForTest(JSON.stringify({ worldId: "w-sentinel-live", worldName: "Sentinel World", saveRev: 7 }));
  #|           const d0 = JSON.parse(window.__SELUNECRAFT_MBT__.hostDiagnostics());
  #|           const pendingLoadP = window.__SELUNECRAFT_MBT__.loadWorldAsync(JSON.stringify({ worldId: "w-xss-test", enter: false }));
  #|           window.__SELUNECRAFT_MBT__.remountHost();
  #|           window.__SELUNECRAFT_MBT__.remountHost();
  #|           const lateRes = JSON.parse(await pendingLoadP);
  #|           const d2 = JSON.parse(window.__SELUNECRAFT_MBT__.hostDiagnostics());
  #|           const tBefore = d2.transitionCount;
  #|           const dAfterOpen = JSON.parse(window.__SELUNECRAFT_MBT__.openMenuModal("pause"));
  #|           window.__SELUNECRAFT_MBT__.closeMenuModals();
  #|           return {
  #|             listenersEqual: d2.listenerCount === d0.listenerCount && d2.listenerCount > 0,
  #|             intervalsEqual: d2.intervalCount === d0.intervalCount && d2.intervalCount > 0,
  #|             zeroCmdErrors: dAfterOpen.commandErrorCount === 0 && !dAfterOpen.hasRuntimeError,
  #|             exactOnceTransition: dAfterOpen.transitionCount === tBefore + 1,
  #|             lateLoadDropped: lateRes.ok === false && lateRes.cancelled === true && d2.worldId === "w-sentinel-live" && d2.worldHash === d0.worldHash && d2.staleLoadsDropped >= d0.staleLoadsDropped + 1,
  #|             lateRes,
  #|           };
  #|         })()\`);
  #|         const widgetsCsp = await pWidgets.evalJs("(window.__SC_CSP_VIOLATIONS__ || []).slice()");
  #|         await pWidgets.close();
  #|
  #|         const allCspViolations = [
  #|           ...(launcherCsp || []).map((v) => "launcher csp: " + JSON.stringify(v)),
  #|           ...(gameHud.cspViolations || []).map((v) => "game csp: " + JSON.stringify(v)),
  #|           ...(queryCsp || []).map((v) => "query csp: " + JSON.stringify(v)),
  #|           ...(idbCspA || []).map((v) => "idbA csp: " + JSON.stringify(v)),
  #|           ...(idbCspB || []).map((v) => "idbB csp: " + JSON.stringify(v)),
  #|           ...(widgetsCsp || []).map((v) => "widgets csp: " + JSON.stringify(v)),
  #|         ];
  #|
  #|         const allErrors = [
  #|           ...pLaunch.consoleErrors.map((e) => "launcher console: " + e),
  #|           ...pLaunch.pageErrors.map((e) => "launcher page: " + e),
  #|           ...pLaunch.badResponses.map((e) => "launcher http: " + e),
  #|           ...pLaunch.failedRequests.map((e) => "launcher net: " + e),
  #|           ...pGame.consoleErrors.map((e) => "game console: " + e),
  #|           ...pGame.pageErrors.map((e) => "game page: " + e),
  #|           ...pGame.badResponses.map((e) => "game http: " + e),
  #|           ...pGame.failedRequests.map((e) => "game net: " + e),
  #|           ...pQuery.consoleErrors.map((e) => "query console: " + e),
  #|           ...pQuery.pageErrors.map((e) => "query page: " + e),
  #|           ...pQuery.badResponses.map((e) => "query http: " + e),
  #|           ...pIdbA.consoleErrors.map((e) => "idbA console: " + e),
  #|           ...pIdbA.pageErrors.map((e) => "idbA page: " + e),
  #|           ...pIdbA.badResponses.map((e) => "idbA http: " + e),
  #|           ...pIdbB.consoleErrors.map((e) => "idbB console: " + e),
  #|           ...pIdbB.pageErrors.map((e) => "idbB page: " + e),
  #|           ...pIdbB.badResponses.map((e) => "idbB http: " + e),
  #|           ...pWidgets.consoleErrors.map((e) => "widgets console: " + e),
  #|           ...pWidgets.pageErrors.map((e) => "widgets page: " + e),
  #|           ...pWidgets.badResponses.map((e) => "widgets http: " + e),
  #|           ...allCspViolations,
  #|         ];
  #|
  #|         console.log(JSON.stringify({
  #|           ok: allErrors.length === 0 && cspHasNoUnsafe,
  #|           httpStaticAssets: staticAssets.length,
  #|           httpMp3Cues: mp3HttpOk,
  #|           cspHasNoUnsafe,
  #|           cspViolationCount: allCspViolations.length,
  #|           launcher: { ...launcherMetrics, mobOverflow, stageClosed },
  #|           defaultLaunch,
  #|           audioDebug,
  #|           game: {
  #|             prePlay,
  #|             overlayHidden,
  #|             invCheck,
  #|             invClosed,
  #|             seedGuardOk: seedBeforeR === seedAfterR && rToast.includes("Press R again") && legacyHudToastHidden,
  #|             benchOpen,
  #|             microData,
  #|             skyText,
  #|             hotbarLabel,
  #|             lookMoveOk: Math.hypot(lookMoveDuring.st.x - lookMoveBefore.st.x, lookMoveDuring.st.z - lookMoveBefore.st.z) > 0.05 && Math.abs(lookMoveDuring.cam.yaw - lookMoveBefore.cam.yaw) > 0.05 && Math.abs(lookMoveDuring.cam.yaw - lookMoveDuring.cam.targetYaw) < 1e-6,
  #|             repeatToggleOnce: afterToggle.sky === "ASTRAL MIDNIGHT",
  #|             toggleNoLegacyBleed: !afterToggle.audio?.ostDeckPlaying || (Number.isFinite(afterToggle.audio.musicDayGain) && Number.isFinite(afterToggle.audio.musicNightGain) && afterToggle.audio.musicDayGain <= 0.05 && afterToggle.audio.musicNightGain <= 0.05),
  #|             ...gameHud,
  #|           },
  #|           queryCheck,
  #|           idbCheck: {
  #|             saveRev1Ok: idbSaved1.res?.ok === true && idbSaved1.res?.rev === 1,
  #|             reloadHashMatch: idbReloaded.worldId === "w-e2e-cas" && idbReloaded.saveRev >= 1 && idbReloaded.worldHash === idbSaved1.diagAfter.worldHash,
  #|             storageManagerUsable: idbSaved1.storage?.savesUsable === true,
  #|             tabBLoadRev1: tabBLoad1.ok === true && tabBLoad1.rev >= 1,
  #|             tabASaveRev2: tabASave2.ok === true && tabASave2.rev === expectedStaleRev + 1,
  #|             droppedBcNoticeOk: tabBReconcile.droppedNoticeOk === true,
  #|             reconciledRev2: tabBReconcile.reconciledRev === tabASave2.rev,
  #|             staleCasConflictOk: tabBReconcile.staleRes?.ok === false && tabBReconcile.staleRes?.conflict === true && tabBReconcile.staleRes?.expectedRev === expectedStaleRev && tabBReconcile.staleRes?.actualRev === tabASave2.rev,
  #|             conflictBannerShown: tabBReconcile.conflictBanner === true,
  #|             exportOk: tabBReconcile.exportOk === true,
  #|             corruptRejected: tabBReconcile.corruptRejected === true,
  #|             importHashMatches: tabBReconcile.importHashMatches === true,
  #|             legacyImportOk: tabBReconcile.legacyImportOk === true,
  #|             offlineSaveOk: offlineCheck.saveOk === true,
  #|             offlineLoadOk: offlineCheck.loadOk === true,
  #|             revs: { tabBLoadRev: tabBLoad1.rev, tabASaveRev: tabASave2.rev, reconciledRev: tabBReconcile.reconciledRev, staleRes: tabBReconcile.staleRes, offlineSaveRev: offlineCheck.s?.rev },
  #|           },
  #|           widgetsCheck: {
  #|             pauseOpen: pauseCheck.open && pauseCheck.role === "dialog" && pauseCheck.ariaModal === "true" && pauseCheck.labelledBy === "sc-dialog-pause-title" && pauseCheck.bgInert && pauseCheck.focusInDialog,
  #|             focusTrapContained: focusTrapInside && focusTrapShiftInside && new Set(visitedIds.filter(Boolean)).size >= 3,
  #|             settingsStackedOk: settingsOpen && settingsLiveMutation.changed && settingsLiveMutation.btnTextMatches && settingsClosedFocus.settingsGone && settingsClosedFocus.pauseStillOpen && settingsClosedFocus.activeId === "sc-pause-settings",
  #|             tabsOk: tabsInitial.hasTablist && tabsInitial.tabCount === 4 && tabsInitial.panelCount === 4 && tabsInitial.linked && tabMovedManual.activeId === "sc-recipe-tab-table" && tabMovedManual.tableSelectedBeforeEnter === "false" && tabSelectedAfterEnter,
  #|             tabsDetail: { tabsInitial, tabMovedManual, tabSelectedAfterEnter },
  #|             worldsQuotaAndXssSafe: worldsCheck.hasQuotaBar && worldsCheck.xssTextPresent && worldsCheck.zeroInjectedImgs && worldsCheck.hasTrigger,
  #|             worldMenuOk: menuOpenCheck.open && menuOpenCheck.expanded && menuOpenCheck.itemCount >= 4 && menuEscCheck.menuClosed && menuEscCheck.worldsStillOpen && menuEscCheck.focusRestored,
  #|             worldMenuDetail: { menuOpenCheck, menuEscCheck },
  #|             toastOk: toastCheck.polite && toastCheck.alert && toastCheck.dismissContained && toastCheck.focusUnchanged,
  #|             inertClearedOnClose: allModalsClosedInertCleared,
  #|             remountOk: remountCheck.listenersEqual && remountCheck.intervalsEqual && remountCheck.zeroCmdErrors && remountCheck.exactOnceTransition && remountCheck.lateLoadDropped,
  #|           },
  #|           errors: allErrors,
  #|         }));
  #|       } finally {
  #|         if (cdp) cdp.close();
  #|         if (browserProc) { try { browserProc.kill("SIGKILL"); } catch {} }
  #|         server.close();
  #|       }
  #|     }
  #|     run().catch((err) => {
  #|       console.log(JSON.stringify({ ok: false, errors: [String(err?.stack || err)] }));
  #|       process.exit(0);
  #|     });
  #|   `;
  #|   try {
  #|     const out = cp.execFileSync(process.execPath, ["--input-type=module", "-e", driver, gameDir], {
  #|       encoding: "utf8",
  #|       timeout: 150000,
  #|     });
  #|     return out.trim();
  #|   } catch (e) {
  #|     return JSON.stringify({ ok: false, errors: [String(e?.stderr || e?.message || e)] });
  #|   }
  #| }

///|
/// Exit the Node process with a non-zero status code when verification fails.
extern "js" fn js_exit(code : Int) -> Unit =
  #| (code) => { process.exit(code); }

///|
pub struct CheckResult {
  ok : Bool
  summary : String
  detail : String
}

///|
fn get_obj(v : Json) -> Map[String, Json]? {
  match v {
    Object(m) => Some(m)
    _ => None
  }
}

///|
fn get_bool(m : Map[String, Json], key : String) -> Bool {
  match m.get(key) {
    Some(True) => true
    _ => false
  }
}

///|
fn get_str(m : Map[String, Json], key : String) -> String {
  match m.get(key) {
    Some(String(s)) => s
    _ => ""
  }
}

///|
fn get_num(m : Map[String, Json], key : String) -> Double {
  match m.get(key) {
    Some(Number(n, ..)) => n
    _ => 0.0
  }
}

///|
fn get_num_opt(m : Map[String, Json], key : String) -> Double? {
  match m.get(key) {
    Some(Number(n, ..)) => Some(n)
    _ => None
  }
}

///|
fn get_arr_len(m : Map[String, Json], key : String) -> Int {
  match m.get(key) {
    Some(Array(a)) => a.length()
    _ => -1
  }
}

///|
fn parse_json_opt(raw : String) -> Json? {
  try Some(@json.parse(raw)) catch {
    _ => None
  }
}

///|
pub fn game_dir() -> String {
  js_find_game_dir()
}

///|
pub fn verify_syntax_and_wasm(dir : String) -> CheckResult {
  let raw = js_check_syntax_and_wasm(dir)
  match parse_json_opt(raw) {
    Some(doc) =>
      match get_obj(doc) {
        Some(m) =>
          if get_bool(m, "ok") {
            { ok: true, summary: "[PASS] JS syntax (7 files) + Wasm-GC artifact verified", detail: raw }
          } else {
            { ok: false, summary: "[FAIL] JS syntax / Wasm-GC: " + get_str(m, "error"), detail: raw }
          }
        None => { ok: false, summary: "[FAIL] JS syntax parse error", detail: raw }
      }
    None => { ok: false, summary: "[FAIL] JS syntax JSON decode error", detail: raw }
  }
}

///|
pub fn verify_audio_manifest(dir : String) -> CheckResult {
  let raw = js_read_file_rel(dir, "web/audio/manifest.json")
  if raw.length() == 0 {
    return { ok: false, summary: "[FAIL] Missing web/audio/manifest.json", detail: "" }
  }
  match parse_json_opt(raw) {
    None => { ok: false, summary: "[FAIL] Invalid JSON in web/audio/manifest.json", detail: "" }
    Some(doc) =>
      match get_obj(doc) {
        None => { ok: false, summary: "[FAIL] manifest.json root is not an object", detail: "" }
        Some(root) => {
          let cue_count = get_num(root, "cue_count").to_int()
          if cue_count != 26 {
            return {
              ok: false,
              summary: "[FAIL] Expected 26 cues in manifest.json, got " + cue_count.to_string(),
              detail: "",
            }
          }
          match root.get("cues") {
            Some(Object(cues)) => {
              let required_new = ["combat_swing", "combat_glance", "stalker_telegraph"]
              for req_id in required_new {
                if !cues.contains(req_id) {
                  return {
                    ok: false,
                    summary: "[FAIL] Missing required cue in manifest.json: " + req_id,
                    detail: "",
                  }
                }
              }
              let mut verified = 0
              let mut spatial_count = 0
              for _, entry in cues {
                match get_obj(entry) {
                  Some(cm) => {
                    let filename = get_str(cm, "filename")
                    let rel = "web/audio/" + filename
                    let expected_bytes = get_num(cm, "bytes").to_int()
                    let actual_bytes = js_file_size_rel(dir, rel)
                    if actual_bytes != expected_bytes || actual_bytes <= 0 {
                      return {
                        ok: false,
                        summary: "[FAIL] Audio file mismatch: " + filename + " expected=" + expected_bytes.to_string() + " actual=" + actual_bytes.to_string(),
                        detail: "",
                      }
                    }
                    let expected_sha = get_str(cm, "sha256")
                    let actual_sha = js_file_sha256_rel(dir, rel)
                    if expected_sha.length() != 64 || actual_sha != expected_sha {
                      return {
                        ok: false,
                        summary: "[FAIL] Audio SHA-256 mismatch: " + filename + " expected=" + expected_sha + " actual=" + actual_sha,
                        detail: "",
                      }
                    }
                    match get_num_opt(cm, "sample_rate_hz") {
                      Some(sr) =>
                        if sr.to_int() != 48000 {
                          return {
                            ok: false,
                            summary: "[FAIL] Audio manifest sample_rate_hz != 48000 for " + filename + ": " + sr.to_int().to_string(),
                            detail: "",
                          }
                        }
                      None => ()
                    }
                    let actual_sr = js_mp3_sample_rate_rel(dir, rel)
                    if actual_sr != 48000 {
                      return {
                        ok: false,
                        summary: "[FAIL] Audio MP3 on disk is not 48 kHz: " + filename + " actual=" + actual_sr.to_string(),
                        detail: "",
                      }
                    }
                    if get_bool(cm, "spatial") {
                      spatial_count = spatial_count + 1
                    }
                    verified = verified + 1
                  }
                  None => ()
                }
              }
              if verified != 26 {
                return {
                  ok: false,
                  summary: "[FAIL] Expected 26 MP3 cues verified, got " + verified.to_string(),
                  detail: "",
                }
              }
              // Verify ALL 10 OST MP3 files (48 kHz + byte sizes + SHA-256 digests) against web/audio/ost/manifest.json
              let ost_raw = js_read_file_rel(dir, "web/audio/ost/manifest.json")
              if ost_raw.length() == 0 {
                return { ok: false, summary: "[FAIL] Missing web/audio/ost/manifest.json", detail: "" }
              }
              match parse_json_opt(ost_raw) {
                None => { ok: false, summary: "[FAIL] Invalid JSON in web/audio/ost/manifest.json", detail: "" }
                Some(ost_doc) =>
                  match get_obj(ost_doc) {
                    None => { ok: false, summary: "[FAIL] ost/manifest.json root is not an object", detail: "" }
                    Some(ost_root) => {
                      let ost_count = get_num(ost_root, "cue_count").to_int()
                      if ost_count != 10 {
                        return {
                          ok: false,
                          summary: "[FAIL] Expected 10 OST cues in ost/manifest.json, got " + ost_count.to_string(),
                          detail: "",
                        }
                      }
                      match ost_root.get("cues") {
                        Some(Object(ost_cues)) => {
                          let mut ost_verified = 0
                          let mut ost_total_bytes = 0
                          for _, oentry in ost_cues {
                            match get_obj(oentry) {
                              Some(om) => {
                                let ofname = get_str(om, "filename")
                                let oexp_bytes = get_num(om, "bytes").to_int()
                                let oexp_sha = get_str(om, "sha256")
                                let orel = "web/audio/ost/" + ofname
                                let oact_bytes = js_file_size_rel(dir, orel)
                                if oact_bytes != oexp_bytes || oact_bytes <= 0 {
                                  return {
                                    ok: false,
                                    summary: "[FAIL] OST byte size mismatch: " + ofname + " expected=" + oexp_bytes.to_string() + " actual=" + oact_bytes.to_string(),
                                    detail: "",
                                  }
                                }
                                let oact_sha = js_file_sha256_rel(dir, orel)
                                if oexp_sha.length() != 64 || oact_sha != oexp_sha {
                                  return {
                                    ok: false,
                                    summary: "[FAIL] OST SHA-256 mismatch: " + ofname + " expected=" + oexp_sha + " actual=" + oact_sha,
                                    detail: "",
                                  }
                                }
                                match get_num_opt(om, "sample_rate_hz") {
                                  Some(osr) =>
                                    if osr.to_int() != 48000 {
                                      return {
                                        ok: false,
                                        summary: "[FAIL] OST manifest sample_rate_hz != 48000 for " + ofname + ": " + osr.to_int().to_string(),
                                        detail: "",
                                      }
                                    }
                                  None => ()
                                }
                                let oact_sr = js_mp3_sample_rate_rel(dir, orel)
                                if oact_sr != 48000 {
                                  return {
                                    ok: false,
                                    summary: "[FAIL] OST MP3 on disk is not 48 kHz: " + ofname + " actual=" + oact_sr.to_string(),
                                    detail: "",
                                  }
                                }
                                ost_total_bytes = ost_total_bytes + oact_bytes
                                ost_verified = ost_verified + 1
                              }
                              None => ()
                            }
                          }
                          if ost_verified != 10 {
                            return {
                              ok: false,
                              summary: "[FAIL] Expected 10 OST MP3 tracks verified, got " + ost_verified.to_string(),
                              detail: "",
                            }
                          }
                          let declared_total = get_num(ost_root, "total_bytes").to_int()
                          if declared_total != ost_total_bytes {
                            return {
                              ok: false,
                              summary: "[FAIL] OST total_bytes mismatch: declared=" + declared_total.to_string() + " actual=" + ost_total_bytes.to_string(),
                              detail: "",
                            }
                          }
                          {
                            ok: true,
                            summary: "[PASS] Audio manifest.json (26/26 48 kHz core cues, " + spatial_count.to_string() + " spatial) + OST manifest.json (10/10 48 kHz tracks, bytes + SHA-256 verified)",
                            detail: "",
                          }
                        }
                        _ => { ok: false, summary: "[FAIL] ost/manifest.json missing cues object", detail: "" }
                      }
                    }
                  }
              }
            }
            _ => { ok: false, summary: "[FAIL] manifest.json missing cues object", detail: "" }
          }
        }
      }
  }
}

///|
pub fn verify_atlas_and_node_esm(dir : String) -> CheckResult {
  let raw = js_check_node_esm_and_atlas(dir)
  match parse_json_opt(raw) {
    Some(doc) =>
      match get_obj(doc) {
        Some(m) =>
          if get_bool(m, "ok") {
            let chunks = get_num(m, "meshedChunks").to_int()
            let blocks = get_num(m, "blockCount").to_int()
            let quads = get_num(m, "totalQuads").to_int()
            {
              ok: true,
              summary: "[PASS] 256x256 8x8 atlas (" + blocks.to_string() + " blocks + 4 crack decals) + stride-10/11 + " + chunks.to_string() + "/49 chunks (" + quads.to_string() + " quads)",
              detail: raw,
            }
          } else {
            { ok: false, summary: "[FAIL] Node ESM / Atlas: " + get_str(m, "error"), detail: raw }
          }
        None => { ok: false, summary: "[FAIL] Node ESM parse error", detail: raw }
      }
    None => { ok: false, summary: "[FAIL] Node ESM JSON error", detail: raw }
  }
}

///|
pub fn verify_play_sh(dir : String) -> CheckResult {
  let raw = js_check_play_sh(dir)
  match parse_json_opt(raw) {
    Some(doc) =>
      match get_obj(doc) {
        Some(m) =>
          if get_bool(m, "ok") {
            { ok: true, summary: "[PASS] play.sh bash syntax & --help contract verified", detail: raw }
          } else {
            { ok: false, summary: "[FAIL] play.sh: " + get_str(m, "error"), detail: raw }
          }
        None => { ok: false, summary: "[FAIL] play.sh parse error", detail: raw }
      }
    None => { ok: false, summary: "[FAIL] play.sh JSON error", detail: raw }
  }
}

///|
pub fn verify_http_and_chromium(dir : String) -> CheckResult {
  let raw = js_run_http_and_chromium(dir)
  match parse_json_opt(raw) {
    None => { ok: false, summary: "[FAIL] Chromium verifier returned non-JSON output", detail: raw }
    Some(doc) =>
      match get_obj(doc) {
        None => { ok: false, summary: "[FAIL] Chromium verifier root is not an object", detail: raw }
        Some(root) => {
          let errs = get_arr_len(root, "errors")
          if !get_bool(root, "ok") || errs != 0 {
            return {
              ok: false,
              summary: "[FAIL] Headless Chromium / HTTP errors (" + errs.to_string() + ")",
              detail: raw,
            }
          }
          let mp3_ok = get_num(root, "httpMp3Cues").to_int()
          if mp3_ok != 26 {
            return {
              ok: false,
              summary: "[FAIL] Expected 26 HTTP 200 MP3 cues, got " + mp3_ok.to_string(),
              detail: raw,
            }
          }

          // Validate Launcher assertions
          let launcher = match root.get("launcher") {
            Some(v) => get_obj(v)
            None => None
          }
          match launcher {
            None => return { ok: false, summary: "[FAIL] Missing launcher results", detail: raw }
            Some(lm) => {
              if get_num(lm, "imgCount").to_int() < 6 || get_arr_len(lm, "brokenImgs") != 0 {
                return { ok: false, summary: "[FAIL] Launcher artwork broken (expected >=6 loaded images incl. 4 v2 keyart/biome PNGs)", detail: raw }
              }
              if get_bool(lm, "deskOverflow") || get_bool(lm, "mobOverflow") {
                return { ok: false, summary: "[FAIL] Launcher horizontal overflow detected", detail: raw }
              }
              if get_num(lm, "badges").to_int() < 4 || !get_bool(lm, "hasAudioShowcase") {
                return { ok: false, summary: "[FAIL] Launcher missing v2 badges or Audio showcase", detail: raw }
              }
              let game_url = get_str(lm, "gameUrl")
              let expected_url = game_url + "&seed=1337&mode=creative&difficulty=astral&tod=twilight&bench=1&autostart=1"
              if !game_url.has_prefix("web/index.html?v=") || get_str(lm, "computedUrl") != expected_url || get_str(lm, "tabHref") != expected_url {
                return {
                  ok: false,
                  summary: "[FAIL] Launcher URL mismatch: " + get_str(lm, "computedUrl"),
                  detail: raw,
                }
              }
              if !get_bool(lm, "stageClosed") {
                return { ok: false, summary: "[FAIL] Launcher embedded stage did not close", detail: raw }
              }
            }
          }

          // Validate 26-cue 48 kHz Web Audio 3-bus equalpower Mixer Graph, pre-limiter headroom,
          // unrouted OST transport, listener ordering & zero-drop SFX queue
          let audio_dbg = match root.get("audioDebug") {
            Some(v) => get_obj(v)
            None => None
          }
          let mut loaded_cues = 0
          match audio_dbg {
            None => return { ok: false, summary: "[FAIL] Missing window.__selunecraftAudioDebug() output", detail: raw }
            Some(ad) => {
              let total_cues = get_num(ad, "totalCues").to_int()
              loaded_cues = get_num(ad, "loadedCues").to_int()
              if !get_bool(ad, "manifestLoaded") || total_cues != 26 || loaded_cues != 26 || get_arr_len(ad, "failedDecodeIds") != 0 {
                return {
                  ok: false,
                  summary: "[FAIL] Audio cues incomplete (" + loaded_cues.to_string() + "/" + total_cues.to_string() + ", expected 26/26)",
                  detail: raw,
                }
              }
              if get_str(ad, "contextState") != "running" {
                return {
                  ok: false,
                  summary: "[FAIL] AudioContext not running after Enter World gesture: " + get_str(ad, "contextState"),
                  detail: raw,
                }
              }
              match ad.get("meters") {
                Some(Object(m)) =>
                  if !get_bool(m, "signalPresent") && !get_bool(ad, "ostDeckPlaying") {
                    return {
                      ok: false,
                      summary: "[FAIL] AudioContext running but neither measured PCM signalPresent nor ostDeckPlaying after trusted Enter World click",
                      detail: raw,
                    }
                  }
                _ => return { ok: false, summary: "[FAIL] Audio debug missing meters object", detail: raw }
              }
              let uw_ok = match get_num_opt(ad, "underwaterTargetHz") {
                Some(hz) => hz.to_int() == 800
                None => get_num(ad, "underwaterCutoffHz").to_int() > 0
              }
              if !uw_ok || get_num(ad, "crossfadeDurationSec").to_int() != 4 {
                return { ok: false, summary: "[FAIL] Audio mixer cutoff/crossfade mismatch", detail: raw }
              }
              match get_num_opt(ad, "ostRoutedNodes") {
                Some(v) if v == 0.0 => ()
                _ => return { ok: false, summary: "[FAIL] Expected ostRoutedNodes === 0 (unrouted P0 dual-deck OST)", detail: raw }
              }
              match get_num_opt(ad, "ostFullTrackDecodes") {
                Some(v) if v == 0.0 => ()
                _ => return { ok: false, summary: "[FAIL] Expected ostFullTrackDecodes === 0 (no full-track OST decodeAudioData)", detail: raw }
              }
              match get_num_opt(ad, "preLimiterMasterGain") {
                Some(v) if v >= 0.0 && v <= 1.0 => ()
                _ => return { ok: false, summary: "[FAIL] Expected preLimiterMasterGain in [0.0, 1.0]", detail: raw }
              }
              match get_num_opt(ad, "downstreamBoost") {
                Some(v) if (v - 1.0).abs() < 0.0001 => ()
                _ => return { ok: false, summary: "[FAIL] Expected downstreamBoost === 1.0 (zero post-limiter boost)", detail: raw }
              }
              match get_num_opt(ad, "limiterThresholdDb") {
                Some(v) if v <= -1.5 => ()
                _ => return { ok: false, summary: "[FAIL] Expected limiterThresholdDb <= -1.5 dB", detail: raw }
              }
              match get_num_opt(ad, "limiterRatio") {
                Some(v) if v >= 12.0 => ()
                _ => return { ok: false, summary: "[FAIL] Expected limiterRatio >= 12", detail: raw }
              }
              match get_num_opt(ad, "listenerOrderViolations") {
                Some(v) if v == 0.0 => ()
                _ => return { ok: false, summary: "[FAIL] Expected listenerOrderViolations === 0", detail: raw }
              }
              match get_num_opt(ad, "sfxDroppedCount") {
                Some(v) if v == 0.0 => ()
                _ => return { ok: false, summary: "[FAIL] Expected sfxDroppedCount === 0 (zero silent drops)", detail: raw }
              }
              match ad.get("graph") {
                Some(Object(g)) =>
                  if !get_bool(g, "hasMusicBus") ||
                    !get_bool(g, "hasAmbienceBus") ||
                    !get_bool(g, "hasSfxBus") ||
                    !get_bool(g, "hasUnderwaterLowpass") ||
                    !get_bool(g, "hasDynamicsCompressor") ||
                    !get_bool(g, "hasMasterGain") ||
                    get_str(g, "spatialPanningModel") != "equalpower" {
                    return { ok: false, summary: "[FAIL] Audio mixer graph nodes incomplete or spatialPanningModel != equalpower", detail: raw }
                  }
                _ => return { ok: false, summary: "[FAIL] Audio debug missing graph object", detail: raw }
              }
            }
          }

          // Validate Game HUD, 9-Pass WebGL2, Inventory, Bench, Sky, Save, Query Params
          let game = match root.get("game") {
            Some(v) => get_obj(v)
            None => None
          }
          match game {
            None => return { ok: false, summary: "[FAIL] Missing game results", detail: raw }
            Some(gm) => {
              if get_str(gm, "chunks") != "49 / 49" {
                return { ok: false, summary: "[FAIL] Game did not load 49/49 chunks: " + get_str(gm, "chunks"), detail: raw }
              }
              if get_num(gm, "passCount").to_int() != 9 || get_num(gm, "glassQuads").to_int() <= 0 {
                return { ok: false, summary: "[FAIL] Expected 9 WebGL2 passes & glassQuads > 0", detail: raw }
              }
              if !get_bool(gm, "eyeInWaterExported") || !get_bool(gm, "overlayHidden") || !get_bool(gm, "seedGuardOk") {
                return { ok: false, summary: "[FAIL] Game overlay/R-guard/eye_in_water check failed", detail: raw }
              }
              if !get_bool(gm, "benchOpen") || !get_bool(gm, "invClosed") {
                return { ok: false, summary: "[FAIL] Bench drawer or Inventory close check failed", detail: raw }
              }
              if get_num(gm, "heartsCount").to_int() != 10 || get_num(gm, "hungerCount").to_int() != 10 {
                return { ok: false, summary: "[FAIL] Survival vitals hearts/hunger count != 10", detail: raw }
              }
              if get_str(gm, "saveSchema") != "selunecraft-save/2" || !get_bool(gm, "saveStored") || !get_bool(gm, "noInjectedStyle") {
                return { ok: false, summary: "[FAIL] Save format / IndexedDB commit / zero-<style>-injection check failed", detail: raw }
              }
              match gm.get("prePlay") {
                Some(Object(pp)) =>
                  if get_num(pp, "artImgCount").to_int() < 5 || get_arr_len(pp, "brokenArtImgs") != 0 {
                    return { ok: false, summary: "[FAIL] In-game title/preset artwork broken", detail: raw }
                  }
                _ => return { ok: false, summary: "[FAIL] Missing prePlay", detail: raw }
              }
              match gm.get("invCheck") {
                Some(Object(ic)) =>
                  if !get_bool(ic, "open") ||
                    get_num(ic, "craft2x2").to_int() != 4 ||
                    get_num(ic, "backpack").to_int() != 27 ||
                    get_num(ic, "hotbar").to_int() != 9 {
                    return { ok: false, summary: "[FAIL] Inventory screen grid mismatch", detail: raw }
                  }
                _ => return { ok: false, summary: "[FAIL] Missing invCheck", detail: raw }
              }
              match gm.get("microData") {
                Some(Object(md)) => {
                  let rps = get_num(md, "raycasts_per_sec").to_int()
                  let sps = get_num(md, "steps_per_sec").to_int()
                  if rps <= 0 || sps <= 0 || rps == sps {
                    return { ok: false, summary: "[FAIL] Independent micro-bench failed", detail: raw }
                  }
                }
                _ => return { ok: false, summary: "[FAIL] Missing microData", detail: raw }
              }
              let hb = get_str(gm, "hotbarLabel")
              if get_str(gm, "skyText") != "ASTRAL MIDNIGHT" || hb.length() == 0 {
                return { ok: false, summary: "[FAIL] Sky toggle or hotbar slot 7 failed", detail: raw }
              }
              if !get_bool(gm, "lookMoveOk") {
                return { ok: false, summary: "[FAIL] W + mouse look zero-lag continuity failed", detail: raw }
              }
              if !get_bool(gm, "repeatToggleOnce") || !get_bool(gm, "toggleNoLegacyBleed") {
                return { ok: false, summary: "[FAIL] KeyT repeat guard or Day/Night OST bus ownership failed", detail: raw }
              }
            }
          }

          match root.get("queryCheck") {
            Some(Object(qc)) =>
              if get_str(qc, "seed") != "77" ||
                get_str(qc, "sky") != "ASTRAL MIDNIGHT" ||
                !get_str(qc, "mode").contains("CREATIVE") ||
                !get_bool(qc, "drawer") ||
                !get_bool(qc, "autostart") ||
                !get_bool(qc, "canvasAudioUnlocked") ||
                !get_bool(qc, "preservedSave") ||
                !get_bool(qc, "passiveNoWrite") ||
                get_bool(qc, "passiveAutosaveArmed") {
                return { ok: false, summary: "[FAIL] URL query-param or passive-autostart save-protection contract failed", detail: raw }
              }
            _ => return { ok: false, summary: "[FAIL] Missing queryCheck", detail: raw }
          }

          if !get_bool(root, "cspHasNoUnsafe") || get_num(root, "cspViolationCount").to_int() != 0 {
            return { ok: false, summary: "[FAIL] Strict CSP (zero unsafe-* directives) violation(s) detected", detail: raw }
          }

          match root.get("idbCheck") {
            Some(Object(ic)) =>
              if !get_bool(ic, "saveRev1Ok") ||
                !get_bool(ic, "reloadHashMatch") ||
                !get_bool(ic, "storageManagerUsable") ||
                !get_bool(ic, "tabBLoadRev1") ||
                !get_bool(ic, "tabASaveRev2") ||
                !get_bool(ic, "droppedBcNoticeOk") ||
                !get_bool(ic, "reconciledRev2") ||
                !get_bool(ic, "staleCasConflictOk") ||
                !get_bool(ic, "conflictBannerShown") ||
                !get_bool(ic, "exportOk") ||
                !get_bool(ic, "corruptRejected") ||
                !get_bool(ic, "importHashMatches") ||
                !get_bool(ic, "legacyImportOk") ||
                !get_bool(ic, "offlineSaveOk") ||
                !get_bool(ic, "offlineLoadOk") {
                return { ok: false, summary: "[FAIL] IndexedDB persistence / two-tab CAS / offline / SHA-256 backup check failed", detail: raw }
              }
            _ => return { ok: false, summary: "[FAIL] Missing idbCheck", detail: raw }
          }

          match root.get("widgetsCheck") {
            Some(Object(wc)) =>
              if !get_bool(wc, "pauseOpen") ||
                !get_bool(wc, "focusTrapContained") ||
                !get_bool(wc, "settingsStackedOk") ||
                !get_bool(wc, "tabsOk") ||
                !get_bool(wc, "worldsQuotaAndXssSafe") ||
                !get_bool(wc, "worldMenuOk") ||
                !get_bool(wc, "toastOk") ||
                !get_bool(wc, "inertClearedOnClose") ||
                !get_bool(wc, "remountOk") {
                return { ok: false, summary: "[FAIL] Accessible Jenevelle Dialog/FocusTrap/Tabs/Menu/Toast/XSS/Remount check failed", detail: raw }
              }
            _ => return { ok: false, summary: "[FAIL] Missing widgetsCheck", detail: raw }
          }

          {
            ok: true,
            summary: "[PASS] Headless Chromium WebGL2 verified: Launcher + Game (49/49 chunks, 9 passes, 26/26 MP3 HTTP 200, " + loaded_cues.to_string() + "/26 cues decoded, 3-bus equalpower mixer, pre-limiter headroom & listener/queue invariants, strict CSP 0 violations, IndexedDB two-tab CAS/offline/SHA-256 backups, Jenevelle Dialog/FocusTrap/Tabs/Menu/Toast/XSS/Remount, 0 errors)",
            detail: raw,
          }
        }
      }
  }
}

///|
pub fn run_all_checks() -> Bool {
  let dir = game_dir()
  let checks = [
    verify_syntax_and_wasm(dir),
    verify_audio_manifest(dir),
    verify_atlas_and_node_esm(dir),
    verify_play_sh(dir),
    verify_http_and_chromium(dir),
  ]
  let mut all_ok = true
  for c in checks {
    println(c.summary)
    if !c.ok {
      all_ok = false
      if c.detail.length() > 0 {
        println("  detail: " + c.detail)
      }
    }
  }
  all_ok
}
