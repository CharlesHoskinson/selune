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
