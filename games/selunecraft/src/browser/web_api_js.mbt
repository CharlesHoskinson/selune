///|
/// Minimal SelûneCraft-specific JS glue externs (`--target js`).
/// Shared WebIDL primitives (browser detection, clock, localStorage, Web Locks,
/// DOM query/create/mutation/focus/blur/click, timers, microtasks, storage events,
/// JSON Blob download, and HTML escaping) are delegated to `hoskinson/jenevelle/src` (`@web`).
/// Remaining externs cover ONLY SelûneCraft host hooks (`window.__SELUNECRAFT__`),
/// `Math.random`, pointer lock / visibility / interval, and direct event-target /
/// inventory-slot DOM traversal where pure-MoonBit ancestor/index loops run over `RawNode`.

///|
#external
priv type RawNode

///|
#external
priv type DomEvent

///|
extern "js" fn raw_random_f64() -> Double =
  #| () => Math.random()

///|
extern "js" fn raw_doc_visibility_state() -> String =
  #| () => document.visibilityState ?? ""

///|
extern "js" fn raw_pointer_locked() -> Bool =
  #| () => document.pointerLockElement !== null

///|
extern "js" fn raw_win_set_interval(ms : Int32, cb : () -> Unit) -> Unit =
  #| (ms, cb) => { window.setInterval(cb, ms); }

///|
extern "js" fn raw_doc_get_node(id : String) -> RawNode =
  #| (id) => document.getElementById(id)

///|
extern "js" fn raw_node_is_null(el : RawNode) -> Bool =
  #| (el) => el == null

///|
extern "js" fn raw_node_eq(a : RawNode, b : RawNode) -> Bool =
  #| (a, b) => a === b

///|
extern "js" fn raw_node_parent(el : RawNode) -> RawNode =
  #| (el) => el.parentElement ?? null

///|
extern "js" fn raw_node_children_len(el : RawNode) -> Int32 =
  #| (el) => (el.children ? el.children.length : 0) | 0

///|
extern "js" fn raw_node_child_at(el : RawNode, idx : Int32) -> RawNode =
  #| (el, i) => el.children?.[i] ?? null

///|
extern "js" fn raw_node_query_selector(el : RawNode, sel : String) -> RawNode =
  #| (el, sel) => el.querySelector?.(sel) ?? null

///|
extern "js" fn raw_node_tag_name(el : RawNode) -> String =
  #| (el) => el.tagName ?? ""

///|
extern "js" fn raw_node_get_id(el : RawNode) -> String =
  #| (el) => el.id ?? ""

///|
extern "js" fn raw_node_has_class(el : RawNode, cls : String) -> Bool =
  #| (el, cls) => Boolean(el.classList?.contains(cls))

///|
extern "js" fn raw_node_has_attr(el : RawNode, k : String) -> Bool =
  #| (el, k) => Boolean(el.hasAttribute?.(k))

///|
extern "js" fn raw_node_get_attr(el : RawNode, k : String) -> String =
  #| (el, k) => el.getAttribute?.(k) ?? ""

///|
extern "js" fn raw_node_set_style(
  el : RawNode,
  prop : String,
  val : String,
) -> Unit =
  #| (el, p, v) => el.style.setProperty(p, v)

///|
extern "js" fn raw_node_focus(el : RawNode) -> Unit =
  #| (el) => el.focus?.()

///|
extern "js" fn raw_node_dispatch_mousedown(
  el : RawNode,
  button : Int32,
  shift : Bool,
) -> Bool =
  #| (el, b, sh) => el.dispatchEvent(new MouseEvent("mousedown", { button: b, shiftKey: sh, bubbles: true, cancelable: true }))

///|
extern "js" fn raw_node_add_listener(
  el : RawNode,
  ev_type : String,
  capture : Bool,
  cb : (DomEvent) -> Unit,
) -> Unit =
  #| (el, ty, cap, cb) => el.addEventListener(ty, cb, cap)

///|
extern "js" fn raw_win_add_listener(
  ev_type : String,
  capture : Bool,
  cb : (DomEvent) -> Unit,
) -> Unit =
  #| (ty, cap, cb) => window.addEventListener(ty, cb, cap)

///|
extern "js" fn raw_doc_add_listener(
  ev_type : String,
  capture : Bool,
  cb : (DomEvent) -> Unit,
) -> Unit =
  #| (ty, cap, cb) => document.addEventListener(ty, cb, cap)

///|
extern "js" fn raw_ev_target(ev : DomEvent) -> RawNode =
  #| (e) => e.target ?? null

///|
extern "js" fn raw_ev_prevent_default(ev : DomEvent) -> Unit =
  #| (e) => e.preventDefault()

///|
extern "js" fn raw_ev_stop_propagation(ev : DomEvent) -> Unit =
  #| (e) => e.stopPropagation()

///|
extern "js" fn raw_ev_stop_immediate_propagation(ev : DomEvent) -> Unit =
  #| (e) => e.stopImmediatePropagation()

///|
extern "js" fn raw_ev_code(ev : DomEvent) -> String =
  #| (e) => e.code ?? ""

///|
extern "js" fn raw_ev_key(ev : DomEvent) -> String =
  #| (e) => e.key ?? ""

///|
extern "js" fn raw_ev_repeat(ev : DomEvent) -> Bool =
  #| (e) => Boolean(e.repeat)

///|
extern "js" fn raw_ev_shift_key(ev : DomEvent) -> Bool =
  #| (e) => Boolean(e.shiftKey)

///|
extern "js" fn raw_ev_ctrl_key(ev : DomEvent) -> Bool =
  #| (e) => Boolean(e.ctrlKey)

///|
extern "js" fn raw_ev_meta_key(ev : DomEvent) -> Bool =
  #| (e) => Boolean(e.metaKey)

///|
extern "js" fn raw_ev_alt_key(ev : DomEvent) -> Bool =
  #| (e) => Boolean(e.altKey)

///|
extern "js" fn raw_ev_button(ev : DomEvent) -> Int32 =
  #| (e) => e.button | 0

///|
extern "js" fn raw_host_load_world_json(json : String) -> Bool =
  #| (j) => Boolean(window.__SELUNECRAFT__?.loadWorldFromJson?.(j))

///|
extern "js" fn raw_host_enter_world(request_lock : Bool) -> Unit =
  #| (lock) => window.__SELUNECRAFT__?.enterWorld?.(lock, { skipSeedRegen: true })

///|
extern "js" fn raw_host_stream_all() -> Unit =
  #| () => window.__SELUNECRAFT__?.streamAll?.()

///|
extern "js" fn raw_host_open_screen(
  name : String,
  x : Int32,
  y : Int32,
  z : Int32,
) -> Unit =
  #| (name, x, y, z) => window.__SELUNECRAFT__?.openScreen?.(name, { x, y, z })

///|
extern "js" fn raw_host_close_screen() -> Unit =
  #| () => window.__SELUNECRAFT__?.closeScreen?.()

///|
extern "js" fn raw_host_audio_muted() -> Bool =
  #| () => Boolean(window.__SELUNECRAFT__?.getAudioDebug?.()?.muted)

///|
extern "js" fn raw_expose_bridge(
  name : String,
  fn_ref : (String) -> String,
) -> Unit =
  #| (name, f) => { (window.__SELUNECRAFT_MBT__ ??= {})[name] = f; }

///|
extern "js" fn raw_ev_is_composing(ev : DomEvent) -> Bool =
  #| (e) => Boolean(e.isComposing)

///|
extern "js" fn raw_win_add_listener_h(
  ev_type : String,
  capture : Bool,
  cb : (DomEvent) -> Unit,
) -> Int32 =
  #| (ty, cap, cb) => {
  #|   const reg = (globalThis.__SELUNECRAFT_DOM_REG__ ??= { next: 1, listeners: new Map(), intervals: new Map() });
  #|   const id = reg.next++ | 0;
  #|   window.addEventListener(ty, cb, cap);
  #|   reg.listeners.set(id, { target: window, ty, cap, cb });
  #|   return id;
  #| }

///|
extern "js" fn raw_doc_add_listener_h(
  ev_type : String,
  capture : Bool,
  cb : (DomEvent) -> Unit,
) -> Int32 =
  #| (ty, cap, cb) => {
  #|   const reg = (globalThis.__SELUNECRAFT_DOM_REG__ ??= { next: 1, listeners: new Map(), intervals: new Map() });
  #|   const id = reg.next++ | 0;
  #|   document.addEventListener(ty, cb, cap);
  #|   reg.listeners.set(id, { target: document, ty, cap, cb });
  #|   return id;
  #| }

///|
extern "js" fn raw_node_add_listener_h(
  el : RawNode,
  ev_type : String,
  capture : Bool,
  cb : (DomEvent) -> Unit,
) -> Int32 =
  #| (el, ty, cap, cb) => {
  #|   if (!el) return 0;
  #|   const reg = (globalThis.__SELUNECRAFT_DOM_REG__ ??= { next: 1, listeners: new Map(), intervals: new Map() });
  #|   const id = reg.next++ | 0;
  #|   el.addEventListener(ty, cb, cap);
  #|   reg.listeners.set(id, { target: el, ty, cap, cb });
  #|   return id;
  #| }

///|
extern "js" fn raw_remove_listener_h(id : Int32) -> Unit =
  #| (id) => {
  #|   const reg = globalThis.__SELUNECRAFT_DOM_REG__;
  #|   if (!reg || !id) return;
  #|   const entry = reg.listeners.get(id);
  #|   if (!entry) return;
  #|   reg.listeners.delete(id);
  #|   try { entry.target.removeEventListener(entry.ty, entry.cb, entry.cap); } catch {}
  #|   if (reg.listeners.size === 0 && globalThis.__SELUNECRAFT_EXIT_MSG_LISTENER__) {
  #|     try { window.removeEventListener("message", globalThis.__SELUNECRAFT_EXIT_MSG_LISTENER__); } catch {}
  #|     globalThis.__SELUNECRAFT_EXIT_MSG_LISTENER__ = null;
  #|   }
  #| }

///|
extern "js" fn raw_active_listener_count() -> Int32 =
  #| () => {
  #|   const reg = globalThis.__SELUNECRAFT_DOM_REG__;
  #|   return reg ? (reg.listeners.size | 0) : 0;
  #| }

///|
extern "js" fn raw_win_set_interval_h(ms : Int32, cb : () -> Unit) -> Int32 =
  #| (ms, cb) => {
  #|   const reg = (globalThis.__SELUNECRAFT_DOM_REG__ ??= { next: 1, listeners: new Map(), intervals: new Map() });
  #|   const id = reg.next++ | 0;
  #|   const handle = window.setInterval(cb, ms);
  #|   reg.intervals.set(id, handle);
  #|   return id;
  #| }

///|
extern "js" fn raw_win_clear_interval_h(id : Int32) -> Unit =
  #| (id) => {
  #|   const reg = globalThis.__SELUNECRAFT_DOM_REG__;
  #|   if (!reg || !id) return;
  #|   const handle = reg.intervals.get(id);
  #|   if (handle === undefined) return;
  #|   reg.intervals.delete(id);
  #|   try { window.clearInterval(handle); } catch {}
  #| }

///|
extern "js" fn raw_active_interval_count() -> Int32 =
  #| () => {
  #|   const reg = globalThis.__SELUNECRAFT_DOM_REG__;
  #|   return reg ? (reg.intervals.size | 0) : 0;
  #| }

///|
extern "js" fn raw_node_set_inert(el : RawNode, inert : Bool) -> Unit =
  #| (el, inert) => {
  #|   if (!el) return;
  #|   if (inert) {
  #|     el.inert = true;
  #|     el.setAttribute("inert", "");
  #|     el.setAttribute("aria-hidden", "true");
  #|   } else {
  #|     el.inert = false;
  #|     el.removeAttribute("inert");
  #|     el.removeAttribute("aria-hidden");
  #|   }
  #| }

///|
extern "js" fn raw_active_element_is_editable() -> Bool =
  #| () => {
  #|   const a = document.activeElement;
  #|   if (!a || !a.isConnected) return false;
  #|   if (a.closest && a.closest(".hidden,[hidden],[inert]")) return false;
  #|   const tag = (a.tagName || "").toUpperCase();
  #|   if (tag === "TEXTAREA" || tag === "SELECT" || Boolean(a.isContentEditable)) return true;
  #|   if (tag === "INPUT") {
  #|     const ty = String(a.type || "text").toLowerCase();
  #|     return ty !== "range" && ty !== "checkbox" && ty !== "radio" && ty !== "button" && ty !== "submit" && ty !== "reset" && ty !== "file" && ty !== "color" && ty !== "image" && ty !== "hidden";
  #|   }
  #|   return false;
  #| }

///|
extern "js" fn raw_trigger_bytes_download(
  filename : String,
  mime : String,
  data : Bytes,
) -> Bool =
  #| (filename, mime, data) => {
  #|   try {
  #|     const u8 = data instanceof Uint8Array ? data : new Uint8Array(0);
  #|     const blob = new Blob([u8], { type: mime || "application/octet-stream" });
  #|     const url = URL.createObjectURL(blob);
  #|     const a = document.createElement("a");
  #|     a.href = url;
  #|     a.download = filename;
  #|     document.body.appendChild(a);
  #|     a.click();
  #|     document.body.removeChild(a);
  #|     window.setTimeout(() => URL.revokeObjectURL(url), 1000);
  #|     return true;
  #|   } catch {
  #|     return false;
  #|   }
  #| }

///|
extern "js" fn raw_expose_async_bridge(
  name : String,
  fn_ref : (String, (String) -> Unit) -> Unit,
) -> Unit =
  #| (name, f) => {
  #|   (window.__SELUNECRAFT_MBT__ ??= {})[name] = (arg) => new Promise((resolve) => {
  #|     f(typeof arg === "string" ? arg : (arg == null ? "" : JSON.stringify(arg)), resolve);
  #|   });
  #|   if (name === "requestLauncherExitAsync" && typeof window !== "undefined" && typeof window.addEventListener === "function") {
  #|     if (globalThis.__SELUNECRAFT_EXIT_MSG_LISTENER__) {
  #|       try { window.removeEventListener("message", globalThis.__SELUNECRAFT_EXIT_MSG_LISTENER__); } catch {}
  #|       globalThis.__SELUNECRAFT_EXIT_MSG_LISTENER__ = null;
  #|     }
  #|     const msgHandler = (ev) => {
  #|       const data = ev && ev.data;
  #|       if (!data || typeof data !== "object" || data.type !== "selunecraft:request-exit") return;
  #|       const selfOrigin = (window.location && window.location.origin) ? String(window.location.origin) : "";
  #|       if (ev.origin && selfOrigin && selfOrigin !== "null" && ev.origin !== selfOrigin) return;
  #|       const target = ev.source || (window.parent && window.parent !== window ? window.parent : null);
  #|       const replyOrigin = (ev.origin && ev.origin !== "null") ? ev.origin : (selfOrigin && selfOrigin !== "null" ? selfOrigin : "*");
  #|       const reqPayload = { discard: Boolean(data.discard) };
  #|       if (data.requestId !== undefined) reqPayload.requestId = data.requestId;
  #|       f(JSON.stringify(reqPayload), (resJson) => {
  #|         let parsed = { saved: false, rev: 0, error: "" };
  #|         try { parsed = JSON.parse(resJson); } catch {}
  #|         const out = {
  #|           type: "selunecraft:exit-ready",
  #|           saved: Boolean(parsed && parsed.saved),
  #|           rev: (parsed && typeof parsed.rev === "number") ? parsed.rev : 0,
  #|           error: (parsed && typeof parsed.error === "string") ? parsed.error : "",
  #|         };
  #|         if (data.requestId !== undefined) out.requestId = data.requestId;
  #|         if (target && typeof target.postMessage === "function") {
  #|           try { target.postMessage(out, replyOrigin); } catch {
  #|             try { target.postMessage(out, "*"); } catch {}
  #|           }
  #|         }
  #|       });
  #|     };
  #|     globalThis.__SELUNECRAFT_EXIT_MSG_LISTENER__ = msgHandler;
  #|     window.addEventListener("message", msgHandler);
  #|   }
  #| }

///|
extern "js" fn raw_expose_bytes_bridge(
  name : String,
  fn_ref : (Bytes, String, (String) -> Unit) -> Unit,
) -> Unit =
  #| (name, f) => {
  #|   (window.__SELUNECRAFT_MBT__ ??= {})[name] = (raw, opts) => new Promise((resolve) => {
  #|     const u8 = raw instanceof Uint8Array
  #|       ? raw
  #|       : raw instanceof ArrayBuffer
  #|         ? new Uint8Array(raw)
  #|         : typeof raw === "string"
  #|           ? new TextEncoder().encode(raw)
  #|           : new Uint8Array(0);
  #|     const optStr = typeof opts === "string" ? opts : (opts == null ? "" : JSON.stringify(opts));
  #|     f(u8, optStr, resolve);
  #|   });
  #| }

///|
extern "js" fn raw_expose_export_bridge(
  name : String,
  fn_ref : (String, (String, Bytes) -> Unit) -> Unit,
) -> Unit =
  #| (name, f) => {
  #|   (window.__SELUNECRAFT_MBT__ ??= {})[name] = (arg) => new Promise((resolve) => {
  #|     f(typeof arg === "string" ? arg : (arg == null ? "" : JSON.stringify(arg)), (metaJson, bytes) => {
  #|       let meta = {};
  #|       try { meta = JSON.parse(metaJson); } catch {}
  #|       meta.bytes = bytes instanceof Uint8Array ? bytes : new Uint8Array(0);
  #|       resolve(meta);
  #|     });
  #|   });
  #| }

///|
extern "js" fn raw_host_sync_loaded_world(
  seed : String,
  mode : String,
  difficulty : String,
  yaw : Double,
  pitch : Double,
  world_hash_hex : String,
) -> Unit =
  #| (seed, mode, difficulty, yaw, pitch, worldHashHex) => {
  #|   window.__SELUNECRAFT__?.syncLoadedWorld?.({ seed, mode, difficulty, yaw, pitch, worldHashHex });
  #| }

///|
extern "js" fn raw_host_unlock_audio_gesture() -> Unit =
  #| () => { window.__SELUNECRAFT__?.unlockAudioForGesture?.(); }

///|
extern "js" fn raw_host_show_pause_overlay(as_title : Bool) -> Unit =
  #| (asTitle) => { window.__SELUNECRAFT__?.showPauseOverlay?.(Boolean(asTitle)); }

///|
extern "js" fn raw_host_is_playing() -> Bool =
  #| () => Boolean(window.__SELUNECRAFT__?.isPlaying?.())

///|
extern "js" fn raw_host_is_session_active() -> Bool =
  #| () => Boolean(window.__SELUNECRAFT__?.getWorldEnteredOrLoaded?.())

///|
extern "js" fn raw_host_set_session_active(active : Bool) -> Unit =
  #| (active) => { window.__SELUNECRAFT__?.setSessionActive?.(Boolean(active)); }

///|
extern "js" fn raw_host_clear_held_keys() -> Unit =
  #| () => { window.__SELUNECRAFT__?.clearHeldKeys?.(); }

///|
extern "js" fn raw_host_sync_resume_button(has_saved : Bool) -> Unit =
  #| (hasSaved) => { window.__SELUNECRAFT__?.syncResumeButton?.(Boolean(hasSaved)); }

///|
extern "js" fn raw_host_is_container_open() -> Bool =
  #| () => Boolean(window.__SELUNECRAFT__?.isContainerOpen?.())

///|
extern "js" fn raw_host_request_pointer_lock() -> Unit =
  #| () => { window.__SELUNECRAFT__?.requestPointerLock?.(); }

///|
extern "js" fn raw_host_exit_pointer_lock() -> Unit =
  #| () => { try { if (document.pointerLockElement) document.exitPointerLock?.(); } catch {} }

///|
extern "js" fn raw_host_apply_settings(settings_json : String) -> Unit =
  #| (settingsJson) => { window.__SELUNECRAFT__?.applyHostSettings?.(settingsJson); }
