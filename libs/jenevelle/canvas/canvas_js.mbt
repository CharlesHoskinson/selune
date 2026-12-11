///|
/// JS browser target `BrowserCanvasPort` thin WebIDL adapter (`SWB3-001`, byte-identical `.mbti`).
/// Strictly app-agnostic: zero game logic and zero game-specific global names.

///|
pub struct BrowserCanvasPort {
  priv canvas_id : String
  priv mut bootstrapped : Bool
  priv mut disposed : Bool
}

///|
extern "js" fn js_canvas_set_size(id : String, w : Int, h : Int) -> Bool =
  #| (id, w, h) => {
  #|   if (typeof document === "undefined") return false;
  #|   const c = document.getElementById(id);
  #|   if (!c) return false;
  #|   c.width = w; c.height = h; return true;
  #| }

///|
extern "js" fn js_canvas_req_raf(cb : (Double) -> Unit) -> Int =
  #| (cb) => typeof requestAnimationFrame === "function" ? Number(requestAnimationFrame(cb)) : 0

///|
extern "js" fn js_canvas_cancel_raf(id : Int) -> Unit =
  #| (id) => { if (id > 0 && typeof cancelAnimationFrame === "function") cancelAnimationFrame(id); }

///|
extern "js" fn js_canvas_req_lock(id : String) -> Bool =
  #| (id) => {
  #|   try {
  #|     if (typeof document === "undefined") return false;
  #|     const c = document.getElementById(id);
  #|     if (!c || typeof c.requestPointerLock !== "function") return false;
  #|     c.requestPointerLock(); return true;
  #|   } catch (_) { return false; }
  #| }

///|
extern "js" fn js_canvas_exit_lock() -> Unit =
  #| () => { try { if (typeof document !== "undefined" && typeof document.exitPointerLock === "function") document.exitPointerLock(); } catch (_) {} }

///|
pub fn BrowserCanvasPort::new_headless(canvas_id : String) -> BrowserCanvasPort {
  { canvas_id, bootstrapped: false, disposed: false }
}

///|
pub fn BrowserCanvasPort::bootstrap(self : BrowserCanvasPort) -> Unit {
  if !self.disposed {
    self.bootstrapped = true
  }
}

///|
pub fn BrowserCanvasPort::attach_wasm_bridge(
  self : BrowserCanvasPort,
  inst_id : Int,
  canvas_handle : Int,
) -> Unit {
  if !self.disposed && inst_id > 0 && canvas_handle > 0 {
    self.bootstrapped = true
  }
}

///|
pub impl CanvasPort for BrowserCanvasPort with is_live(self) {
  self.bootstrapped && !self.disposed
}

///|
pub impl CanvasPort for BrowserCanvasPort with apply_backing_size(self, w, h) {
  if self.disposed {
    return Err(Disposed)
  }
  if !self.bootstrapped {
    return Err(NotBootstrapped)
  }
  if js_canvas_set_size(self.canvas_id, w, h) {
    Ok(())
  } else {
    Err(HostUnavailable("canvas element unavailable: " + self.canvas_id))
  }
}

///|
pub impl CanvasPort for BrowserCanvasPort with request_raf(self, cb) {
  if self.disposed {
    return Err(Disposed)
  }
  if !self.bootstrapped {
    return Err(NotBootstrapped)
  }
  let id = js_canvas_req_raf(cb)
  if id > 0 {
    Ok(id)
  } else {
    Err(HostUnavailable("requestAnimationFrame unavailable"))
  }
}

///|
pub impl CanvasPort for BrowserCanvasPort with cancel_raf(self, id) {
  if self.bootstrapped {
    js_canvas_cancel_raf(id)
  }
}

///|
pub impl CanvasPort for BrowserCanvasPort with request_pointer_lock(self) {
  if self.disposed {
    return Err(Disposed)
  }
  if !self.bootstrapped {
    return Err(NotBootstrapped)
  }
  if js_canvas_req_lock(self.canvas_id) {
    Ok(())
  } else {
    Err(HostUnavailable("pointer lock unavailable"))
  }
}

///|
pub impl CanvasPort for BrowserCanvasPort with exit_pointer_lock(self) {
  if self.bootstrapped {
    js_canvas_exit_lock()
  }
}

///|
pub impl CanvasPort for BrowserCanvasPort with dispose_port(self) {
  self.disposed = true
  self.bootstrapped = false
}

///|
extern "js" fn js_host_is_browser() -> Bool =
  #| () => typeof window !== "undefined" && typeof document !== "undefined"

///|
extern "js" fn js_host_now_ms() -> Double =
  #| () => Date.now()

///|
extern "js" fn js_host_perf_now_ms() -> Double =
  #| () => (typeof performance !== "undefined" && typeof performance.now === "function") ? performance.now() : Date.now()

///|
extern "js" fn js_host_win_w() -> Int =
  #| () => (typeof window !== "undefined" && window.innerWidth) ? (window.innerWidth | 0) : 1280

///|
extern "js" fn js_host_win_h() -> Int =
  #| () => (typeof window !== "undefined" && window.innerHeight) ? (window.innerHeight | 0) : 720

///|
extern "js" fn js_host_win_dpr() -> Double =
  #| () => (typeof window !== "undefined" && window.devicePixelRatio) ? window.devicePixelRatio : 1.0

///|
extern "js" fn js_host_query_param(name : String) -> String =
  #| (n) => { try { return new URLSearchParams(window.location.search).get(n) || ""; } catch (_) { return ""; } }

///|
extern "js" fn js_host_storage_get(key : String) -> String =
  #| (k) => { try { return window.localStorage.getItem(k) || ""; } catch (_) { return ""; } }

///|
extern "js" fn js_host_storage_set(key : String, val : String) -> Unit =
  #| (k, v) => { try { window.localStorage.setItem(k, v); } catch (_) {} }

///|
extern "js" fn js_host_storage_set_checked(key : String, val : String) -> Bool =
  #| (k, v) => { try { window.localStorage.setItem(k, v); return true; } catch (_) { return false; } }

///|
extern "js" fn js_host_el_set_text(id : String, txt : String) -> Unit =
  #| (id, txt) => { const e = document.getElementById(id); if (e && e.textContent !== txt) e.textContent = txt; }

///|
extern "js" fn js_host_el_set_hidden(id : String, hidden : Bool) -> Unit =
  #| (id, h) => { const e = document.getElementById(id); if (!e) return; if (h) e.classList.add("hidden"); else e.classList.remove("hidden"); }

///|
extern "js" fn js_host_el_set_attr(id : String, attr : String, val : String) -> Unit =
  #| (id, a, v) => { const e = document.getElementById(id); if (e) e.setAttribute(a, v); }

///|
extern "js" fn js_host_el_set_disabled(id : String, disabled : Bool) -> Unit =
  #| (id, d) => { const e = document.getElementById(id); if (!e) return; e.disabled = !!d; if (d) e.setAttribute("aria-disabled", "true"); else e.removeAttribute("aria-disabled"); }

///|
extern "js" fn js_host_el_clear_children(id : String) -> Unit =
  #| (id) => { const e = document.getElementById(id); if (e) while (e.firstChild) e.removeChild(e.firstChild); }

///|
extern "js" fn js_host_el_get_value(id : String) -> String =
  #| (id) => { const e = document.getElementById(id); return (e && "value" in e) ? String(e.value) : ""; }

///|
extern "js" fn js_host_el_set_value(id : String, val : String) -> Unit =
  #| (id, v) => { const e = document.getElementById(id); if (e && "value" in e) e.value = v; }

///|
extern "js" fn js_host_el_get_checked(id : String) -> Bool =
  #| (id) => { const e = document.getElementById(id); return Boolean(e && "checked" in e && e.checked); }

///|
extern "js" fn js_host_el_set_checked(id : String, c : Bool) -> Unit =
  #| (id, c) => { const e = document.getElementById(id); if (e && "checked" in e) e.checked = !!c; }

///|
extern "js" fn js_host_on_click(id : String, cb : () -> Unit) -> Unit =
  #| (id, cb) => { const e = document.getElementById(id); if (e) e.addEventListener("click", () => cb()); }

///|
extern "js" fn js_host_on_input(id : String, cb : (String) -> Unit) -> Unit =
  #| (id, cb) => { const e = document.getElementById(id); if (e) e.addEventListener("input", () => cb(String(e.value || ""))); }

///|
extern "js" fn js_host_on_change(id : String, cb : (String) -> Unit) -> Unit =
  #| (id, cb) => { const e = document.getElementById(id); if (e) e.addEventListener("change", () => cb(String(e.value || ""))); }

///|
extern "js" fn js_host_on_checked_change(id : String, cb : (Bool) -> Unit) -> Unit =
  #| (id, cb) => { const e = document.getElementById(id); if (e) e.addEventListener("change", () => cb(Boolean(e.checked))); }

///|
extern "js" fn js_host_on_click_selector(sel : String, attr : String, cb : (String, String) -> Unit) -> Unit =
  #| (sel, attr, cb) => {
  #|   const list = document.querySelectorAll(sel);
  #|   for (let i = 0; i < list.length; i++) {
  #|     const el = list[i];
  #|     el.addEventListener("click", () => cb(attr ? String(el.getAttribute(attr) || "") : "", String(el.id || "")));
  #|   }
  #| }

///|
extern "js" fn js_host_on_key_down(cb : (String) -> Unit) -> Unit =
  #| (cb) => { window.addEventListener("keydown", (e) => cb(String(e.code || ""))); }

///|
extern "js" fn js_host_on_key_up(cb : (String) -> Unit) -> Unit =
  #| (cb) => { window.addEventListener("keyup", (e) => cb(String(e.code || ""))); }

///|
extern "js" fn js_host_on_blur(cb : () -> Unit) -> Unit =
  #| (cb) => { window.addEventListener("blur", () => cb()); }

///|
extern "js" fn js_host_on_resize(cb : (Int, Int, Double) -> Unit) -> Unit =
  #| (cb) => { window.addEventListener("resize", () => cb(window.innerWidth | 0, window.innerHeight | 0, window.devicePixelRatio || 1.0)); }

///|
extern "js" fn js_host_on_pointer_down(id : String, cb : (Int, Double, Double) -> Unit) -> Unit =
  #| (id, cb) => { const e = document.getElementById(id); if (e) e.addEventListener("pointerdown", (ev) => cb(ev.button | 0, ev.clientX || 0, ev.clientY || 0)); }

///|
extern "js" fn js_host_on_pointer_up(cb : () -> Unit) -> Unit =
  #| (cb) => { window.addEventListener("pointerup", () => cb()); }

///|
extern "js" fn js_host_on_pointer_move(id : String, cb : (Double, Double, Double, Double, Bool) -> Unit) -> Unit =
  #| (id, cb) => { const e = document.getElementById(id); window.addEventListener("pointermove", (ev) => cb(ev.clientX || 0, ev.clientY || 0, ev.movementX || 0, ev.movementY || 0, document.pointerLockElement === e)); }

///|
extern "js" fn js_host_on_pointer_lock_change(id : String, cb : (Bool) -> Unit) -> Unit =
  #| (id, cb) => { const e = document.getElementById(id); document.addEventListener("pointerlockchange", () => cb(Boolean(e && document.pointerLockElement === e))); }

///|
extern "js" fn js_host_on_file_import(input_id : String, cb : (String) -> Unit) -> Unit =
  #| (id, cb) => {
  #|   const e = document.getElementById(id);
  #|   if (!e) return;
  #|   e.addEventListener("change", () => {
  #|     const f = e.files && e.files[0];
  #|     if (!f) return;
  #|     f.text().then((t) => cb(String(t || ""))).catch(() => {});
  #|     e.value = "";
  #|   });
  #| }

///|
extern "js" fn js_host_trigger_click(id : String) -> Unit =
  #| (id) => { const e = document.getElementById(id); if (e && typeof e.click === "function") e.click(); }

///|
extern "js" fn js_host_download_text(filename : String, content : String) -> Unit =
  #| (name, text) => {
  #|   try {
  #|     const blob = new Blob([text], { type: "application/json" });
  #|     const url = URL.createObjectURL(blob);
  #|     const a = document.createElement("a");
  #|     a.href = url; a.download = name; a.click();
  #|     setTimeout(() => URL.revokeObjectURL(url), 1000);
  #|   } catch (_) {}
  #| }

///|
/// Captures the current frame of canvas `canvas_id` synchronously as a
/// `data:image/png;base64,...` string (empty string on failure). Call inside
/// the animation-frame callback that drew the frame.
extern "js" fn js_host_capture_canvas_png_data_url(canvas_id : String) -> String =
  #| (id) => {
  #|   try {
  #|     const c = document.getElementById(id);
  #|     if (!c || typeof c.toDataURL !== "function") return "";
  #|     const data = c.toDataURL("image/png");
  #|     return data.startsWith("data:image/png;base64,") ? data : "";
  #|   } catch (_) { return ""; }
  #| }

///|
/// Saves a debug bug shot (PNG data URL + state JSON) to the local dev server's
/// default bug-shot directory (`POST /__selunecraft/bugshot`), mirroring silently
/// into OPFS `bugshots/` when available, and falling back to browser downloads
/// on static hosting where the local endpoint is absent.
extern "js" fn js_host_save_debug_snap_payload(
  base : String,
  png_data_url : String,
  json_text : String,
  on_done : (String) -> Unit,
) -> Unit =
  #| (base, pngDataUrl, jsonText, onDone) => {
  #|   const hasPng = typeof pngDataUrl === "string" && pngDataUrl.startsWith("data:image/png;base64,");
  #|   const decodePngBytes = () => {
  #|     if (!hasPng) return null;
  #|     try {
  #|       const bin = atob(pngDataUrl.slice("data:image/png;base64,".length));
  #|       const bytes = new Uint8Array(bin.length);
  #|       for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
  #|       return bytes.length > 0 ? bytes : null;
  #|     } catch (_) { return null; }
  #|   };
  #|   const triggerDownload = (blob, name) => {
  #|     try {
  #|       const url = URL.createObjectURL(blob);
  #|       const a = document.createElement("a");
  #|       a.href = url; a.download = name; a.click();
  #|       setTimeout(() => URL.revokeObjectURL(url), 1000);
  #|     } catch (_) {}
  #|   };
  #|   const mirrorToOpfs = () => {
  #|     try {
  #|       if (!navigator.storage || typeof navigator.storage.getDirectory !== "function") return;
  #|       navigator.storage.getDirectory().then(async (root) => {
  #|         const dir = await root.getDirectoryHandle("bugshots", { create: true });
  #|         const bytes = decodePngBytes();
  #|         if (bytes) {
  #|           const fh = await dir.getFileHandle(base + ".png", { create: true });
  #|           const w = await fh.createWritable();
  #|           await w.write(bytes); await w.close();
  #|         }
  #|         const jh = await dir.getFileHandle(base + ".json", { create: true });
  #|         const jw = await jh.createWritable();
  #|         await jw.write(String(jsonText)); await jw.close();
  #|       }).catch(() => {});
  #|     } catch (_) {}
  #|   };
  #|   const fallbackDownload = () => {
  #|     const bytes = decodePngBytes();
  #|     if (bytes) triggerDownload(new Blob([bytes], { type: "image/png" }), base + ".png");
  #|     setTimeout(() => {
  #|       triggerDownload(new Blob([String(jsonText)], { type: "application/json;charset=utf-8" }), base + ".json");
  #|     }, 300);
  #|     try { onDone(bytes ? "Saved debug PNG + state JSON" : "Saved state JSON (screenshot not available)"); } catch (_) {}
  #|   };
  #|   mirrorToOpfs();
  #|   try {
  #|     if (typeof fetch !== "function") { fallbackDownload(); return; }
  #|     fetch("/__selunecraft/bugshot", {
  #|       method: "POST",
  #|       headers: { "Content-Type": "application/json" },
  #|       body: JSON.stringify({ base, pngDataUrl: hasPng ? pngDataUrl : "", stateJson: String(jsonText) }),
  #|     })
  #|       .then((res) => (res && res.ok ? res.json() : null))
  #|       .then((info) => {
  #|         if (info && info.ok) {
  #|           const dir = typeof info.dir === "string" && info.dir.length > 0 ? info.dir : "target/bugshots";
  #|           const file = hasPng ? (info.pngFile || (base + ".png")) : (info.jsonFile || (base + ".json"));
  #|           try { onDone("Saved bug shot -> " + dir + "/" + file); } catch (_) {}
  #|         } else {
  #|           fallbackDownload();
  #|         }
  #|       })
  #|       .catch(() => { fallbackDownload(); });
  #|   } catch (_) {
  #|     fallbackDownload();
  #|   }
  #| }

///|
/// Encodes the canvas as PNG and starts a download. A WebGL canvas without
/// preserveDrawingBuffer holds its frame only until the browser composites, so
/// call this in the same animation-frame callback that drew the frame.
extern "js" fn js_host_capture_canvas_png_download(canvas_id : String, filename : String) -> Bool =
  #| (id, name) => {
  #|   try {
  #|     const c = document.getElementById(id);
  #|     if (!c || typeof c.toDataURL !== "function") return false;
  #|     const data = c.toDataURL("image/png");
  #|     const comma = data.indexOf(",");
  #|     if (!data.startsWith("data:image/png") || comma < 0) return false;
  #|     const bin = atob(data.slice(comma + 1));
  #|     const bytes = new Uint8Array(bin.length);
  #|     for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
  #|     const url = URL.createObjectURL(new Blob([bytes], { type: "image/png" }));
  #|     const a = document.createElement("a");
  #|     a.href = url; a.download = name; a.click();
  #|     setTimeout(() => URL.revokeObjectURL(url), 1000);
  #|     return bytes.length > 0;
  #|   } catch (_) { return false; }
  #| }

///|
extern "js" fn js_host_page_info_json() -> String =
  #| () => {
  #|   try {
  #|     let v = "";
  #|     for (const s of document.scripts) {
  #|       const m = /[?&]v=([0-9A-Za-z._-]+)/.exec(s.src || "");
  #|       if (m) { v = m[1]; break; }
  #|     }
  #|     return JSON.stringify({
  #|       url: String(window.location.href),
  #|       bundleVersion: v,
  #|       userAgent: String(navigator.userAgent),
  #|       devicePixelRatio: window.devicePixelRatio || 1,
  #|       innerWidth: window.innerWidth, innerHeight: window.innerHeight,
  #|     });
  #|   } catch (_) { return "{}"; }
  #| }

///|
extern "js" fn js_host_fetch_bytes(url : String, on_done : (Bool, Bytes) -> Unit) -> Unit =
  #| (u, cb) => {
  #|   fetch(u).then((r) => r.ok ? r.arrayBuffer() : Promise.reject(new Error("http"))).then(
  #|     (ab) => cb(true, new Uint8Array(ab)),
  #|     () => cb(false, new Uint8Array(0))
  #|   );
  #| }

///|
extern "js" fn js_host_fetch_text(url : String, on_done : (Bool, String) -> Unit) -> Unit =
  #| (u, cb) => {
  #|   fetch(u).then((r) => r.ok ? r.text() : Promise.reject(new Error("http"))).then(
  #|     (t) => cb(true, String(t || "")),
  #|     () => cb(false, "")
  #|   );
  #| }

///|
extern "js" fn js_host_set_interval(ms : Int, cb : () -> Unit) -> Int =
  #| (ms, cb) => setInterval(() => cb(), ms) | 0

///|
extern "js" fn js_host_clear_interval(id : Int) -> Unit =
  #| (id) => { if (id > 0) clearInterval(id); }

///|
extern "js" fn js_host_set_timeout(ms : Int, cb : () -> Unit) -> Int =
  #| (ms, cb) => setTimeout(() => cb(), ms) | 0

///|
extern "js" fn js_host_clear_timeout(id : Int) -> Unit =
  #| (id) => { if (id > 0) clearTimeout(id); }

///|
extern "js" fn js_host_update_render_stats(
  draw_calls : Int,
  packed_subchunks : Int,
  packed_draws : Int,
  use_packed : Bool,
  frames_rendered : Int,
) -> Unit =
  #| (dc, psc, pdc, up, fr) => {
  #|   const s = globalThis.__jv3_rstats || (globalThis.__jv3_rstats = { drawCalls: 0, packedSubchunkCount: 0, packedDrawCalls: 0, usePackedVertices: false, framesRendered: 0 });
  #|   s.drawCalls = dc; s.packedSubchunkCount = psc; s.packedDrawCalls = pdc; s.usePackedVertices = !!up; s.framesRendered = fr;
  #| }

///|
extern "js" fn js_host_el_append_child(
  parent_id : String,
  tag : String,
  id : String,
  cls : String,
  txt : String,
) -> Unit =
  #| (pid, tag, id, cls, txt) => {
  #|   const p = document.getElementById(pid);
  #|   if (!p) return;
  #|   const el = document.createElement(tag);
  #|   if (id) el.id = id;
  #|   if (cls) el.className = cls;
  #|   if (txt) el.textContent = txt;
  #|   if (tag === "button") el.type = "button";
  #|   p.appendChild(el);
  #| }

///|
extern "js" fn js_host_el_set_class(id : String, cls : String, on : Bool) -> Unit =
  #| (id, cls, on) => { const e = document.getElementById(id); if (!e) return; if (on) e.classList.add(cls); else e.classList.remove(cls); }

///|
extern "js" fn js_host_el_set_bg(id : String, color : String) -> Unit =
  #| (id, color) => { const e = document.getElementById(id); if (e) e.style.background = color; }

///|
extern "js" fn js_host_on_wheel(cb : (Double) -> Unit) -> Unit =
  #| (cb) => { window.addEventListener("wheel", (e) => cb(Number(e.deltaY || 0)), { passive: true }); }

///|
/// App-agnostic global host bridge registration (Audit P2-15: caller supplies `global_name` and method names).
extern "js" fn js_host_expose_runtime_bridge(
  global_name : String,
  is_playing_fn : () -> Bool,
  enable_v3_fn : (Bool) -> Bool,
  get_state_json_fn : () -> String,
  get_yaw_fn : () -> Double,
  get_pitch_fn : () -> Double,
  select_slot_fn : (Int) -> Int,
  is_chunk_pending_fn : (Int, Int) -> Bool,
  break_block_fn : () -> Int,
  place_block_fn : () -> Int,
  load_chunk_fn : (Int, Int, (Bool, Double, Bytes) -> Unit) -> Unit,
  save_world_fn : ((Int) -> Unit) -> Unit,
  dispatch_sync_fn : (String, String) -> String,
) -> Unit =
  #| (globalName, isPlaying, enableV3, getStateJson, getYaw, getPitch, selectSlot, isChunkPending, breakBlock, placeBlock, loadChunk, saveWorld, dispatchSync) => {
  #|   const rstats = globalThis.__jv3_rstats || (globalThis.__jv3_rstats = { drawCalls: 0, packedSubchunkCount: 0, packedDrawCalls: 0, usePackedVertices: false, framesRendered: 0 });
  #|   const callJson = (op, arg) => {
  #|     const raw = dispatchSync(op, arg === undefined ? "" : (typeof arg === "string" ? arg : JSON.stringify(arg)));
  #|     if (!raw) return null;
  #|     try { return JSON.parse(raw); } catch (_) { return raw; }
  #|   };
  #|   const api = {
  #|     ready: true,
  #|     isPlaying: () => Boolean(isPlaying()),
  #|     enableV3Mode: (on) => Boolean(enableV3(Boolean(on))),
  #|     getState: () => { try { return JSON.parse(getStateJson()); } catch (_) { return null; } },
  #|     getCamera: () => ({ yaw: Number(getYaw()), pitch: Number(getPitch()) }),
  #|     selectSlot: (s) => selectSlot(s | 0) | 0,
  #|     getRenderStats: () => rstats,
  #|     isChunkPending: (cx, cz) => Boolean(isChunkPending(cx | 0, cz | 0)),
  #|     breakBlock: () => breakBlock() | 0,
  #|     placeBlock: () => placeBlock() | 0,
  #|     loadChunkFromOpfs: (cx, cz) => new Promise((resolve) => {
  #|       loadChunk(cx | 0, cz | 0, (found, rev, bytes) => resolve({ ok: true, found: Boolean(found), revision: rev, byteLength: bytes ? bytes.length : 0, bytes: found ? bytes : null }));
  #|     }),
  #|     saveWorld: () => new Promise((resolve) => {
  #|       saveWorld((bytes) => {
  #|         const b = bytes | 0;
  #|         if (b < 0) resolve({ ok: false, bytes: 0, conflict: true });
  #|         else resolve({ ok: b > 0, bytes: b, conflict: false });
  #|       });
  #|     }),
  #|     dispatch: callJson,
  #|   };
  #|   window[globalName] = api;
  #| }

///|
extern "js" fn js_host_bind_api_method(
  global_name : String,
  method_name : String,
  op_name : String,
) -> Unit =
  #| (g, m, op) => {
  #|   const api = window[g];
  #|   if (api && typeof api.dispatch === "function") {
  #|     api[m] = (...args) => api.dispatch(op, args.length <= 1 ? args[0] : args);
  #|   }
  #| }

///|
extern "js" fn js_host_bind_window_getter(
  global_name : String,
  prop_name : String,
  op_name : String,
) -> Unit =
  #| (g, p, op) => {
  #|   window[p] = (...args) => {
  #|     const api = window[g];
  #|     return api && typeof api.dispatch === "function"
  #|       ? api.dispatch(op, args.length <= 1 ? args[0] : args)
  #|       : null;
  #|   };
  #| }

///|
pub fn host_is_browser() -> Bool {
  js_host_is_browser()
}

///|
pub fn host_now_ms() -> Double {
  js_host_now_ms()
}

///|
pub fn host_perf_now_ms() -> Double {
  js_host_perf_now_ms()
}

///|
pub fn host_window_width() -> Int {
  js_host_win_w()
}

///|
pub fn host_window_height() -> Int {
  js_host_win_h()
}

///|
pub fn host_window_dpr() -> Double {
  js_host_win_dpr()
}

///|
pub fn host_query_param(name : String) -> String {
  js_host_query_param(name)
}

///|
pub fn host_storage_get(key : String) -> String {
  js_host_storage_get(key)
}

///|
pub fn host_storage_set(key : String, val : String) -> Unit {
  js_host_storage_set(key, val)
}

///|
pub fn host_storage_set_checked(key : String, val : String) -> Bool {
  js_host_storage_set_checked(key, val)
}

///|
pub fn host_el_set_text(id : String, text : String) -> Unit {
  js_host_el_set_text(id, text)
}

///|
pub fn host_el_set_hidden(id : String, hidden : Bool) -> Unit {
  js_host_el_set_hidden(id, hidden)
}

///|
pub fn host_el_set_attr(id : String, attr : String, val : String) -> Unit {
  js_host_el_set_attr(id, attr, val)
}

///|
pub fn host_el_set_disabled(id : String, disabled : Bool) -> Unit {
  js_host_el_set_disabled(id, disabled)
}

///|
pub fn host_el_clear_children(id : String) -> Unit {
  js_host_el_clear_children(id)
}

///|
pub fn host_el_get_value(id : String) -> String {
  js_host_el_get_value(id)
}

///|
pub fn host_el_set_value(id : String, val : String) -> Unit {
  js_host_el_set_value(id, val)
}

///|
pub fn host_el_get_checked(id : String) -> Bool {
  js_host_el_get_checked(id)
}

///|
pub fn host_el_set_checked(id : String, checked : Bool) -> Unit {
  js_host_el_set_checked(id, checked)
}

///|
pub fn host_on_click(id : String, cb : () -> Unit) -> Unit {
  js_host_on_click(id, cb)
}

///|
pub fn host_on_input(id : String, cb : (String) -> Unit) -> Unit {
  js_host_on_input(id, cb)
}

///|
pub fn host_on_change(id : String, cb : (String) -> Unit) -> Unit {
  js_host_on_change(id, cb)
}

///|
pub fn host_on_checked_change(id : String, cb : (Bool) -> Unit) -> Unit {
  js_host_on_checked_change(id, cb)
}

///|
pub fn host_on_click_selector(
  selector : String,
  attr : String,
  cb : (String, String) -> Unit,
) -> Unit {
  js_host_on_click_selector(selector, attr, cb)
}

///|
pub fn host_on_key_down(cb : (String) -> Unit) -> Unit {
  js_host_on_key_down(cb)
}

///|
pub fn host_on_key_up(cb : (String) -> Unit) -> Unit {
  js_host_on_key_up(cb)
}

///|
pub fn host_on_blur(cb : () -> Unit) -> Unit {
  js_host_on_blur(cb)
}

///|
pub fn host_on_resize(cb : (Int, Int, Double) -> Unit) -> Unit {
  js_host_on_resize(cb)
}

///|
pub fn host_on_pointer_down(
  canvas_id : String,
  cb : (Int, Double, Double) -> Unit,
) -> Unit {
  js_host_on_pointer_down(canvas_id, cb)
}

///|
pub fn host_on_pointer_up(cb : () -> Unit) -> Unit {
  js_host_on_pointer_up(cb)
}

///|
pub fn host_on_pointer_move(
  canvas_id : String,
  cb : (Double, Double, Double, Double, Bool) -> Unit,
) -> Unit {
  js_host_on_pointer_move(canvas_id, cb)
}

///|
pub fn host_on_pointer_lock_change(
  canvas_id : String,
  cb : (Bool) -> Unit,
) -> Unit {
  js_host_on_pointer_lock_change(canvas_id, cb)
}

///|
pub fn host_on_file_import(input_id : String, cb : (String) -> Unit) -> Unit {
  js_host_on_file_import(input_id, cb)
}

///|
pub fn host_trigger_click(id : String) -> Unit {
  js_host_trigger_click(id)
}

///|
pub fn host_download_text(filename : String, content : String) -> Unit {
  js_host_download_text(filename, content)
}

///|
/// Captures the current frame of `canvas_id` as a `data:image/png;base64,...` string.
pub fn host_capture_canvas_png_data_url(canvas_id : String) -> String {
  js_host_capture_canvas_png_data_url(canvas_id)
}

///|
/// Saves a debug bug shot (PNG data URL + state JSON) to the local dev server's
/// default bug-shot folder (`target/bugshots/`), falling back to browser downloads
/// on static hosting. Calls `on_done` with a short status message.
pub fn host_save_debug_snap_payload(
  base : String,
  png_data_url : String,
  json_text : String,
  on_done : (String) -> Unit,
) -> Unit {
  js_host_save_debug_snap_payload(base, png_data_url, json_text, on_done)
}

///|
/// Saves the current frame of canvas `canvas_id` as a PNG download named `filename`.
/// Returns false when the canvas is missing or the browser refuses. Call it in the
/// animation-frame callback that drew the frame.
pub fn host_capture_canvas_png_download(
  canvas_id : String,
  filename : String,
) -> Bool {
  js_host_capture_canvas_png_download(canvas_id, filename)
}

///|
/// JSON object with the page URL, the bundle cache-bust version, the user agent and
/// the window size (`{}` when there is no page).
pub fn host_page_info_json() -> String {
  js_host_page_info_json()
}

///|
pub fn host_fetch_bytes(
  url : String,
  on_done : (Bool, Bytes) -> Unit,
) -> Unit {
  js_host_fetch_bytes(url, on_done)
}

///|
pub fn host_fetch_text(
  url : String,
  on_done : (Bool, String) -> Unit,
) -> Unit {
  js_host_fetch_text(url, on_done)
}

///|
pub fn host_set_interval(ms : Int, cb : () -> Unit) -> Int {
  js_host_set_interval(ms, cb)
}

///|
pub fn host_clear_interval(id : Int) -> Unit {
  js_host_clear_interval(id)
}

///|
pub fn host_set_timeout(ms : Int, cb : () -> Unit) -> Int {
  js_host_set_timeout(ms, cb)
}

///|
pub fn host_clear_timeout(id : Int) -> Unit {
  js_host_clear_timeout(id)
}

///|
pub fn host_update_render_stats(
  draw_calls : Int,
  packed_subchunks : Int,
  packed_draws : Int,
  use_packed : Bool,
  frames_rendered : Int,
) -> Unit {
  js_host_update_render_stats(
    draw_calls, packed_subchunks, packed_draws, use_packed, frames_rendered,
  )
}

///|
pub fn host_el_append_child(
  parent_id : String,
  tag : String,
  id : String,
  class_name : String,
  text : String,
) -> Unit {
  js_host_el_append_child(parent_id, tag, id, class_name, text)
}

///|
pub fn host_el_set_class(
  id : String,
  class_name : String,
  enabled : Bool,
) -> Unit {
  js_host_el_set_class(id, class_name, enabled)
}

///|
pub fn host_el_set_bg_color(id : String, color : String) -> Unit {
  js_host_el_set_bg(id, color)
}

///|
pub fn host_on_wheel(cb : (Double) -> Unit) -> Unit {
  js_host_on_wheel(cb)
}

///|
pub fn host_expose_runtime_bridge(
  global_name : String,
  is_playing_fn : () -> Bool,
  enable_v3_fn : (Bool) -> Bool,
  get_state_json_fn : () -> String,
  get_yaw_fn : () -> Double,
  get_pitch_fn : () -> Double,
  select_slot_fn : (Int) -> Int,
  is_chunk_pending_fn : (Int, Int) -> Bool,
  break_block_fn : () -> Int,
  place_block_fn : () -> Int,
  load_chunk_fn : (Int, Int, (Bool, Double, Bytes) -> Unit) -> Unit,
  save_world_fn : ((Int) -> Unit) -> Unit,
  dispatch_sync_fn : (String, String) -> String,
) -> Unit {
  js_host_expose_runtime_bridge(
    global_name, is_playing_fn, enable_v3_fn, get_state_json_fn, get_yaw_fn, get_pitch_fn,
    select_slot_fn, is_chunk_pending_fn, break_block_fn, place_block_fn, load_chunk_fn,
    save_world_fn, dispatch_sync_fn,
  )
}

///|
pub fn host_bind_api_method(
  global_name : String,
  method_name : String,
  op_name : String,
) -> Unit {
  js_host_bind_api_method(global_name, method_name, op_name)
}

///|
pub fn host_bind_window_getter(
  global_name : String,
  prop_name : String,
  op_name : String,
) -> Unit {
  js_host_bind_window_getter(global_name, prop_name, op_name)
}

///|
extern "js" fn js_host_cpu_cores() -> Int =
  #| () => (typeof navigator !== "undefined" && navigator.hardwareConcurrency ? (navigator.hardwareConcurrency | 0) : 0)

///|
extern "js" fn js_host_heap_used_kib() -> Int =
  #| () => (typeof performance !== "undefined" && performance.memory ? Math.round(performance.memory.usedJSHeapSize / 1024) | 0 : -1)

///|
extern "js" fn js_host_heap_total_kib() -> Int =
  #| () => (typeof performance !== "undefined" && performance.memory ? Math.round(performance.memory.totalJSHeapSize / 1024) | 0 : -1)

///|
extern "js" fn js_host_heap_limit_kib() -> Int =
  #| () => (typeof performance !== "undefined" && performance.memory ? Math.round(performance.memory.jsHeapSizeLimit / 1024) | 0 : -1)

///|
extern "js" fn js_host_is_wasm_gc_preview() -> Bool =
  #| () => Boolean(globalThis.__jv3_wasm_abi_preview && globalThis.__jv3_wasm_abi_preview.ok)

///|
pub fn host_cpu_cores() -> Int {
  js_host_cpu_cores()
}

///|
pub fn host_heap_used_kib() -> Int {
  js_host_heap_used_kib()
}

///|
pub fn host_heap_total_kib() -> Int {
  js_host_heap_total_kib()
}

///|
pub fn host_heap_limit_kib() -> Int {
  js_host_heap_limit_kib()
}

///|
pub fn host_is_wasm_gc_preview() -> Bool {
  js_host_is_wasm_gc_preview()
}

///|
extern "js" fn js_host_request_pointer_lock_opts(
  id : String,
  unadjusted : Bool,
  on_ok : () -> Unit,
  on_err : (String) -> Unit,
) -> Int =
  #| (id, unadj, onOk, onErr) => {
  #|   const e = document.getElementById(id);
  #|   if (!e || typeof e.requestPointerLock !== "function") return 0;
  #|   try {
  #|     const p = unadj ? e.requestPointerLock({ unadjustedMovement: true }) : e.requestPointerLock();
  #|     if (p && typeof p.then === "function") {
  #|       p.then(
  #|         () => onOk(),
  #|         (err) => onErr(String((err && err.name) ? err.name : (err || "Error")))
  #|       );
  #|       return 1;
  #|     }
  #|     return 2;
  #|   } catch (err) {
  #|     onErr(String((err && err.name) ? err.name : (err || "Error")));
  #|     return -1;
  #|   }
  #| }

///|
extern "js" fn js_host_exit_pointer_lock() -> Bool =
  #| () => { if (typeof document !== "undefined" && typeof document.exitPointerLock === "function") { try { document.exitPointerLock(); return true; } catch (_) {} } return false; }

///|
extern "js" fn js_host_is_pointer_locked(id : String) -> Bool =
  #| (id) => { const e = document.getElementById(id); return Boolean(e && document.pointerLockElement === e); }

///|
extern "js" fn js_host_on_pointer_lock_error(cb : () -> Unit) -> Unit =
  #| (cb) => { document.addEventListener("pointerlockerror", () => cb()); }

///|
extern "js" fn js_host_has_focus() -> Bool =
  #| () => (typeof document !== "undefined" && typeof document.hasFocus === "function") ? Boolean(document.hasFocus()) : true

///|
extern "js" fn js_host_is_doc_hidden() -> Bool =
  #| () => Boolean(typeof document !== "undefined" && document.visibilityState === "hidden")

///|
extern "js" fn js_host_user_activation_active() -> Bool =
  #| () => Boolean(typeof navigator !== "undefined" && navigator.userActivation && navigator.userActivation.isActive)

///|
extern "js" fn js_host_is_linux_platform() -> Bool =
  #| () => { const ua = (typeof navigator !== "undefined" && navigator.userAgent) ? navigator.userAgent : ""; return /linux/i.test(ua) && !/android/i.test(ua); }

///|
extern "js" fn js_host_el_focus(id : String) -> Unit =
  #| (id) => { const e = document.getElementById(id); if (e && typeof e.focus === "function") { try { e.focus({ preventScroll: true }); } catch (_) {} } }

///|
extern "js" fn js_host_blur_active_button(canvas_id : String) -> Unit =
  #| (cid) => { const a = document.activeElement; const c = document.getElementById(cid); if (a && a !== c && a.tagName === "BUTTON") { try { a.blur(); } catch (_) {} } }

///|
extern "js" fn js_host_active_element_is_editable() -> Bool =
  #| () => { const a = typeof document !== "undefined" ? document.activeElement : null; if (!a) return false; const t = a.tagName || ""; return t === "INPUT" || t === "TEXTAREA" || t === "SELECT" || Boolean(a.isContentEditable); }

///|
extern "js" fn js_host_active_element_id() -> String =
  #| () => { const a = typeof document !== "undefined" ? document.activeElement : null; return a ? String(a.id || (a.tagName || "").toLowerCase()) : ""; }

///|
extern "js" fn js_host_active_element_in_hud(canvas_id : String) -> Bool =
  #| (cid) => { const a = typeof document !== "undefined" ? document.activeElement : null; const c = document.getElementById(cid); return Boolean(a && a !== c && a !== document.body && a.closest && a.closest("#hud-right, #hud-left, #hotbar-wrap, #audio-unlock-banner, #input-recovery-hint, #look-hint")); }

///|
extern "js" fn js_host_on_visibility_change(cb : (Bool) -> Unit) -> Unit =
  #| (cb) => { document.addEventListener("visibilitychange", () => cb(document.visibilityState === "hidden")); }

///|
extern "js" fn js_host_on_pagehide(cb : () -> Unit) -> Unit =
  #| (cb) => { window.addEventListener("pagehide", () => cb()); }

///|
extern "js" fn js_host_on_focusin(cb : () -> Unit) -> Unit =
  #| (cb) => { document.addEventListener("focusin", () => cb()); }

///|
extern "js" fn js_host_on_focusout(cb : (Bool) -> Unit) -> Unit =
  #| (cb) => { document.addEventListener("focusout", (e) => { const rt = e && e.relatedTarget; const t = rt ? (rt.tagName || "") : ""; const isEd = Boolean(rt && (t === "INPUT" || t === "TEXTAREA" || t === "SELECT" || rt.isContentEditable)); cb(isEd); }); }

///|
extern "js" fn js_host_queue_microtask(cb : () -> Unit) -> Unit =
  #| (cb) => { if (typeof queueMicrotask === "function") queueMicrotask(() => cb()); else Promise.resolve().then(() => cb()); }

///|
extern "js" fn js_host_on_pointer_down_full(
  id : String,
  cb : (Int, Int, Int, Double, Double, Bool, Bool) -> Unit,
) -> Unit =
  #| (id, cb) => {
  #|   const e = document.getElementById(id);
  #|   if (!e) return;
  #|   e.addEventListener("contextmenu", (ev) => ev.preventDefault());
  #|   e.addEventListener("pointerdown", (ev) => {
  #|     const pid = typeof ev.pointerId === "number" ? (ev.pointerId | 0) : -9001;
  #|     const btns = typeof ev.buttons === "number" ? (ev.buttons | 0) : -1;
  #|     cb(pid, ev.button | 0, btns, Number(ev.clientX || 0), Number(ev.clientY || 0), Boolean(ev.shiftKey), Boolean(ev.isTrusted));
  #|   });
  #| }

///|
extern "js" fn js_host_on_pointer_move_full(
  id : String,
  cb : (Int, Int, Double, Double, Double, Double, Bool, Bool) -> Unit,
) -> Unit =
  #| (id, cb) => {
  #|   const el = document.getElementById(id);
  #|   window.addEventListener("pointermove", (ev) => {
  #|     const locked = Boolean(el && document.pointerLockElement === el);
  #|     const pid = typeof ev.pointerId === "number" ? (ev.pointerId | 0) : -9001;
  #|     const btns = typeof ev.buttons === "number" ? (ev.buttons | 0) : -1;
  #|     const trusted = Boolean(ev.isTrusted);
  #|     const coal = typeof ev.getCoalescedEvents === "function" ? ev.getCoalescedEvents() : null;
  #|     if (coal && coal.length > 0) {
  #|       if (locked) {
  #|         let coalAbsSum = 0;
  #|         for (let i = 0; i < coal.length; i++) {
  #|           const it = coal[i];
  #|           coalAbsSum += Math.abs(Number(it.movementX ?? 0)) + Math.abs(Number(it.movementY ?? 0));
  #|         }
  #|         if (coalAbsSum > 0) {
  #|           for (let i = 0; i < coal.length; i++) {
  #|             const it = coal[i];
  #|             const mx = Number(it.movementX ?? 0);
  #|             const my = Number(it.movementY ?? 0);
  #|             if (mx !== 0 || my !== 0) {
  #|               cb(pid, btns, Number(it.clientX ?? ev.clientX ?? 0), Number(it.clientY ?? ev.clientY ?? 0), mx, my, locked, trusted);
  #|             }
  #|           }
  #|         } else {
  #|           cb(pid, btns, Number(ev.clientX ?? 0), Number(ev.clientY ?? 0), Number(ev.movementX ?? 0), Number(ev.movementY ?? 0), locked, trusted);
  #|         }
  #|       } else {
  #|         for (let i = 0; i < coal.length; i++) {
  #|           const it = coal[i];
  #|           cb(pid, btns, Number(it.clientX ?? ev.clientX ?? 0), Number(it.clientY ?? ev.clientY ?? 0), Number(it.movementX ?? 0), Number(it.movementY ?? 0), locked, trusted);
  #|         }
  #|       }
  #|     } else {
  #|       cb(pid, btns, Number(ev.clientX ?? 0), Number(ev.clientY ?? 0), Number(ev.movementX ?? 0), Number(ev.movementY ?? 0), locked, trusted);
  #|     }
  #|   });
  #| }

///|
extern "js" fn js_host_on_pointer_up_full(cb : (Int, Int, Bool) -> Unit) -> Unit =
  #| (cb) => {
  #|   window.addEventListener("pointerup", (ev) => {
  #|     const pid = typeof ev.pointerId === "number" ? (ev.pointerId | 0) : -9001;
  #|     cb(pid, ev.button | 0, Boolean(ev.shiftKey));
  #|   });
  #| }

///|
extern "js" fn js_host_on_pointer_cancel(cb : (Int) -> Unit) -> Unit =
  #| (cb) => {
  #|   window.addEventListener("pointercancel", (ev) => {
  #|     const pid = typeof ev.pointerId === "number" ? (ev.pointerId | 0) : -1;
  #|     cb(pid);
  #|   });
  #| }

///|
extern "js" fn js_host_on_lost_pointer_capture(id : String, cb : (Int) -> Unit) -> Unit =
  #| (id, cb) => {
  #|   const e = document.getElementById(id);
  #|   if (!e) return;
  #|   e.addEventListener("lostpointercapture", (ev) => {
  #|     const pid = typeof ev.pointerId === "number" ? (ev.pointerId | 0) : -1;
  #|     cb(pid);
  #|   });
  #| }

///|
extern "js" fn js_host_set_pointer_capture(id : String, pid : Int) -> Bool =
  #| (id, pid) => { const e = document.getElementById(id); if (!e || typeof e.setPointerCapture !== "function") return false; try { e.setPointerCapture(pid); return true; } catch (_) { return false; } }

///|
extern "js" fn js_host_release_pointer_capture(id : String, pid : Int) -> Unit =
  #| (id, pid) => { const e = document.getElementById(id); if (!e || typeof e.releasePointerCapture !== "function") return; try { if (!e.hasPointerCapture || e.hasPointerCapture(pid)) e.releasePointerCapture(pid); } catch (_) {} }

///|
extern "js" fn js_host_on_key_down_capture(
  cb : (String, Bool, Bool, Bool, Bool) -> Bool,
) -> Unit =
  #| (cb) => {
  #|   window.addEventListener("keydown", (e) => {
  #|     if (cb(String(e.code || ""), Boolean(e.repeat), Boolean(e.ctrlKey), Boolean(e.metaKey), Boolean(e.altKey))) {
  #|       e.preventDefault();
  #|       e.stopImmediatePropagation();
  #|     }
  #|   }, true);
  #| }

///|
extern "js" fn js_host_on_key_down_ex(
  cb : (String, Bool, Bool, Bool, Bool) -> Bool,
) -> Unit =
  #| (cb) => {
  #|   window.addEventListener("keydown", (e) => {
  #|     if (cb(String(e.code || ""), Boolean(e.repeat), Boolean(e.ctrlKey), Boolean(e.metaKey), Boolean(e.altKey))) {
  #|       e.preventDefault();
  #|     }
  #|   });
  #| }

///|
pub fn host_request_pointer_lock_opts(
  id : String,
  unadjusted : Bool,
  on_ok : () -> Unit,
  on_err : (String) -> Unit,
) -> Int {
  js_host_request_pointer_lock_opts(id, unadjusted, on_ok, on_err)
}

///|
pub fn host_exit_pointer_lock() -> Bool {
  js_host_exit_pointer_lock()
}

///|
pub fn host_is_pointer_locked(id : String) -> Bool {
  js_host_is_pointer_locked(id)
}

///|
pub fn host_on_pointer_lock_error(cb : () -> Unit) -> Unit {
  js_host_on_pointer_lock_error(cb)
}

///|
pub fn host_has_focus() -> Bool {
  js_host_has_focus()
}

///|
pub fn host_is_doc_hidden() -> Bool {
  js_host_is_doc_hidden()
}

///|
pub fn host_user_activation_active() -> Bool {
  js_host_user_activation_active()
}

///|
pub fn host_is_linux_platform() -> Bool {
  js_host_is_linux_platform()
}

///|
pub fn host_el_focus(id : String) -> Unit {
  js_host_el_focus(id)
}

///|
pub fn host_blur_active_button(canvas_id : String) -> Unit {
  js_host_blur_active_button(canvas_id)
}

///|
pub fn host_active_element_is_editable() -> Bool {
  js_host_active_element_is_editable()
}

///|
pub fn host_active_element_id() -> String {
  js_host_active_element_id()
}

///|
pub fn host_active_element_in_hud(canvas_id : String) -> Bool {
  js_host_active_element_in_hud(canvas_id)
}

///|
pub fn host_on_visibility_change(cb : (Bool) -> Unit) -> Unit {
  js_host_on_visibility_change(cb)
}

///|
pub fn host_on_pagehide(cb : () -> Unit) -> Unit {
  js_host_on_pagehide(cb)
}

///|
pub fn host_on_focusin(cb : () -> Unit) -> Unit {
  js_host_on_focusin(cb)
}

///|
pub fn host_on_focusout(cb : (Bool) -> Unit) -> Unit {
  js_host_on_focusout(cb)
}

///|
pub fn host_queue_microtask(cb : () -> Unit) -> Unit {
  js_host_queue_microtask(cb)
}

///|
pub fn host_on_pointer_down_full(
  id : String,
  cb : (Int, Int, Int, Double, Double, Bool, Bool) -> Unit,
) -> Unit {
  js_host_on_pointer_down_full(id, cb)
}

///|
pub fn host_on_pointer_move_full(
  id : String,
  cb : (Int, Int, Double, Double, Double, Double, Bool, Bool) -> Unit,
) -> Unit {
  js_host_on_pointer_move_full(id, cb)
}

///|
pub fn host_on_pointer_up_full(cb : (Int, Int, Bool) -> Unit) -> Unit {
  js_host_on_pointer_up_full(cb)
}

///|
pub fn host_on_pointer_cancel(cb : (Int) -> Unit) -> Unit {
  js_host_on_pointer_cancel(cb)
}

///|
pub fn host_on_lost_pointer_capture(id : String, cb : (Int) -> Unit) -> Unit {
  js_host_on_lost_pointer_capture(id, cb)
}

///|
pub fn host_set_pointer_capture(id : String, pid : Int) -> Bool {
  js_host_set_pointer_capture(id, pid)
}

///|
pub fn host_release_pointer_capture(id : String, pid : Int) -> Unit {
  js_host_release_pointer_capture(id, pid)
}

///|
pub fn host_on_key_down_capture(
  cb : (String, Bool, Bool, Bool, Bool) -> Bool,
) -> Unit {
  js_host_on_key_down_capture(cb)
}

///|
pub fn host_on_key_down_ex(
  cb : (String, Bool, Bool, Bool, Bool) -> Bool,
) -> Unit {
  js_host_on_key_down_ex(cb)
}

///|
extern "js" fn js_host_el_set_svg_markup(id : String, markup : String) -> Unit =
  #| (id, markup) => {
  #|   const host = document.getElementById(id);
  #|   if (!host) return;
  #|   if (!markup) { host.replaceChildren(); return; }
  #|   const ALLOWED = new Set(["svg","path","circle","rect","polygon","line","g","defs","linearGradient","stop","ellipse"]);
  #|   const SVG_NS = "http://www.w3.org/2000/svg";
  #|   const doc = new DOMParser().parseFromString('<svg xmlns="http://www.w3.org/2000/svg">' + markup + "</svg>", "image/svg+xml");
  #|   const root = doc && doc.documentElement;
  #|   if (!root || root.querySelector("parsererror")) return;
  #|   const cloneSafe = (node) => {
  #|     if (!node || node.nodeType !== 1) return null;
  #|     const tag = node.localName;
  #|     if (!ALLOWED.has(tag)) return null;
  #|     const out = document.createElementNS(SVG_NS, tag);
  #|     const attrs = node.attributes;
  #|     for (let i = 0; i < attrs.length; i++) {
  #|       const a = attrs[i];
  #|       const nm = a.name;
  #|       const low = nm.toLowerCase();
  #|       if (low.startsWith("on") || low === "style" || low === "href" || low === "xlink:href") continue;
  #|       out.setAttribute(nm, a.value);
  #|     }
  #|     for (let c = node.firstChild; c; c = c.nextSibling) {
  #|       const child = cloneSafe(c);
  #|       if (child) out.appendChild(child);
  #|     }
  #|     return out;
  #|   };
  #|   const kids = [];
  #|   for (let c = root.firstChild; c; c = c.nextSibling) {
  #|     const safe = cloneSafe(c);
  #|     if (safe) kids.push(safe);
  #|   }
  #|   host.replaceChildren(...kids);
  #| }

///|
extern "js" fn js_host_el_set_pixel_icon(
  id : String,
  rgba : Bytes,
  w : Int,
  h : Int,
) -> Unit =
  #| (id, rgba, w, h) => {
  #|   const host = document.getElementById(id);
  #|   if (!host || !rgba || w <= 0 || h <= 0 || rgba.length < w * h * 4) return;
  #|   let cv = host.querySelector("canvas.slot-icon");
  #|   if (!cv) {
  #|     cv = document.createElement("canvas");
  #|     cv.className = "slot-icon";
  #|     cv.width = w | 0;
  #|     cv.height = h | 0;
  #|     host.replaceChildren(cv);
  #|   } else if (cv.width !== (w | 0) || cv.height !== (h | 0)) {
  #|     cv.width = w | 0;
  #|     cv.height = h | 0;
  #|   }
  #|   const ctx = cv.getContext("2d");
  #|   if (!ctx) return;
  #|   const img = ctx.createImageData(w | 0, h | 0);
  #|   img.data.set(rgba.subarray(0, (w * h * 4) | 0));
  #|   ctx.putImageData(img, 0, 0);
  #| }

///|
pub fn host_el_set_svg_markup(id : String, markup : String) -> Unit {
  js_host_el_set_svg_markup(id, markup)
}

///|
pub fn host_el_set_pixel_icon(
  id : String,
  rgba : Bytes,
  w : Int,
  h : Int,
) -> Unit {
  js_host_el_set_pixel_icon(id, rgba, w, h)
}

///|
extern "js" fn js_host_el_set_style_prop(
  id : String,
  prop : String,
  val : String,
) -> Unit =
  #| (id, prop, val) => { const e = document.getElementById(id); if (e && e.style) e.style.setProperty(prop, val); }

///|
pub fn host_el_set_style_prop(id : String, prop : String, val : String) -> Unit {
  js_host_el_set_style_prop(id, prop, val)
}

///|
extern "js" fn js_host_on_parent_exit_request(
  on_req : (String, Bool) -> Unit,
) -> Unit =
  #| (cb) => {
  #|   if (typeof window === "undefined") return;
  #|   window.addEventListener("message", (e) => {
  #|     const selfOrigin = window.location.origin && window.location.origin !== "null" ? window.location.origin : "";
  #|     if (!selfOrigin || e.origin !== selfOrigin) return;
  #|     if (!window.parent || window.parent === window || e.source !== window.parent) return;
  #|     const msg = e.data;
  #|     if (!msg || typeof msg !== "object" || msg.type !== "selunecraft:request-exit") return;
  #|     const hasValidReqId =
  #|       (typeof msg.requestId === "number" && Number.isFinite(msg.requestId)) ||
  #|       (typeof msg.requestId === "string" && msg.requestId.length > 0);
  #|     if (!hasValidReqId) return;
  #|     cb(JSON.stringify(msg.requestId), Boolean(msg.discard));
  #|   });
  #| }

///|
pub fn host_on_parent_exit_request(on_req : (String, Bool) -> Unit) -> Unit {
  js_host_on_parent_exit_request(on_req)
}

///|
extern "js" fn js_host_call_mbt_async(
  method_name : String,
  arg_json : String,
  on_done : (Bool, String) -> Unit,
) -> Unit =
  #| (methodName, argJson, cb) => {
  #|   const host = typeof window !== "undefined" ? window.__SELUNECRAFT_MBT__ : null;
  #|   if (!host || typeof host[methodName] !== "function") {
  #|     cb(false, "host_save_bridge_unavailable");
  #|     return;
  #|   }
  #|   Promise.resolve()
  #|     .then(() => host[methodName](argJson))
  #|     .then(
  #|       (res) => cb(true, typeof res === "string" ? res : JSON.stringify(res ?? null)),
  #|       (err) => cb(false, err && err.message ? String(err.message) : String(err || "async_bridge_error")),
  #|     );
  #| }

///|
pub fn host_call_mbt_async(
  method_name : String,
  arg_json : String,
  on_done : (Bool, String) -> Unit,
) -> Unit {
  js_host_call_mbt_async(method_name, arg_json, on_done)
}

///|
extern "js" fn js_host_post_parent_exit_ready(
  req_id_json : String,
  outcome : String,
  saved : Bool,
  save_rev : Int,
  err : String,
) -> Unit =
  #| (reqIdJson, outcome, saved, saveRev, err) => {
  #|   if (typeof window === "undefined" || !window.parent || window.parent === window) return;
  #|   const selfOrigin = window.location.origin && window.location.origin !== "null" ? window.location.origin : "";
  #|   if (!selfOrigin) return;
  #|   let requestId = reqIdJson;
  #|   try { requestId = JSON.parse(reqIdJson); } catch {}
  #|   const payload = {
  #|     type: "selunecraft:exit-ready",
  #|     requestId,
  #|     outcome,
  #|     saved: Boolean(saved),
  #|     saveRev: saveRev | 0,
  #|     rev: saveRev | 0,
  #|   };
  #|   if (err && err.length > 0) payload.error = err;
  #|   try { window.parent.postMessage(payload, selfOrigin); } catch {}
  #| }

///|
pub fn host_post_parent_exit_ready(
  req_id_json : String,
  outcome : String,
  saved : Bool,
  save_rev : Int,
  err : String,
) -> Unit {
  js_host_post_parent_exit_ready(req_id_json, outcome, saved, save_rev, err)
}
