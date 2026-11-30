///|
/// GENERATED FILE — DO NOT EDIT BY HAND.
/// Source: `libs/jenevelle/idl/jenevelle.webidl`
/// Generator: `libs/jenevelle/codegen` (`SWB-001`, `SWB-002`, `SWB-022`).

///|
#derive(Eq, Debug)
pub struct DomEl {
  priv handle : Int
}

///|
fn dom_el_from_handle(handle : Int) -> DomEl? {
  if handle > 0 {
    Some({ handle, })
  } else {
    None
  }
}

///|
#derive(Eq, Debug)
pub struct AudioContext {
  priv handle : Int
}

///|
fn audio_context_from_handle(handle : Int) -> AudioContext? {
  if handle > 0 {
    Some({ handle, })
  } else {
    None
  }
}

///|
#derive(Eq, Debug)
pub struct OscillatorNode {
  priv handle : Int
}

///|
fn oscillator_node_from_handle(handle : Int) -> OscillatorNode? {
  if handle > 0 {
    Some({ handle, })
  } else {
    None
  }
}

///|
#derive(Eq, Debug)
pub struct GainNode {
  priv handle : Int
}

///|
fn gain_node_from_handle(handle : Int) -> GainNode? {
  if handle > 0 {
    Some({ handle, })
  } else {
    None
  }
}

///|
#derive(Eq, Debug)
pub struct StereoPannerNode {
  priv handle : Int
}

///|
fn stereo_panner_node_from_handle(handle : Int) -> StereoPannerNode? {
  if handle > 0 {
    Some({ handle, })
  } else {
    None
  }
}

///|
#derive(Eq, Debug)
pub struct AudioDestinationNode {
  priv handle : Int
}

///|
fn audio_destination_node_from_handle(handle : Int) -> AudioDestinationNode? {
  if handle > 0 {
    Some({ handle, })
  } else {
    None
  }
}

///|
fn decode_tagged_opt(raw : String) -> String? {
  match raw.strip_prefix("F:") {
    Some(view) => Some(view.to_owned())
    None => None
  }
}

///|
fn decode_target_error(code : Int, msg : String) -> TargetError {
  if code == 0 {
    UnsupportedTarget(msg)
  } else if code == 1 {
    Aborted(msg)
  } else {
    HostError(msg)
  }
}

///|
extern "js" fn js_rt_boot() -> Unit =
  #|() => {
  #|  if (globalThis.__selune_web_rt) return;
  #|  const rt = {
  #|    next: 1,
  #|    els: new Map(),
  #|    primary: new WeakMap(),
  #|    lnext: 1,
  #|    listeners: new Map(),
  #|    files: null,
  #|    alloc(el) {
  #|      if (!el) return 0;
  #|      const id = rt.next++;
  #|      rt.els.set(id, el);
  #|      if (!rt.primary.has(el)) rt.primary.set(el, id);
  #|      return id;
  #|    },
  #|    allocTemp(el) {
  #|      if (!el) return 0;
  #|      const id = rt.next++;
  #|      rt.els.set(id, el);
  #|      return id;
  #|    },
  #|    get(h) {
  #|      return h > 0 ? (rt.els.get(h) || null) : null;
  #|    },
  #|    canonical(h) {
  #|      const el = rt.get(h);
  #|      return el ? (rt.primary.get(el) || 0) : 0;
  #|    },
  #|    same(a, b) {
  #|      const ea = rt.get(a);
  #|      const eb = rt.get(b);
  #|      return ea !== null && ea === eb;
  #|    },
  #|    release(h) {
  #|      if (h > 0) {
  #|        const el = rt.els.get(h);
  #|        rt.els.delete(h);
  #|        if (el && rt.primary.get(el) === h) rt.primary.delete(el);
  #|      }
  #|    },
  #|    normEvent(ev) {
  #|      const t = ev && ev.target ? ev.target : null;
  #|      return JSON.stringify({
  #|        type: ev && ev.type ? String(ev.type) : "",
  #|        key: ev && typeof ev.key === "string" ? ev.key : "",
  #|        code: ev && typeof ev.code === "string" ? ev.code : "",
  #|        ctrl: !!(ev && ev.ctrlKey),
  #|        alt: !!(ev && ev.altKey),
  #|        shift: !!(ev && ev.shiftKey),
  #|        meta: !!(ev && ev.metaKey),
  #|        repeat: !!(ev && ev.repeat),
  #|        composing: !!(ev && ev.isComposing),
  #|        defaultPrevented: !!(ev && ev.defaultPrevented),
  #|        clientX: ev && typeof ev.clientX === "number" ? ev.clientX : 0,
  #|        clientY: ev && typeof ev.clientY === "number" ? ev.clientY : 0,
  #|        button: ev && typeof ev.button === "number" ? ev.button : 0,
  #|        buttons: ev && typeof ev.buttons === "number" ? ev.buttons : 0,
  #|        pointerId: ev && typeof ev.pointerId === "number" ? ev.pointerId : 0,
  #|        value: t && typeof t.value === "string" ? t.value : "",
  #|        selectionStart: t && typeof t.selectionStart === "number" ? t.selectionStart : -1,
  #|        selectionEnd: t && typeof t.selectionEnd === "number" ? t.selectionEnd : -1,
  #|        detail: ev && ev.detail != null ? (typeof ev.detail === "string" ? ev.detail : JSON.stringify(ev.detail)) : ""
  #|      });
  #|    },
  #|    addListener(h, type, cap, pas, cb) {
  #|      const e = rt.get(h);
  #|      if (!e || typeof e.addEventListener !== "function") return 0;
  #|      const fn = (ev) => {
  #|        const prevent = cb(rt.normEvent(ev));
  #|        if (!pas && prevent && ev && typeof ev.preventDefault === "function") ev.preventDefault();
  #|      };
  #|      e.addEventListener(type, fn, { capture: !!cap, passive: !!pas });
  #|      const id = rt.lnext++;
  #|      rt.listeners.set(id, () => e.removeEventListener(type, fn, { capture: !!cap }));
  #|      return id;
  #|    },
  #|    addDocListener(type, cap, pas, cb) {
  #|      if (typeof document === "undefined" || typeof document.addEventListener !== "function") return 0;
  #|      const fn = (ev) => {
  #|        const th = rt.allocTemp(ev && ev.target ? ev.target : null);
  #|        let prevent = false;
  #|        try {
  #|          prevent = cb(th, rt.normEvent(ev));
  #|        } finally {
  #|          rt.release(th);
  #|        }
  #|        if (!pas && prevent && ev && typeof ev.preventDefault === "function") ev.preventDefault();
  #|      };
  #|      document.addEventListener(type, fn, { capture: !!cap, passive: !!pas });
  #|      const id = rt.lnext++;
  #|      rt.listeners.set(id, () => document.removeEventListener(type, fn, { capture: !!cap }));
  #|      return id;
  #|    },
  #|    rmListener(id) {
  #|      const rm = rt.listeners.get(id);
  #|      if (rm) { rt.listeners.delete(id); try { rm(); } catch (_) {} }
  #|    },
  #|    addPopstate(cb) {
  #|      if (typeof window === "undefined" || typeof window.addEventListener !== "function") return 0;
  #|      const fn = () => cb(typeof location !== "undefined" ? String(location.href || "") : "");
  #|      window.addEventListener("popstate", fn);
  #|      const id = rt.lnext++;
  #|      rt.listeners.set(id, () => window.removeEventListener("popstate", fn));
  #|      return id;
  #|    },
  #|    addStorage(cb) {
  #|      if (typeof window === "undefined" || typeof window.addEventListener !== "function") return 0;
  #|      const fn = (ev) => cb(ev && ev.key != null ? String(ev.key) : "", ev && ev.newValue != null ? "F:" + String(ev.newValue) : "A");
  #|      window.addEventListener("storage", fn);
  #|      const id = rt.lnext++;
  #|      rt.listeners.set(id, () => window.removeEventListener("storage", fn));
  #|      return id;
  #|    },
  #|    addMedia(q, cb) {
  #|      if (typeof window === "undefined" || typeof window.matchMedia !== "function") return 0;
  #|      const mql = window.matchMedia(q);
  #|      const fn = (ev) => cb(!!ev.matches);
  #|      mql.addEventListener("change", fn);
  #|      const id = rt.lnext++;
  #|      rt.listeners.set(id, () => mql.removeEventListener("change", fn));
  #|      return id;
  #|    },
  #|    lockRequest(name, on_ok, on_err) {
  #|      if (typeof window === "undefined" || typeof navigator === "undefined" || !navigator.locks || typeof navigator.locks.request !== "function") {
  #|        on_err(0, "web_lock_request");
  #|        return () => {};
  #|      }
  #|      const ac = typeof AbortController === "function" ? new AbortController() : null;
  #|      const opts = ac ? { signal: ac.signal } : {};
  #|      let done = false;
  #|      navigator.locks.request(name, opts, () => {
  #|        if (!done) { done = true; on_ok(); }
  #|      }).catch((err) => {
  #|        if (!done) {
  #|          done = true;
  #|          const isAbort = err && err.name === "AbortError";
  #|          on_err(isAbort ? 1 : 2, err ? String(err.message || err) : "lock_error");
  #|        }
  #|      });
  #|      return () => { if (!done && ac) ac.abort(); };
  #|    },
  #|    resumeAudio(h, on_ok, on_err) {
  #|      const ctx = rt.get(h);
  #|      if (!ctx || typeof ctx.resume !== "function") { on_err(0, "audio_context_resume"); return () => {}; }
  #|      let cancelled = false;
  #|      try {
  #|        Promise.resolve(ctx.resume()).then(() => {
  #|          if (!cancelled) on_ok();
  #|        }, (err) => {
  #|          if (!cancelled) on_err(2, err ? String(err.message || err) : "audio_unlock_rejected");
  #|        });
  #|      } catch (err) {
  #|        on_err(2, err ? String(err.message || err) : "audio_unlock_rejected");
  #|      }
  #|      return () => { cancelled = true; };
  #|    },
  #|    readFileText(name, on_ok, on_err) {
  #|      if (typeof window === "undefined" || typeof FileReader !== "function") {
  #|        on_err(0, "file_read_text_async");
  #|        return () => {};
  #|      }
  #|      const files = rt.files || null;
  #|      const f = files && typeof files.get === "function" ? files.get(name) : null;
  #|      if (!f) { on_err(2, "NotFound:" + name); return () => {}; }
  #|      let cancelled = false;
  #|      Promise.resolve(f.text()).then((txt) => {
  #|        if (!cancelled) on_ok(String(txt));
  #|      }, (err) => {
  #|        if (!cancelled) on_err(2, err ? String(err.message || err) : "file_read_error");
  #|      });
  #|      return () => { cancelled = true; };
  #|    }
  #|  };
  #|  globalThis.__selune_web_rt = rt;
  #|}

///|
fn init {
  js_rt_boot()
}

///|
extern "js" fn js_is_browser() -> Bool =
  #|() => typeof window !== "undefined" && typeof document !== "undefined"

///|
pub fn is_browser() -> Bool {
  js_is_browser()
}

///|
extern "js" fn js_now_ms() -> Double =
  #|() => (typeof performance !== "undefined" && typeof performance.now === "function") ? performance.now() : Date.now()

///|
pub fn now_ms() -> Double {
  js_now_ms()
}

///|
extern "js" fn js_set_timeout(cb : () -> Unit, delay_ms : Int) -> Int =
  #|(cb, ms) => (typeof setTimeout === "function") ? Number(setTimeout(cb, ms)) : 0

///|
pub fn set_timeout(cb : () -> Unit, delay_ms : Int) -> Int {
  js_set_timeout(cb, delay_ms)
}

///|
extern "js" fn js_clear_timeout(timer_id : Int) -> Unit =
  #|(id) => { if (id > 0 && typeof clearTimeout === "function") clearTimeout(id); }

///|
pub fn clear_timeout(timer_id : Int) -> Unit {
  js_clear_timeout(timer_id)
}

///|
extern "js" fn js_request_animation_frame(cb : (Double) -> Unit) -> Int =
  #|(cb) => (typeof requestAnimationFrame === "function") ? Number(requestAnimationFrame(cb)) : 0

///|
pub fn request_animation_frame(cb : (Double) -> Unit) -> Int {
  js_request_animation_frame(cb)
}

///|
extern "js" fn js_cancel_animation_frame(raf_id : Int) -> Unit =
  #|(id) => { if (id > 0 && typeof cancelAnimationFrame === "function") cancelAnimationFrame(id); }

///|
pub fn cancel_animation_frame(raf_id : Int) -> Unit {
  js_cancel_animation_frame(raf_id)
}

///|
extern "js" fn js_queue_microtask(cb : () -> Unit) -> Unit =
  #|(cb) => { if (typeof queueMicrotask === "function") queueMicrotask(cb); else Promise.resolve().then(cb); }

///|
pub fn queue_microtask(cb : () -> Unit) -> Unit {
  js_queue_microtask(cb)
}

///|
extern "js" fn js_microtask_supported() -> Bool =
  #|() => typeof queueMicrotask === "function" || typeof Promise === "function"

///|
pub fn microtask_supported() -> Bool {
  js_microtask_supported()
}

///|
extern "js" fn js_random_hex() -> String =
  #|() => { try { if (typeof crypto !== "undefined" && typeof crypto.getRandomValues === "function") { const a = new Uint32Array(2); crypto.getRandomValues(a); return a[0].toString(16).padStart(8, "0") + a[1].toString(16).padStart(8, "0"); } } catch (_) {} return Math.floor(Math.random() * 0xffffffff).toString(16).padStart(8, "0") + Math.floor(Date.now() % 0xffffffff).toString(16).padStart(8, "0"); }

///|
pub fn random_hex() -> String {
  js_random_hex()
}

///|
extern "js" fn js_storage_read_tagged(key : String) -> String =
  #|(k) => { try { if (typeof window === "undefined" || !window.localStorage || typeof window.localStorage.getItem !== "function") return "U"; const v = window.localStorage.getItem(k); return v === null ? "A" : "F:" + v; } catch (_) { return "D"; } }

///|
pub fn storage_read_tagged(key : String) -> String {
  js_storage_read_tagged(key)
}

///|
extern "js" fn js_storage_write_code(key : String, value : String) -> Int =
  #|(k, v) => { try { if (typeof window === "undefined" || !window.localStorage || typeof window.localStorage.setItem !== "function") return 3; window.localStorage.setItem(k, v); return 0; } catch (e) { const n = e && e.name ? String(e.name) : ""; return (n === "QuotaExceededError" || n === "NS_ERROR_DOM_QUOTA_REACHED") ? 1 : 2; } }

///|
pub fn storage_write_code(key : String, value : String) -> Int {
  js_storage_write_code(key, value)
}

///|
extern "js" fn js_storage_remove_code(key : String) -> Int =
  #|(k) => { try { if (typeof window === "undefined" || !window.localStorage || typeof window.localStorage.removeItem !== "function") return 3; window.localStorage.removeItem(k); return 0; } catch (_) { return 2; } }

///|
pub fn storage_remove_code(key : String) -> Int {
  js_storage_remove_code(key)
}

///|
extern "js" fn js_storage_len() -> Int =
  #|() => { try { return (typeof window === "undefined" || !window.localStorage) ? -1 : window.localStorage.length; } catch (_) { return -1; } }

///|
pub fn storage_len() -> Int {
  js_storage_len()
}

///|
extern "js" fn js_storage_key(index : Int) -> String =
  #|(i) => { try { if (typeof window === "undefined" || !window.localStorage || i < 0) return ""; const k = window.localStorage.key(i); return k === null ? "" : "F:" + k; } catch (_) { return ""; } }

///|
pub fn storage_key(index : Int) -> String? {
  decode_tagged_opt(js_storage_key(index))
}

///|
extern "js" fn js_web_lock_supported() -> Bool =
  #|() => typeof window !== "undefined" && typeof navigator !== "undefined" && !!navigator.locks && typeof navigator.locks.request === "function"

///|
pub fn web_lock_supported() -> Bool {
  js_web_lock_supported()
}

///|
extern "js" fn js_web_lock_request(
  name : String,
  on_ok : () -> Unit,
  on_err : (Int, String) -> Unit,
) -> () -> Unit =
  #|(name, on_ok, on_err) => globalThis.__selune_web_rt.lockRequest(name, on_ok, on_err)

///|
pub fn web_lock_request(
  name : String,
  cb : (Result[Unit, TargetError]) -> Unit,
) -> AbortHandle {
  let cancel = js_web_lock_request(
    name,
    fn() { cb(Ok(())) },
    fn(code, msg) { cb(Err(decode_target_error(code, msg))) },
  )
  AbortHandle::new(cancel)
}

///|
extern "js" fn js_dom_head() -> Int =
  #|() => globalThis.__selune_web_rt.alloc(typeof document !== "undefined" ? document.head : null)

///|
pub fn dom_head() -> DomEl? {
  dom_el_from_handle(js_dom_head())
}

///|
extern "js" fn js_dom_body() -> Int =
  #|() => globalThis.__selune_web_rt.alloc(typeof document !== "undefined" ? document.body : null)

///|
pub fn dom_body() -> DomEl? {
  dom_el_from_handle(js_dom_body())
}

///|
extern "js" fn js_dom_get(id : String) -> Int =
  #|(id) => globalThis.__selune_web_rt.alloc(typeof document !== "undefined" ? document.getElementById(id) : null)

///|
pub fn dom_get(id : String) -> DomEl? {
  dom_el_from_handle(js_dom_get(id))
}

///|
extern "js" fn js_dom_exists(id : String) -> Bool =
  #|(id) => typeof document !== "undefined" && document.getElementById(id) !== null

///|
pub fn dom_exists(id : String) -> Bool {
  js_dom_exists(id)
}

///|
extern "js" fn js_dom_create(tag : String) -> Int =
  #|(tag) => { try { return globalThis.__selune_web_rt.alloc(typeof document !== "undefined" ? document.createElement(tag) : null); } catch (_) { return 0; } }

///|
pub fn dom_create(tag : String) -> DomEl? {
  dom_el_from_handle(js_dom_create(tag))
}

///|
extern "js" fn js_dom_create_text(text : String) -> Int =
  #|(t) => { try { return globalThis.__selune_web_rt.alloc(typeof document !== "undefined" ? document.createTextNode(t) : null); } catch (_) { return 0; } }

///|
pub fn dom_create_text(text : String) -> DomEl? {
  dom_el_from_handle(js_dom_create_text(text))
}

///|
extern "js" fn js_dom_release(el : Int) -> Unit =
  #|(h) => globalThis.__selune_web_rt.release(h)

///|
pub fn dom_release(el : DomEl) -> Unit {
  js_dom_release(el.handle)
}

///|
extern "js" fn js_el_set_text(el : Int, text : String) -> Bool =
  #|(h, t) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e) return false; e.textContent = t; return true; } catch (_) { return false; } }

///|
pub fn el_set_text(el : DomEl, text : String) -> Bool {
  js_el_set_text(el.handle, text)
}

///|
extern "js" fn js_el_get_text(el : Int) -> String =
  #|(h) => { try { const e = globalThis.__selune_web_rt.get(h); return e && typeof e.textContent === "string" ? e.textContent : ""; } catch (_) { return ""; } }

///|
pub fn el_get_text(el : DomEl) -> String {
  js_el_get_text(el.handle)
}

///|
extern "js" fn js_el_set_class(el : Int, cls : String) -> Bool =
  #|(h, c) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e) return false; e.className = c; return true; } catch (_) { return false; } }

///|
pub fn el_set_class(el : DomEl, cls : String) -> Bool {
  js_el_set_class(el.handle, cls)
}

///|
extern "js" fn js_el_set_attr(
  el : Int,
  name : String,
  value : String,
) -> Bool =
  #|(h, n, v) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e || typeof e.setAttribute !== "function") return false; e.setAttribute(n, v); return true; } catch (_) { return false; } }

///|
pub fn el_set_attr(el : DomEl, name : String, value : String) -> Bool {
  js_el_set_attr(el.handle, name, value)
}

///|
extern "js" fn js_el_remove_attr(el : Int, name : String) -> Bool =
  #|(h, n) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e || typeof e.removeAttribute !== "function") return false; e.removeAttribute(n); return true; } catch (_) { return false; } }

///|
pub fn el_remove_attr(el : DomEl, name : String) -> Bool {
  js_el_remove_attr(el.handle, name)
}

///|
extern "js" fn js_el_get_attr(el : Int, name : String) -> String =
  #|(h, n) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e || typeof e.getAttribute !== "function") return ""; const v = e.getAttribute(n); return v === null ? "" : "F:" + v; } catch (_) { return ""; } }

///|
pub fn el_get_attr(el : DomEl, name : String) -> String? {
  decode_tagged_opt(js_el_get_attr(el.handle, name))
}

///|
extern "js" fn js_el_set_prop_str(
  el : Int,
  name : String,
  value : String,
) -> Bool =
  #|(h, n, v) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e) return false; e[n] = v; return true; } catch (_) { return false; } }

///|
pub fn el_set_prop_str(el : DomEl, name : String, value : String) -> Bool {
  js_el_set_prop_str(el.handle, name, value)
}

///|
extern "js" fn js_el_get_prop_str(el : Int, name : String) -> String =
  #|(h, n) => { try { const e = globalThis.__selune_web_rt.get(h); return e && e[n] != null ? String(e[n]) : ""; } catch (_) { return ""; } }

///|
pub fn el_get_prop_str(el : DomEl, name : String) -> String {
  js_el_get_prop_str(el.handle, name)
}

///|
extern "js" fn js_el_set_prop_bool(
  el : Int,
  name : String,
  value : Bool,
) -> Bool =
  #|(h, n, v) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e) return false; e[n] = v; return true; } catch (_) { return false; } }

///|
pub fn el_set_prop_bool(el : DomEl, name : String, value : Bool) -> Bool {
  js_el_set_prop_bool(el.handle, name, value)
}

///|
extern "js" fn js_el_get_prop_bool(el : Int, name : String) -> Bool =
  #|(h, n) => { try { const e = globalThis.__selune_web_rt.get(h); return !!(e && e[n]); } catch (_) { return false; } }

///|
pub fn el_get_prop_bool(el : DomEl, name : String) -> Bool {
  js_el_get_prop_bool(el.handle, name)
}

///|
extern "js" fn js_el_append_child(parent : Int, child : Int) -> Bool =
  #|(p, c) => { try { const rt = globalThis.__selune_web_rt; const pe = rt.get(p); const ce = rt.get(c); if (!pe || !ce || typeof pe.appendChild !== "function") return false; pe.appendChild(ce); return true; } catch (_) { return false; } }

///|
pub fn el_append_child(parent : DomEl, child : DomEl) -> Bool {
  js_el_append_child(parent.handle, child.handle)
}

///|
extern "js" fn js_el_insert_before(
  parent : Int,
  child : Int,
  reference : Int,
) -> Bool =
  #|(p, c, r) => { try { const rt = globalThis.__selune_web_rt; const pe = rt.get(p); const ce = rt.get(c); if (!pe || !ce || typeof pe.insertBefore !== "function") return false; const re = r > 0 ? rt.get(r) : null; if (r > 0 && !re) return false; pe.insertBefore(ce, re); return true; } catch (_) { return false; } }

///|
pub fn el_insert_before(
  parent : DomEl,
  child : DomEl,
  reference : DomEl?,
) -> Bool {
  let reference_h = match reference {
    Some(e) => e.handle
    None => 0
  }
  js_el_insert_before(parent.handle, child.handle, reference_h)
}

///|
extern "js" fn js_el_remove_child(parent : Int, child : Int) -> Bool =
  #|(p, c) => { try { const rt = globalThis.__selune_web_rt; const pe = rt.get(p); const ce = rt.get(c); if (!pe || !ce || typeof pe.removeChild !== "function") return false; pe.removeChild(ce); return true; } catch (_) { return false; } }

///|
pub fn el_remove_child(parent : DomEl, child : DomEl) -> Bool {
  js_el_remove_child(parent.handle, child.handle)
}

///|
extern "js" fn js_el_parent(el : Int) -> Int =
  #|(h) => { const rt = globalThis.__selune_web_rt; const e = rt.get(h); return rt.allocTemp(e ? e.parentElement : null); }

///|
pub fn el_parent(el : DomEl) -> DomEl? {
  dom_el_from_handle(js_el_parent(el.handle))
}

///|
extern "js" fn js_el_child_count(el : Int) -> Int =
  #|(h) => { const e = globalThis.__selune_web_rt.get(h); return e && e.childNodes ? e.childNodes.length : 0; }

///|
pub fn el_child_count(el : DomEl) -> Int {
  js_el_child_count(el.handle)
}

///|
extern "js" fn js_el_child_at(el : Int, index : Int) -> Int =
  #|(h, i) => { const rt = globalThis.__selune_web_rt; const e = rt.get(h); return (e && e.childNodes && i >= 0 && i < e.childNodes.length) ? rt.alloc(e.childNodes[i]) : 0; }

///|
pub fn el_child_at(el : DomEl, index : Int) -> DomEl? {
  dom_el_from_handle(js_el_child_at(el.handle, index))
}

///|
extern "js" fn js_el_node_type(el : Int) -> Int =
  #|(h) => { const e = globalThis.__selune_web_rt.get(h); return e && typeof e.nodeType === "number" ? e.nodeType : 0; }

///|
pub fn el_node_type(el : DomEl) -> Int {
  js_el_node_type(el.handle)
}

///|
extern "js" fn js_el_tag_name(el : Int) -> String =
  #|(h) => { const e = globalThis.__selune_web_rt.get(h); return e && typeof e.tagName === "string" ? e.tagName.toLowerCase() : ""; }

///|
pub fn el_tag_name(el : DomEl) -> String {
  js_el_tag_name(el.handle)
}

///|
extern "js" fn js_el_is_connected(el : Int) -> Bool =
  #|(h) => { const e = globalThis.__selune_web_rt.get(h); return !!(e && e.isConnected); }

///|
pub fn el_is_connected(el : DomEl) -> Bool {
  js_el_is_connected(el.handle)
}

///|
extern "js" fn js_el_matches_doc_id(el : Int, id : String) -> Bool =
  #|(h, id) => { const e = globalThis.__selune_web_rt.get(h); return !!(e && e.isConnected && typeof document !== "undefined" && document.getElementById(id) === e); }

///|
pub fn el_matches_doc_id(el : DomEl, id : String) -> Bool {
  js_el_matches_doc_id(el.handle, id)
}

///|
extern "js" fn js_el_attr_names_json(el : Int) -> String =
  #|(h) => { const e = globalThis.__selune_web_rt.get(h); if (!e || !e.attributes) return "[]"; const a = []; for (let i = 0; i < e.attributes.length; i++) a.push(e.attributes[i].name); return JSON.stringify(a); }

///|
pub fn el_attr_names_json(el : DomEl) -> String {
  js_el_attr_names_json(el.handle)
}

///|
extern "js" fn js_el_same(a : Int, b : Int) -> Bool =
  #|(a, b) => globalThis.__selune_web_rt.same(a, b)

///|
pub fn el_same(a : DomEl, b : DomEl) -> Bool {
  js_el_same(a.handle, b.handle)
}

///|
extern "js" fn js_el_canonical(el : Int) -> Int =
  #|(h) => globalThis.__selune_web_rt.canonical(h)

///|
pub fn el_canonical(el : DomEl) -> DomEl? {
  dom_el_from_handle(js_el_canonical(el.handle))
}

///|
extern "js" fn js_el_remove(el : Int) -> Unit =
  #|(h) => { try { const e = globalThis.__selune_web_rt.get(h); if (e && e.parentNode && typeof e.parentNode.removeChild === "function") e.parentNode.removeChild(e); } catch (_) {} }

///|
pub fn el_remove(el : DomEl) -> Unit {
  js_el_remove(el.handle)
}

///|
extern "js" fn js_el_click(el : Int) -> Unit =
  #|(h) => { try { const e = globalThis.__selune_web_rt.get(h); if (e && typeof e.click === "function") e.click(); } catch (_) {} }

///|
pub fn el_click(el : DomEl) -> Unit {
  js_el_click(el.handle)
}

///|
extern "js" fn js_el_focus(el : Int) -> Unit =
  #|(h) => { try { const e = globalThis.__selune_web_rt.get(h); if (e && typeof e.focus === "function") e.focus(); } catch (_) {} }

///|
pub fn el_focus(el : DomEl) -> Unit {
  js_el_focus(el.handle)
}

///|
extern "js" fn js_el_blur(el : Int) -> Unit =
  #|(h) => { try { const e = globalThis.__selune_web_rt.get(h); if (e && typeof e.blur === "function") e.blur(); } catch (_) {} }

///|
pub fn el_blur(el : DomEl) -> Unit {
  js_el_blur(el.handle)
}

///|
extern "js" fn js_el_set_selection(
  el : Int,
  start : Int,
  end : Int,
  backward : Bool,
) -> Bool =
  #|(h, s, e2, b) => { const el = globalThis.__selune_web_rt.get(h); try { if (!el || typeof el.setSelectionRange !== "function") return false; el.setSelectionRange(s, e2, b ? "backward" : "forward"); return true; } catch (_) { return false; } }

///|
pub fn el_set_selection(
  el : DomEl,
  start : Int,
  end : Int,
  backward : Bool,
) -> Bool {
  js_el_set_selection(el.handle, start, end, backward)
}

///|
extern "js" fn js_el_set_selection_dir(
  el : Int,
  start : Int,
  end : Int,
  direction : String,
) -> Bool =
  #|(h, s, e2, d) => { const el = globalThis.__selune_web_rt.get(h); try { if (!el || typeof el.setSelectionRange !== "function") return false; el.setSelectionRange(s, e2, d); return true; } catch (_) { return false; } }

///|
pub fn el_set_selection_dir(
  el : DomEl,
  start : Int,
  end : Int,
  direction : String,
) -> Bool {
  js_el_set_selection_dir(el.handle, start, end, direction)
}

///|
extern "js" fn js_el_get_selection_start(el : Int) -> Int =
  #|(h) => { const el = globalThis.__selune_web_rt.get(h); try { return el && typeof el.selectionStart === "number" ? el.selectionStart : -1; } catch (_) { return -1; } }

///|
pub fn el_get_selection_start(el : DomEl) -> Int {
  js_el_get_selection_start(el.handle)
}

///|
extern "js" fn js_el_get_selection_end(el : Int) -> Int =
  #|(h) => { const el = globalThis.__selune_web_rt.get(h); try { return el && typeof el.selectionEnd === "number" ? el.selectionEnd : -1; } catch (_) { return -1; } }

///|
pub fn el_get_selection_end(el : DomEl) -> Int {
  js_el_get_selection_end(el.handle)
}

///|
extern "js" fn js_el_get_selection_direction(el : Int) -> String =
  #|(h) => { const el = globalThis.__selune_web_rt.get(h); try { return el && typeof el.selectionDirection === "string" ? el.selectionDirection : "forward"; } catch (_) { return "forward"; } }

///|
pub fn el_get_selection_direction(el : DomEl) -> String {
  js_el_get_selection_direction(el.handle)
}

///|
extern "js" fn js_el_scroll_into_view(el : Int, smooth : Bool) -> Unit =
  #|(h, sm) => { try { const e = globalThis.__selune_web_rt.get(h); if (e && typeof e.scrollIntoView === "function") e.scrollIntoView({ behavior: sm ? "smooth" : "instant", block: "nearest" }); } catch (_) {} }

///|
pub fn el_scroll_into_view(el : DomEl, smooth : Bool) -> Unit {
  js_el_scroll_into_view(el.handle, smooth)
}

///|
extern "js" fn js_el_measure_rect_json(el : Int) -> String =
  #|(h) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e || typeof e.getBoundingClientRect !== "function") return ""; const r = e.getBoundingClientRect(); return JSON.stringify({ x: r.x, y: r.y, width: r.width, height: r.height, top: r.top, left: r.left, right: r.right, bottom: r.bottom }); } catch (_) { return ""; } }

///|
pub fn el_measure_rect_json(el : DomEl) -> String {
  js_el_measure_rect_json(el.handle)
}

///|
extern "js" fn js_el_show_modal(el : Int) -> Bool =
  #|(h) => { const e = globalThis.__selune_web_rt.get(h); try { if (!e || typeof e.showModal !== "function") return false; e.showModal(); return true; } catch (_) { return false; } }

///|
pub fn el_show_modal(el : DomEl) -> Bool {
  js_el_show_modal(el.handle)
}

///|
extern "js" fn js_el_close_dialog(el : Int) -> Unit =
  #|(h) => { const e = globalThis.__selune_web_rt.get(h); try { if (e && typeof e.close === "function") e.close(); } catch (_) {} }

///|
pub fn el_close_dialog(el : DomEl) -> Unit {
  js_el_close_dialog(el.handle)
}

///|
extern "js" fn js_el_show_popover(el : Int) -> Bool =
  #|(h) => { const e = globalThis.__selune_web_rt.get(h); try { if (!e || typeof e.showPopover !== "function") return false; e.showPopover(); return true; } catch (_) { return false; } }

///|
pub fn el_show_popover(el : DomEl) -> Bool {
  js_el_show_popover(el.handle)
}

///|
extern "js" fn js_el_hide_popover(el : Int) -> Unit =
  #|(h) => { const e = globalThis.__selune_web_rt.get(h); try { if (e && typeof e.hidePopover === "function") e.hidePopover(); } catch (_) {} }

///|
pub fn el_hide_popover(el : DomEl) -> Unit {
  js_el_hide_popover(el.handle)
}

///|
extern "js" fn js_doc_active_element() -> Int =
  #|() => globalThis.__selune_web_rt.allocTemp(typeof document !== "undefined" ? document.activeElement : null)

///|
pub fn doc_active_element() -> DomEl? {
  dom_el_from_handle(js_doc_active_element())
}

///|
extern "js" fn js_canvas_create(width : Int, height : Int) -> Int =
  #|(w, h) => { if (typeof document === "undefined") return 0; const c = document.createElement("canvas"); c.width = w; c.height = h; return globalThis.__selune_web_rt.alloc(c); }

///|
pub fn canvas_create(width : Int, height : Int) -> DomEl? {
  dom_el_from_handle(js_canvas_create(width, height))
}

///|
extern "js" fn js_canvas_resize(el : Int, width : Int, height : Int) -> Bool =
  #|(h, w, ht) => { const e = globalThis.__selune_web_rt.get(h); if (!e) return false; e.width = w; e.height = ht; return true; }

///|
pub fn canvas_resize(el : DomEl, width : Int, height : Int) -> Bool {
  js_canvas_resize(el.handle, width, height)
}

///|
extern "js" fn js_el_add_event_listener(
  el : Int,
  event_type : String,
  capture : Bool,
  passive : Bool,
  cb : (String) -> Bool,
) -> Int =
  #|(h, t, cap, pas, cb) => globalThis.__selune_web_rt.addListener(h, t, cap, pas, cb)

///|
pub fn el_add_event_listener(
  el : DomEl,
  event_type : String,
  capture : Bool,
  passive : Bool,
  cb : (String) -> Bool,
) -> Int {
  js_el_add_event_listener(el.handle, event_type, capture, passive, cb)
}

///|
extern "js" fn js_doc_add_event_listener(
  event_type : String,
  capture : Bool,
  passive : Bool,
  cb : (Int, String) -> Bool,
) -> Int =
  #|(t, cap, pas, cb) => globalThis.__selune_web_rt.addDocListener(t, cap, pas, cb)

///|
pub fn doc_add_event_listener(
  event_type : String,
  capture : Bool,
  passive : Bool,
  cb : (DomEl?, String) -> Bool,
) -> Int {
  js_doc_add_event_listener(event_type, capture, passive, fn(th, raw) { cb(dom_el_from_handle(th), raw) })
}

///|
extern "js" fn js_el_remove_event_listener(listener_id : Int) -> Unit =
  #|(id) => globalThis.__selune_web_rt.rmListener(id)

///|
pub fn el_remove_event_listener(listener_id : Int) -> Unit {
  js_el_remove_event_listener(listener_id)
}

///|
extern "js" fn js_window_scroll_to(x : Int, y : Int) -> Unit =
  #|(x, y) => { if (typeof window !== "undefined" && typeof window.scrollTo === "function") window.scrollTo(x, y); }

///|
pub fn window_scroll_to(x : Int, y : Int) -> Unit {
  js_window_scroll_to(x, y)
}

///|
extern "js" fn js_history_push_state(url : String) -> Bool =
  #|(u) => { try { if (typeof history === "undefined" || typeof history.pushState !== "function") return false; history.pushState(null, "", u); return true; } catch (_) { return false; } }

///|
pub fn history_push_state(url : String) -> Bool {
  js_history_push_state(url)
}

///|
extern "js" fn js_history_replace_state(url : String) -> Bool =
  #|(u) => { try { if (typeof history === "undefined" || typeof history.replaceState !== "function") return false; history.replaceState(null, "", u); return true; } catch (_) { return false; } }

///|
pub fn history_replace_state(url : String) -> Bool {
  js_history_replace_state(url)
}

///|
extern "js" fn js_location_href() -> String =
  #|() => (typeof location !== "undefined" && typeof location.href === "string") ? location.href : ""

///|
pub fn location_href() -> String {
  js_location_href()
}

///|
extern "js" fn js_location_origin() -> String =
  #|() => (typeof location !== "undefined" && typeof location.origin === "string") ? location.origin : ""

///|
pub fn location_origin() -> String {
  js_location_origin()
}

///|
extern "js" fn js_window_on_popstate(cb : (String) -> Unit) -> Int =
  #|(cb) => globalThis.__selune_web_rt.addPopstate(cb)

///|
pub fn window_on_popstate(cb : (String) -> Unit) -> Int {
  js_window_on_popstate(cb)
}

///|
extern "js" fn js_window_on_storage(cb : (String, String) -> Unit) -> Int =
  #|(cb) => globalThis.__selune_web_rt.addStorage(cb)

///|
pub fn window_on_storage(cb : (String, String) -> Unit) -> Int {
  js_window_on_storage(cb)
}

///|
extern "js" fn js_window_remove_listener(listener_id : Int) -> Unit =
  #|(id) => globalThis.__selune_web_rt.rmListener(id)

///|
pub fn window_remove_listener(listener_id : Int) -> Unit {
  js_window_remove_listener(listener_id)
}

///|
extern "js" fn js_media_query_matches(query : String) -> Bool =
  #|(q) => (typeof window !== "undefined" && typeof window.matchMedia === "function") ? !!window.matchMedia(q).matches : false

///|
pub fn media_query_matches(query : String) -> Bool {
  js_media_query_matches(query)
}

///|
extern "js" fn js_media_query_subscribe(
  query : String,
  cb : (Bool) -> Unit,
) -> Int =
  #|(q, cb) => globalThis.__selune_web_rt.addMedia(q, cb)

///|
pub fn media_query_subscribe(query : String, cb : (Bool) -> Unit) -> Int {
  js_media_query_subscribe(query, cb)
}

///|
extern "js" fn js_media_query_unsubscribe(listener_id : Int) -> Unit =
  #|(id) => globalThis.__selune_web_rt.rmListener(id)

///|
pub fn media_query_unsubscribe(listener_id : Int) -> Unit {
  js_media_query_unsubscribe(listener_id)
}

///|
extern "js" fn js_audio_unlock_supported() -> Bool =
  #|() => typeof window !== "undefined" && (typeof window.AudioContext === "function" || typeof window.webkitAudioContext === "function")

///|
pub fn audio_unlock_supported() -> Bool {
  js_audio_unlock_supported()
}

///|
extern "js" fn js_audio_context_create() -> Int =
  #|() => { try { const C = typeof window !== "undefined" ? (window.AudioContext || window.webkitAudioContext) : null; return typeof C === "function" ? globalThis.__selune_web_rt.allocTemp(new C()) : 0; } catch (_) { return 0; } }

///|
pub fn audio_context_create() -> AudioContext? {
  audio_context_from_handle(js_audio_context_create())
}

///|
extern "js" fn js_audio_context_state(ctx : Int) -> String =
  #|(h) => { const c = globalThis.__selune_web_rt.get(h); return c && typeof c.state === "string" ? c.state : ""; }

///|
pub fn audio_context_state(ctx : AudioContext) -> String {
  js_audio_context_state(ctx.handle)
}

///|
extern "js" fn js_audio_context_current_time(ctx : Int) -> Double =
  #|(h) => { const c = globalThis.__selune_web_rt.get(h); return c && typeof c.currentTime === "number" ? c.currentTime : 0; }

///|
pub fn audio_context_current_time(ctx : AudioContext) -> Double {
  js_audio_context_current_time(ctx.handle)
}

///|
extern "js" fn js_audio_context_destination(ctx : Int) -> Int =
  #|(h) => { const c = globalThis.__selune_web_rt.get(h); return c && c.destination ? globalThis.__selune_web_rt.allocTemp(c.destination) : 0; }

///|
pub fn audio_context_destination(ctx : AudioContext) -> AudioDestinationNode? {
  audio_destination_node_from_handle(js_audio_context_destination(ctx.handle))
}

///|
extern "js" fn js_audio_context_resume(
  ctx : Int,
  on_ok : () -> Unit,
  on_err : (Int, String) -> Unit,
) -> () -> Unit =
  #|(h, on_ok, on_err) => globalThis.__selune_web_rt.resumeAudio(h, on_ok, on_err)

///|
pub fn audio_context_resume(
  ctx : AudioContext,
  cb : (Result[Unit, TargetError]) -> Unit,
) -> AbortHandle {
  let cancel = js_audio_context_resume(
    ctx.handle,
    fn() { cb(Ok(())) },
    fn(code, msg) { cb(Err(decode_target_error(code, msg))) },
  )
  AbortHandle::new(cancel)
}

///|
extern "js" fn js_audio_context_create_oscillator(ctx : Int) -> Int =
  #|(h) => { try { const c = globalThis.__selune_web_rt.get(h); return c && typeof c.createOscillator === "function" ? globalThis.__selune_web_rt.allocTemp(c.createOscillator()) : 0; } catch (_) { return 0; } }

///|
pub fn audio_context_create_oscillator(ctx : AudioContext) -> OscillatorNode? {
  oscillator_node_from_handle(js_audio_context_create_oscillator(ctx.handle))
}

///|
extern "js" fn js_audio_context_create_gain(ctx : Int) -> Int =
  #|(h) => { try { const c = globalThis.__selune_web_rt.get(h); return c && typeof c.createGain === "function" ? globalThis.__selune_web_rt.allocTemp(c.createGain()) : 0; } catch (_) { return 0; } }

///|
pub fn audio_context_create_gain(ctx : AudioContext) -> GainNode? {
  gain_node_from_handle(js_audio_context_create_gain(ctx.handle))
}

///|
extern "js" fn js_audio_context_create_stereo_panner(ctx : Int) -> Int =
  #|(h) => { try { const c = globalThis.__selune_web_rt.get(h); return c && typeof c.createStereoPanner === "function" ? globalThis.__selune_web_rt.allocTemp(c.createStereoPanner()) : 0; } catch (_) { return 0; } }

///|
pub fn audio_context_create_stereo_panner(
  ctx : AudioContext,
) -> StereoPannerNode? {
  stereo_panner_node_from_handle(js_audio_context_create_stereo_panner(ctx.handle))
}

///|
extern "js" fn js_oscillator_set_frequency(
  osc : Int,
  freq_hz : Double,
) -> Bool =
  #|(h, f) => { try { const o = globalThis.__selune_web_rt.get(h); if (!o || !o.frequency) return false; o.frequency.value = f; return true; } catch (_) { return false; } }

///|
pub fn oscillator_set_frequency(
  osc : OscillatorNode,
  freq_hz : Double,
) -> Bool {
  js_oscillator_set_frequency(osc.handle, freq_hz)
}

///|
extern "js" fn js_gain_set_value(gain : Int, value : Double) -> Bool =
  #|(h, v) => { try { const g = globalThis.__selune_web_rt.get(h); if (!g || !g.gain) return false; g.gain.value = v; return true; } catch (_) { return false; } }

///|
pub fn gain_set_value(gain : GainNode, value : Double) -> Bool {
  js_gain_set_value(gain.handle, value)
}

///|
extern "js" fn js_stereo_panner_set_pan(panner : Int, pan : Double) -> Bool =
  #|(h, p) => { try { const n = globalThis.__selune_web_rt.get(h); if (!n || !n.pan) return false; n.pan.value = p; return true; } catch (_) { return false; } }

///|
pub fn stereo_panner_set_pan(panner : StereoPannerNode, pan : Double) -> Bool {
  js_stereo_panner_set_pan(panner.handle, pan)
}

///|
extern "js" fn js_oscillator_connect_gain(osc : Int, dst : Int) -> Bool =
  #|(a, b) => { try { const rt = globalThis.__selune_web_rt; const oa = rt.get(a); const db = rt.get(b); if (!oa || !db || typeof oa.connect !== "function") return false; oa.connect(db); return true; } catch (_) { return false; } }

///|
pub fn oscillator_connect_gain(osc : OscillatorNode, dst : GainNode) -> Bool {
  js_oscillator_connect_gain(osc.handle, dst.handle)
}

///|
extern "js" fn js_gain_connect_panner(gain : Int, dst : Int) -> Bool =
  #|(a, b) => { try { const rt = globalThis.__selune_web_rt; const ga = rt.get(a); const db = rt.get(b); if (!ga || !db || typeof ga.connect !== "function") return false; ga.connect(db); return true; } catch (_) { return false; } }

///|
pub fn gain_connect_panner(gain : GainNode, dst : StereoPannerNode) -> Bool {
  js_gain_connect_panner(gain.handle, dst.handle)
}

///|
extern "js" fn js_gain_connect_destination(gain : Int, dst : Int) -> Bool =
  #|(a, b) => { try { const rt = globalThis.__selune_web_rt; const ga = rt.get(a); const db = rt.get(b); if (!ga || !db || typeof ga.connect !== "function") return false; ga.connect(db); return true; } catch (_) { return false; } }

///|
pub fn gain_connect_destination(
  gain : GainNode,
  dst : AudioDestinationNode,
) -> Bool {
  js_gain_connect_destination(gain.handle, dst.handle)
}

///|
extern "js" fn js_panner_connect_destination(panner : Int, dst : Int) -> Bool =
  #|(a, b) => { try { const rt = globalThis.__selune_web_rt; const pa = rt.get(a); const db = rt.get(b); if (!pa || !db || typeof pa.connect !== "function") return false; pa.connect(db); return true; } catch (_) { return false; } }

///|
pub fn panner_connect_destination(
  panner : StereoPannerNode,
  dst : AudioDestinationNode,
) -> Bool {
  js_panner_connect_destination(panner.handle, dst.handle)
}

///|
extern "js" fn js_oscillator_start(osc : Int) -> Bool =
  #|(h) => { try { const o = globalThis.__selune_web_rt.get(h); if (!o || typeof o.start !== "function") return false; o.start(); return true; } catch (_) { return false; } }

///|
pub fn oscillator_start(osc : OscillatorNode) -> Bool {
  js_oscillator_start(osc.handle)
}

///|
extern "js" fn js_oscillator_stop_at(osc : Int, when_sec : Double) -> Bool =
  #|(h, w) => { try { const o = globalThis.__selune_web_rt.get(h); if (!o || typeof o.stop !== "function") return false; o.stop(w); return true; } catch (_) { return false; } }

///|
pub fn oscillator_stop_at(osc : OscillatorNode, when_sec : Double) -> Bool {
  js_oscillator_stop_at(osc.handle, when_sec)
}

///|
extern "js" fn js_audio_context_release(ctx : Int) -> Unit =
  #|(h) => globalThis.__selune_web_rt.release(h)

///|
pub fn audio_context_release(ctx : AudioContext) -> Unit {
  js_audio_context_release(ctx.handle)
}

///|
extern "js" fn js_oscillator_release(osc : Int) -> Unit =
  #|(h) => globalThis.__selune_web_rt.release(h)

///|
pub fn oscillator_release(osc : OscillatorNode) -> Unit {
  js_oscillator_release(osc.handle)
}

///|
extern "js" fn js_gain_release(gain : Int) -> Unit =
  #|(h) => globalThis.__selune_web_rt.release(h)

///|
pub fn gain_release(gain : GainNode) -> Unit {
  js_gain_release(gain.handle)
}

///|
extern "js" fn js_stereo_panner_release(panner : Int) -> Unit =
  #|(h) => globalThis.__selune_web_rt.release(h)

///|
pub fn stereo_panner_release(panner : StereoPannerNode) -> Unit {
  js_stereo_panner_release(panner.handle)
}

///|
extern "js" fn js_audio_destination_release(dst : Int) -> Unit =
  #|(h) => globalThis.__selune_web_rt.release(h)

///|
pub fn audio_destination_release(dst : AudioDestinationNode) -> Unit {
  js_audio_destination_release(dst.handle)
}

///|
extern "js" fn js_blob_create_url(
  content : String,
  mime_type : String,
) -> String =
  #|(content, mime) => { try { if (typeof Blob !== "function" || typeof URL === "undefined" || typeof URL.createObjectURL !== "function") return ""; return URL.createObjectURL(new Blob([content], { type: mime })); } catch (_) { return ""; } }

///|
pub fn blob_create_url(content : String, mime_type : String) -> String {
  js_blob_create_url(content, mime_type)
}

///|
extern "js" fn js_blob_revoke_url(url : String) -> Unit =
  #|(url) => { try { if (url && typeof URL !== "undefined" && typeof URL.revokeObjectURL === "function") URL.revokeObjectURL(url); } catch (_) {} }

///|
pub fn blob_revoke_url(url : String) -> Unit {
  js_blob_revoke_url(url)
}

///|
extern "js" fn js_file_read_text_async(
  name : String,
  on_ok : (String) -> Unit,
  on_err : (Int, String) -> Unit,
) -> () -> Unit =
  #|(name, on_ok, on_err) => globalThis.__selune_web_rt.readFileText(name, on_ok, on_err)

///|
pub fn file_read_text_async(
  name : String,
  cb : (Result[String, TargetError]) -> Unit,
) -> AbortHandle {
  let cancel = js_file_read_text_async(
    name,
    fn(v) { cb(Ok(v)) },
    fn(code, msg) { cb(Err(decode_target_error(code, msg))) },
  )
  AbortHandle::new(cancel)
}
