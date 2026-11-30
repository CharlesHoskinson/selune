///|
/// Deterministic Wasm-GC DOM bridge code generator (`SWB2-001`, `SWB2-002`, `SWB2-003`, `SWB2-006`).
/// Emits three synchronized artifacts from `idl/jenevelle.webidl`:
///   1. `libs/jenevelle/src/web_api_wasm_gc.mbt` (target `["wasm-gc"]`, exact v1 `.mbti` parity,
///      zero `String`-typed raw `extern "wasm"` imports)
///   2. `libs/jenevelle/wasm_bridge/glue/abi_manifest.json` (versioned allowlisted ABI manifest)
///   3. `libs/jenevelle/wasm_bridge/glue/selune_wasm_gc_bridge.mjs` (CSP-safe static ES module
///      with per-instance arena, Wasm-GC + JS string builtins probes, streaming/buffered loader,
///      and Brotli-compressed size strictly <= 16 KiB).

///|
pub let wasm_gc_abi_module : String = "selune.web.v2"

///|
pub let wasm_gc_abi_version : Int = 2

///|
pub let wasm_gc_abi_version_string : String = "selune.web.v2/2"

///|
#derive(Eq, Debug)
pub(all) struct GeneratedWasmGcBridge {
  mbt_source : String
  abi_manifest_json : String
  js_glue_source : String
}

///|
#derive(Eq, Debug)
pub(all) struct WasmAbiImportEntry {
  module_name : String
  field_name : String
  iface_name : String
  wasm_signature : String
  string_mode : String
  ownership : String
  callback_semantics : String
}

///|
/// Returns CLI arguments via `moonbitlang/core/env` across all targets.
pub fn cli_args() -> Array[String] {
  @env.args()
}

///|
/// Explicit UTF-16 code-unit lexicographical comparison (unlike RC1's shortlex `String::compare`).
pub fn lexical_compare(a : String, b : String) -> Int {
  let na = a.length()
  let nb = b.length()
  let n = if na < nb { na } else { nb }
  for i = 0; i < n; i = i + 1 {
    let ca = a.code_unit_at(i).to_int()
    let cb = b.code_unit_at(i).to_int()
    if ca < cb {
      return -1
    } else if ca > cb {
      return 1
    }
  }
  if na < nb {
    -1
  } else if na > nb {
    1
  } else {
    0
  }
}

///|
priv struct ApprovedWasmGcOp {
  params : Array[IdlType]
  ret : IdlType
  default_expr : String?
  js_impl : String
}

///|
/// Curated positive allowlist of approved Wasm-GC WebIDL operations, exact signatures,
/// default expressions, and vetted static JS bindings (`SWB2-002`).
/// Unknown operations or mismatched signatures are rejected fail-closed BEFORE emission,
/// and JS glue emission draws strictly from `js_impl` here rather than untrusted `@js`.
fn lookup_approved_wasm_gc_op(name : String) -> ApprovedWasmGcOp? {
  match name {
    "is_browser" => Some({ params: [], ret: TBool, default_expr: None, js_impl: "() => typeof window !== \"undefined\" && typeof document !== \"undefined\"" })
    "now_ms" => Some({ params: [], ret: TDouble, default_expr: None, js_impl: "() => (typeof performance !== \"undefined\" && typeof performance.now === \"function\") ? performance.now() : Date.now()" })
    "set_timeout" => Some({ params: [TVoidCallback, TInt], ret: TInt, default_expr: None, js_impl: "(cb, ms) => rt.setTimeout(cb, ms)" })
    "clear_timeout" => Some({ params: [TInt], ret: TUnit, default_expr: None, js_impl: "(id) => rt.clearTimeout(id)" })
    "request_animation_frame" => Some({ params: [TFrameCallback], ret: TInt, default_expr: None, js_impl: "(cb) => rt.reqRaf(cb)" })
    "cancel_animation_frame" => Some({ params: [TInt], ret: TUnit, default_expr: None, js_impl: "(id) => rt.cancelRaf(id)" })
    "queue_microtask" => Some({ params: [TVoidCallback], ret: TUnit, default_expr: None, js_impl: "(cb) => rt.queueMicrotask(cb)" })
    "microtask_supported" => Some({ params: [], ret: TBool, default_expr: None, js_impl: "() => typeof queueMicrotask === \"function\" || typeof Promise === \"function\"" })
    "random_hex" => Some({ params: [], ret: TString, default_expr: None, js_impl: "() => { try { if (typeof crypto !== \"undefined\" && typeof crypto.getRandomValues === \"function\") { const a = new Uint32Array(2); crypto.getRandomValues(a); return a[0].toString(16).padStart(8, \"0\") + a[1].toString(16).padStart(8, \"0\"); } } catch (_) {} return Math.floor(Math.random() * 0xffffffff).toString(16).padStart(8, \"0\") + Math.floor(Date.now() % 0xffffffff).toString(16).padStart(8, \"0\"); }" })
    "storage_read_tagged" => Some({ params: [TString], ret: TString, default_expr: Some("\"U\""), js_impl: "(k) => { try { if (typeof window === \"undefined\" || !window.localStorage || typeof window.localStorage.getItem !== \"function\") return \"U\"; const v = window.localStorage.getItem(k); return v === null ? \"A\" : \"F:\" + v; } catch (_) { return \"D\"; } }" })
    "storage_write_code" => Some({ params: [TString, TString], ret: TInt, default_expr: Some("3"), js_impl: "(k, v) => { try { if (typeof window === \"undefined\" || !window.localStorage || typeof window.localStorage.setItem !== \"function\") return 3; window.localStorage.setItem(k, v); return 0; } catch (e) { const n = e && e.name ? String(e.name) : \"\"; return (n === \"QuotaExceededError\" || n === \"NS_ERROR_DOM_QUOTA_REACHED\") ? 1 : 2; } }" })
    "storage_remove_code" => Some({ params: [TString], ret: TInt, default_expr: Some("3"), js_impl: "(k) => { try { if (typeof window === \"undefined\" || !window.localStorage || typeof window.localStorage.removeItem !== \"function\") return 3; window.localStorage.removeItem(k); return 0; } catch (_) { return 2; } }" })
    "storage_len" => Some({ params: [], ret: TInt, default_expr: Some("-1"), js_impl: "() => { try { return (typeof window === \"undefined\" || !window.localStorage) ? -1 : window.localStorage.length; } catch (_) { return -1; } }" })
    "storage_key" => Some({ params: [TInt], ret: TStringOpt, default_expr: None, js_impl: "(i) => { try { if (typeof window === \"undefined\" || !window.localStorage || i < 0) return \"\"; const k = window.localStorage.key(i); return k === null ? \"\" : \"F:\" + k; } catch (_) { return \"\"; } }" })
    "web_lock_supported" => Some({ params: [], ret: TBool, default_expr: None, js_impl: "() => typeof window !== \"undefined\" && typeof navigator !== \"undefined\" && !!navigator.locks && typeof navigator.locks.request === \"function\"" })
    "web_lock_request" => Some({ params: [TString, TAsyncUnitCallback], ret: TAbortHandle, default_expr: None, js_impl: "(name, on_ok, on_err) => rt.lockRequest(name, on_ok, on_err)" })
    "dom_head" => Some({ params: [], ret: TDomElOpt, default_expr: None, js_impl: "() => rt.alloc(typeof document !== \"undefined\" ? document.head : null)" })
    "dom_body" => Some({ params: [], ret: TDomElOpt, default_expr: None, js_impl: "() => rt.alloc(typeof document !== \"undefined\" ? document.body : null)" })
    "dom_get" => Some({ params: [TString], ret: TDomElOpt, default_expr: None, js_impl: "(id) => rt.alloc(typeof document !== \"undefined\" ? document.getElementById(id) : null)" })
    "dom_exists" => Some({ params: [TString], ret: TBool, default_expr: None, js_impl: "(id) => typeof document !== \"undefined\" && document.getElementById(id) !== null" })
    "dom_create" => Some({ params: [TString], ret: TDomElOpt, default_expr: None, js_impl: "(tag) => { try { return rt.alloc(typeof document !== \"undefined\" ? document.createElement(tag) : null); } catch (_) { return 0; } }" })
    "dom_create_text" => Some({ params: [TString], ret: TDomElOpt, default_expr: None, js_impl: "(t) => { try { return rt.alloc(typeof document !== \"undefined\" ? document.createTextNode(t) : null); } catch (_) { return 0; } }" })
    "dom_release" => Some({ params: [TDomEl], ret: TUnit, default_expr: None, js_impl: "(h) => rt.release(h)" })
    "el_set_text" => Some({ params: [TDomEl, TString], ret: TBool, default_expr: None, js_impl: "(h, t) => { try { const e = rt.get(h); if (!e) return false; e.textContent = t; return true; } catch (_) { return false; } }" })
    "el_get_text" => Some({ params: [TDomEl], ret: TString, default_expr: None, js_impl: "(h) => { try { const e = rt.get(h); return e && typeof e.textContent === \"string\" ? e.textContent : \"\"; } catch (_) { return \"\"; } }" })
    "el_set_class" => Some({ params: [TDomEl, TString], ret: TBool, default_expr: None, js_impl: "(h, c) => { try { const e = rt.get(h); if (!e) return false; e.className = c; return true; } catch (_) { return false; } }" })
    "el_set_attr" => Some({ params: [TDomEl, TString, TString], ret: TBool, default_expr: None, js_impl: "(h, n, v) => { try { const e = rt.get(h); if (!e || typeof e.setAttribute !== \"function\") return false; e.setAttribute(n, v); return true; } catch (_) { return false; } }" })
    "el_remove_attr" => Some({ params: [TDomEl, TString], ret: TBool, default_expr: None, js_impl: "(h, n) => { try { const e = rt.get(h); if (!e || typeof e.removeAttribute !== \"function\") return false; e.removeAttribute(n); return true; } catch (_) { return false; } }" })
    "el_get_attr" => Some({ params: [TDomEl, TString], ret: TStringOpt, default_expr: None, js_impl: "(h, n) => { try { const e = rt.get(h); if (!e || typeof e.getAttribute !== \"function\") return \"\"; const v = e.getAttribute(n); return v === null ? \"\" : \"F:\" + v; } catch (_) { return \"\"; } }" })
    "el_set_prop_str" => Some({ params: [TDomEl, TString, TString], ret: TBool, default_expr: None, js_impl: "(h, n, v) => { try { const e = rt.get(h); if (!e) return false; e[n] = v; return true; } catch (_) { return false; } }" })
    "el_get_prop_str" => Some({ params: [TDomEl, TString], ret: TString, default_expr: None, js_impl: "(h, n) => { try { const e = rt.get(h); return e && e[n] != null ? String(e[n]) : \"\"; } catch (_) { return \"\"; } }" })
    "el_set_prop_bool" => Some({ params: [TDomEl, TString, TBool], ret: TBool, default_expr: None, js_impl: "(h, n, v) => { try { const e = rt.get(h); if (!e) return false; e[n] = v; return true; } catch (_) { return false; } }" })
    "el_get_prop_bool" => Some({ params: [TDomEl, TString], ret: TBool, default_expr: None, js_impl: "(h, n) => { try { const e = rt.get(h); return !!(e && e[n]); } catch (_) { return false; } }" })
    "el_append_child" => Some({ params: [TDomEl, TDomEl], ret: TBool, default_expr: None, js_impl: "(p, c) => { try { const pe = rt.get(p); const ce = rt.get(c); if (!pe || !ce || typeof pe.appendChild !== \"function\") return false; pe.appendChild(ce); return true; } catch (_) { return false; } }" })
    "el_insert_before" => Some({ params: [TDomEl, TDomEl, TDomElOpt], ret: TBool, default_expr: None, js_impl: "(p, c, r) => { try { const pe = rt.get(p); const ce = rt.get(c); if (!pe || !ce || typeof pe.insertBefore !== \"function\") return false; const re = r > 0 ? rt.get(r) : null; if (r > 0 && !re) return false; pe.insertBefore(ce, re); return true; } catch (_) { return false; } }" })
    "el_remove_child" => Some({ params: [TDomEl, TDomEl], ret: TBool, default_expr: None, js_impl: "(p, c) => { try { const pe = rt.get(p); const ce = rt.get(c); if (!pe || !ce || typeof pe.removeChild !== \"function\") return false; pe.removeChild(ce); return true; } catch (_) { return false; } }" })
    "el_parent" => Some({ params: [TDomEl], ret: TDomElOpt, default_expr: None, js_impl: "(h) => { const e = rt.get(h); return rt.allocTemp(e ? e.parentElement : null); }" })
    "el_child_count" => Some({ params: [TDomEl], ret: TInt, default_expr: None, js_impl: "(h) => { const e = rt.get(h); return e && e.childNodes ? e.childNodes.length : 0; }" })
    "el_child_at" => Some({ params: [TDomEl, TInt], ret: TDomElOpt, default_expr: None, js_impl: "(h, i) => { const e = rt.get(h); return (e && e.childNodes && i >= 0 && i < e.childNodes.length) ? rt.alloc(e.childNodes[i]) : 0; }" })
    "el_node_type" => Some({ params: [TDomEl], ret: TInt, default_expr: None, js_impl: "(h) => { const e = rt.get(h); return e && typeof e.nodeType === \"number\" ? e.nodeType : 0; }" })
    "el_tag_name" => Some({ params: [TDomEl], ret: TString, default_expr: None, js_impl: "(h) => { const e = rt.get(h); return e && typeof e.tagName === \"string\" ? e.tagName.toLowerCase() : \"\"; }" })
    "el_is_connected" => Some({ params: [TDomEl], ret: TBool, default_expr: None, js_impl: "(h) => { const e = rt.get(h); return !!(e && e.isConnected); }" })
    "el_matches_doc_id" => Some({ params: [TDomEl, TString], ret: TBool, default_expr: None, js_impl: "(h, id) => { const e = rt.get(h); return !!(e && e.isConnected && typeof document !== \"undefined\" && document.getElementById(id) === e); }" })
    "el_attr_names_json" => Some({ params: [TDomEl], ret: TString, default_expr: Some("\"[]\""), js_impl: "(h) => { const e = rt.get(h); if (!e || !e.attributes) return \"[]\"; const a = []; for (let i = 0; i < e.attributes.length; i++) a.push(e.attributes[i].name); return JSON.stringify(a); }" })
    "el_same" => Some({ params: [TDomEl, TDomEl], ret: TBool, default_expr: None, js_impl: "(a, b) => rt.same(a, b)" })
    "el_canonical" => Some({ params: [TDomEl], ret: TDomElOpt, default_expr: None, js_impl: "(h) => rt.canonical(h)" })
    "el_remove" => Some({ params: [TDomEl], ret: TUnit, default_expr: None, js_impl: "(h) => { try { const e = rt.get(h); if (e && e.parentNode && typeof e.parentNode.removeChild === \"function\") e.parentNode.removeChild(e); } catch (_) {} }" })
    "el_click" => Some({ params: [TDomEl], ret: TUnit, default_expr: None, js_impl: "(h) => { try { const e = rt.get(h); if (e && typeof e.click === \"function\") e.click(); } catch (_) {} }" })
    "el_focus" => Some({ params: [TDomEl], ret: TUnit, default_expr: None, js_impl: "(h) => { try { const e = rt.get(h); if (e && typeof e.focus === \"function\") e.focus(); } catch (_) {} }" })
    "el_blur" => Some({ params: [TDomEl], ret: TUnit, default_expr: None, js_impl: "(h) => { try { const e = rt.get(h); if (e && typeof e.blur === \"function\") e.blur(); } catch (_) {} }" })
    "el_set_selection" => Some({ params: [TDomEl, TInt, TInt, TBool], ret: TBool, default_expr: None, js_impl: "(h, s, e2, b) => { const el = rt.get(h); try { if (!el || typeof el.setSelectionRange !== \"function\") return false; el.setSelectionRange(s, e2, b ? \"backward\" : \"forward\"); return true; } catch (_) { return false; } }" })
    "el_set_selection_dir" => Some({ params: [TDomEl, TInt, TInt, TString], ret: TBool, default_expr: None, js_impl: "(h, s, e2, d) => { const el = rt.get(h); try { if (!el || typeof el.setSelectionRange !== \"function\") return false; el.setSelectionRange(s, e2, d); return true; } catch (_) { return false; } }" })
    "el_get_selection_start" => Some({ params: [TDomEl], ret: TInt, default_expr: Some("-1"), js_impl: "(h) => { const el = rt.get(h); try { return el && typeof el.selectionStart === \"number\" ? el.selectionStart : -1; } catch (_) { return -1; } }" })
    "el_get_selection_end" => Some({ params: [TDomEl], ret: TInt, default_expr: Some("-1"), js_impl: "(h) => { const el = rt.get(h); try { return el && typeof el.selectionEnd === \"number\" ? el.selectionEnd : -1; } catch (_) { return -1; } }" })
    "el_get_selection_direction" => Some({ params: [TDomEl], ret: TString, default_expr: Some("\"forward\""), js_impl: "(h) => { const el = rt.get(h); try { return el && typeof el.selectionDirection === \"string\" ? el.selectionDirection : \"forward\"; } catch (_) { return \"forward\"; } }" })
    "el_scroll_into_view" => Some({ params: [TDomEl, TBool], ret: TUnit, default_expr: None, js_impl: "(h, sm) => { try { const e = rt.get(h); if (e && typeof e.scrollIntoView === \"function\") e.scrollIntoView({ behavior: sm ? \"smooth\" : \"instant\", block: \"nearest\" }); } catch (_) {} }" })
    "el_measure_rect_json" => Some({ params: [TDomEl], ret: TString, default_expr: None, js_impl: "(h) => { try { const e = rt.get(h); if (!e || typeof e.getBoundingClientRect !== \"function\") return \"\"; const r = e.getBoundingClientRect(); return JSON.stringify({ x: r.x, y: r.y, width: r.width, height: r.height, top: r.top, left: r.left, right: r.right, bottom: r.bottom }); } catch (_) { return \"\"; } }" })
    "el_show_modal" => Some({ params: [TDomEl], ret: TBool, default_expr: None, js_impl: "(h) => { const e = rt.get(h); try { if (!e || typeof e.showModal !== \"function\") return false; e.showModal(); return true; } catch (_) { return false; } }" })
    "el_close_dialog" => Some({ params: [TDomEl], ret: TUnit, default_expr: None, js_impl: "(h) => { const e = rt.get(h); try { if (e && typeof e.close === \"function\") e.close(); } catch (_) {} }" })
    "el_show_popover" => Some({ params: [TDomEl], ret: TBool, default_expr: None, js_impl: "(h) => { const e = rt.get(h); try { if (!e || typeof e.showPopover !== \"function\") return false; e.showPopover(); return true; } catch (_) { return false; } }" })
    "el_hide_popover" => Some({ params: [TDomEl], ret: TUnit, default_expr: None, js_impl: "(h) => { const e = rt.get(h); try { if (e && typeof e.hidePopover === \"function\") e.hidePopover(); } catch (_) {} }" })
    "doc_active_element" => Some({ params: [], ret: TDomElOpt, default_expr: None, js_impl: "() => rt.allocTemp(typeof document !== \"undefined\" ? document.activeElement : null)" })
    "canvas_create" => Some({ params: [TInt, TInt], ret: TDomElOpt, default_expr: None, js_impl: "(w, h) => { if (typeof document === \"undefined\") return 0; const c = document.createElement(\"canvas\"); c.width = w; c.height = h; return rt.alloc(c); }" })
    "canvas_resize" => Some({ params: [TDomEl, TInt, TInt], ret: TBool, default_expr: None, js_impl: "(h, w, ht) => { const e = rt.get(h); if (!e) return false; e.width = w; e.height = ht; return true; }" })
    "el_add_event_listener" => Some({ params: [TDomEl, TString, TBool, TBool, TEventCallback], ret: TInt, default_expr: None, js_impl: "(h, t, cap, pas, cb) => rt.addListener(h, t, cap, pas, cb)" })
    "doc_add_event_listener" => Some({ params: [TString, TBool, TBool, TTargetEventCallback], ret: TInt, default_expr: None, js_impl: "(t, cap, pas, cb) => rt.addDocListener(t, cap, pas, cb)" })
    "el_remove_event_listener" => Some({ params: [TInt], ret: TUnit, default_expr: None, js_impl: "(id) => rt.rmListener(id)" })
    "window_scroll_to" => Some({ params: [TInt, TInt], ret: TUnit, default_expr: None, js_impl: "(x, y) => { if (typeof window !== \"undefined\" && typeof window.scrollTo === \"function\") window.scrollTo(x, y); }" })
    "history_push_state" => Some({ params: [TString], ret: TBool, default_expr: None, js_impl: "(u) => { try { if (typeof history === \"undefined\" || typeof history.pushState !== \"function\") return false; history.pushState(null, \"\", u); return true; } catch (_) { return false; } }" })
    "history_replace_state" => Some({ params: [TString], ret: TBool, default_expr: None, js_impl: "(u) => { try { if (typeof history === \"undefined\" || typeof history.replaceState !== \"function\") return false; history.replaceState(null, \"\", u); return true; } catch (_) { return false; } }" })
    "location_href" => Some({ params: [], ret: TString, default_expr: None, js_impl: "() => (typeof location !== \"undefined\" && typeof location.href === \"string\") ? location.href : \"\"" })
    "location_origin" => Some({ params: [], ret: TString, default_expr: None, js_impl: "() => (typeof location !== \"undefined\" && typeof location.origin === \"string\") ? location.origin : \"\"" })
    "window_on_popstate" => Some({ params: [TStringCallback], ret: TInt, default_expr: None, js_impl: "(cb) => rt.addPopstate(cb)" })
    "window_on_storage" => Some({ params: [TStorageEventCallback], ret: TInt, default_expr: None, js_impl: "(cb) => rt.addStorage(cb)" })
    "window_remove_listener" => Some({ params: [TInt], ret: TUnit, default_expr: None, js_impl: "(id) => rt.rmListener(id)" })
    "media_query_matches" => Some({ params: [TString], ret: TBool, default_expr: None, js_impl: "(q) => (typeof window !== \"undefined\" && typeof window.matchMedia === \"function\") ? !!window.matchMedia(q).matches : false" })
    "media_query_subscribe" => Some({ params: [TString, TBoolCallback], ret: TInt, default_expr: None, js_impl: "(q, cb) => rt.addMedia(q, cb)" })
    "media_query_unsubscribe" => Some({ params: [TInt], ret: TUnit, default_expr: None, js_impl: "(id) => rt.rmListener(id)" })
    "audio_unlock_supported" => Some({ params: [], ret: TBool, default_expr: None, js_impl: "() => typeof window !== \"undefined\" && (typeof window.AudioContext === \"function\" || typeof window.webkitAudioContext === \"function\")" })
    "audio_context_create" => Some({ params: [], ret: TAudioContextOpt, default_expr: None, js_impl: "() => { try { const C = typeof window !== \"undefined\" ? (window.AudioContext || window.webkitAudioContext) : null; return typeof C === \"function\" ? rt.allocTemp(new C()) : 0; } catch (_) { return 0; } }" })
    "audio_context_state" => Some({ params: [TAudioContext], ret: TString, default_expr: None, js_impl: "(h) => { const c = rt.get(h); return c && typeof c.state === \"string\" ? c.state : \"\"; }" })
    "audio_context_current_time" => Some({ params: [TAudioContext], ret: TDouble, default_expr: None, js_impl: "(h) => { const c = rt.get(h); return c && typeof c.currentTime === \"number\" ? c.currentTime : 0; }" })
    "audio_context_destination" => Some({ params: [TAudioContext], ret: TAudioDestinationNodeOpt, default_expr: None, js_impl: "(h) => { const c = rt.get(h); return c && c.destination ? rt.allocTemp(c.destination) : 0; }" })
    "audio_context_resume" => Some({ params: [TAudioContext, TAsyncUnitCallback], ret: TAbortHandle, default_expr: None, js_impl: "(h, on_ok, on_err) => rt.resumeAudio(h, on_ok, on_err)" })
    "audio_context_create_oscillator" => Some({ params: [TAudioContext], ret: TOscillatorNodeOpt, default_expr: None, js_impl: "(h) => { try { const c = rt.get(h); return c && typeof c.createOscillator === \"function\" ? rt.allocTemp(c.createOscillator()) : 0; } catch (_) { return 0; } }" })
    "audio_context_create_gain" => Some({ params: [TAudioContext], ret: TGainNodeOpt, default_expr: None, js_impl: "(h) => { try { const c = rt.get(h); return c && typeof c.createGain === \"function\" ? rt.allocTemp(c.createGain()) : 0; } catch (_) { return 0; } }" })
    "audio_context_create_stereo_panner" => Some({ params: [TAudioContext], ret: TStereoPannerNodeOpt, default_expr: None, js_impl: "(h) => { try { const c = rt.get(h); return c && typeof c.createStereoPanner === \"function\" ? rt.allocTemp(c.createStereoPanner()) : 0; } catch (_) { return 0; } }" })
    "oscillator_set_frequency" => Some({ params: [TOscillatorNode, TDouble], ret: TBool, default_expr: None, js_impl: "(h, f) => { try { const o = rt.get(h); if (!o || !o.frequency) return false; o.frequency.value = f; return true; } catch (_) { return false; } }" })
    "gain_set_value" => Some({ params: [TGainNode, TDouble], ret: TBool, default_expr: None, js_impl: "(h, v) => { try { const g = rt.get(h); if (!g || !g.gain) return false; g.gain.value = v; return true; } catch (_) { return false; } }" })
    "stereo_panner_set_pan" => Some({ params: [TStereoPannerNode, TDouble], ret: TBool, default_expr: None, js_impl: "(h, p) => { try { const n = rt.get(h); if (!n || !n.pan) return false; n.pan.value = p; return true; } catch (_) { return false; } }" })
    "oscillator_connect_gain" => Some({ params: [TOscillatorNode, TGainNode], ret: TBool, default_expr: None, js_impl: "(a, b) => { try { const oa = rt.get(a); const db = rt.get(b); if (!oa || !db || typeof oa.connect !== \"function\") return false; oa.connect(db); return true; } catch (_) { return false; } }" })
    "gain_connect_panner" => Some({ params: [TGainNode, TStereoPannerNode], ret: TBool, default_expr: None, js_impl: "(a, b) => { try { const ga = rt.get(a); const db = rt.get(b); if (!ga || !db || typeof ga.connect !== \"function\") return false; ga.connect(db); return true; } catch (_) { return false; } }" })
    "gain_connect_destination" => Some({ params: [TGainNode, TAudioDestinationNode], ret: TBool, default_expr: None, js_impl: "(a, b) => { try { const ga = rt.get(a); const db = rt.get(b); if (!ga || !db || typeof ga.connect !== \"function\") return false; ga.connect(db); return true; } catch (_) { return false; } }" })
    "panner_connect_destination" => Some({ params: [TStereoPannerNode, TAudioDestinationNode], ret: TBool, default_expr: None, js_impl: "(a, b) => { try { const pa = rt.get(a); const db = rt.get(b); if (!pa || !db || typeof pa.connect !== \"function\") return false; pa.connect(db); return true; } catch (_) { return false; } }" })
    "oscillator_start" => Some({ params: [TOscillatorNode], ret: TBool, default_expr: None, js_impl: "(h) => { try { const o = rt.get(h); if (!o || typeof o.start !== \"function\") return false; o.start(); return true; } catch (_) { return false; } }" })
    "oscillator_stop_at" => Some({ params: [TOscillatorNode, TDouble], ret: TBool, default_expr: None, js_impl: "(h, w) => { try { const o = rt.get(h); if (!o || typeof o.stop !== \"function\") return false; o.stop(w); return true; } catch (_) { return false; } }" })
    "audio_context_release" => Some({ params: [TAudioContext], ret: TUnit, default_expr: None, js_impl: "(h) => rt.release(h)" })
    "oscillator_release" => Some({ params: [TOscillatorNode], ret: TUnit, default_expr: None, js_impl: "(h) => rt.release(h)" })
    "gain_release" => Some({ params: [TGainNode], ret: TUnit, default_expr: None, js_impl: "(h) => rt.release(h)" })
    "stereo_panner_release" => Some({ params: [TStereoPannerNode], ret: TUnit, default_expr: None, js_impl: "(h) => rt.release(h)" })
    "audio_destination_release" => Some({ params: [TAudioDestinationNode], ret: TUnit, default_expr: None, js_impl: "(h) => rt.release(h)" })
    "blob_create_url" => Some({ params: [TString, TString], ret: TString, default_expr: None, js_impl: "(content, mime) => { try { if (typeof Blob !== \"function\" || typeof URL === \"undefined\" || typeof URL.createObjectURL !== \"function\") return \"\"; return URL.createObjectURL(new Blob([content], { type: mime })); } catch (_) { return \"\"; } }" })
    "blob_revoke_url" => Some({ params: [TString], ret: TUnit, default_expr: None, js_impl: "(url) => { try { if (url && typeof URL !== \"undefined\" && typeof URL.revokeObjectURL === \"function\") URL.revokeObjectURL(url); } catch (_) {} }" })
    "file_read_text_async" => Some({ params: [TString, TAsyncStringCallback], ret: TAbortHandle, default_expr: None, js_impl: "(name, on_ok, on_err) => rt.readFileText(name, on_ok, on_err)" })
    _ => None
  }
}

///|
/// Vetted v1 `idl/jenevelle.webidl` `@js` expressions for operations whose
/// JS-target IDL body differs from the per-instance Wasm-GC `rt.*` glue body.
/// Any `@js` body that is not an exact match for either `approved.js_impl` or
/// this vetted v1 IDL body is rejected fail-closed (`SWB2-002`, Astra H3).
fn lookup_approved_idl_js_expr(name : String) -> String? {
  match name {
    "set_timeout" => Some("(cb, ms) => (typeof setTimeout === \"function\") ? Number(setTimeout(cb, ms)) : 0")
    "clear_timeout" => Some("(id) => { if (id > 0 && typeof clearTimeout === \"function\") clearTimeout(id); }")
    "request_animation_frame" => Some("(cb) => (typeof requestAnimationFrame === \"function\") ? Number(requestAnimationFrame(cb)) : 0")
    "cancel_animation_frame" => Some("(id) => { if (id > 0 && typeof cancelAnimationFrame === \"function\") cancelAnimationFrame(id); }")
    "queue_microtask" => Some("(cb) => { if (typeof queueMicrotask === \"function\") queueMicrotask(cb); else Promise.resolve().then(cb); }")
    "web_lock_request" => Some("(name, on_ok, on_err) => globalThis.__selune_web_rt.lockRequest(name, on_ok, on_err)")
    "dom_head" => Some("() => globalThis.__selune_web_rt.alloc(typeof document !== \"undefined\" ? document.head : null)")
    "dom_body" => Some("() => globalThis.__selune_web_rt.alloc(typeof document !== \"undefined\" ? document.body : null)")
    "dom_get" => Some("(id) => globalThis.__selune_web_rt.alloc(typeof document !== \"undefined\" ? document.getElementById(id) : null)")
    "dom_create" => Some("(tag) => { try { return globalThis.__selune_web_rt.alloc(typeof document !== \"undefined\" ? document.createElement(tag) : null); } catch (_) { return 0; } }")
    "dom_create_text" => Some("(t) => { try { return globalThis.__selune_web_rt.alloc(typeof document !== \"undefined\" ? document.createTextNode(t) : null); } catch (_) { return 0; } }")
    "dom_release" => Some("(h) => globalThis.__selune_web_rt.release(h)")
    "el_set_text" => Some("(h, t) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e) return false; e.textContent = t; return true; } catch (_) { return false; } }")
    "el_get_text" => Some("(h) => { try { const e = globalThis.__selune_web_rt.get(h); return e && typeof e.textContent === \"string\" ? e.textContent : \"\"; } catch (_) { return \"\"; } }")
    "el_set_class" => Some("(h, c) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e) return false; e.className = c; return true; } catch (_) { return false; } }")
    "el_set_attr" => Some("(h, n, v) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e || typeof e.setAttribute !== \"function\") return false; e.setAttribute(n, v); return true; } catch (_) { return false; } }")
    "el_remove_attr" => Some("(h, n) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e || typeof e.removeAttribute !== \"function\") return false; e.removeAttribute(n); return true; } catch (_) { return false; } }")
    "el_get_attr" => Some("(h, n) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e || typeof e.getAttribute !== \"function\") return \"\"; const v = e.getAttribute(n); return v === null ? \"\" : \"F:\" + v; } catch (_) { return \"\"; } }")
    "el_set_prop_str" => Some("(h, n, v) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e) return false; e[n] = v; return true; } catch (_) { return false; } }")
    "el_get_prop_str" => Some("(h, n) => { try { const e = globalThis.__selune_web_rt.get(h); return e && e[n] != null ? String(e[n]) : \"\"; } catch (_) { return \"\"; } }")
    "el_set_prop_bool" => Some("(h, n, v) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e) return false; e[n] = v; return true; } catch (_) { return false; } }")
    "el_get_prop_bool" => Some("(h, n) => { try { const e = globalThis.__selune_web_rt.get(h); return !!(e && e[n]); } catch (_) { return false; } }")
    "el_append_child" => Some("(p, c) => { try { const rt = globalThis.__selune_web_rt; const pe = rt.get(p); const ce = rt.get(c); if (!pe || !ce || typeof pe.appendChild !== \"function\") return false; pe.appendChild(ce); return true; } catch (_) { return false; } }")
    "el_insert_before" => Some("(p, c, r) => { try { const rt = globalThis.__selune_web_rt; const pe = rt.get(p); const ce = rt.get(c); if (!pe || !ce || typeof pe.insertBefore !== \"function\") return false; const re = r > 0 ? rt.get(r) : null; if (r > 0 && !re) return false; pe.insertBefore(ce, re); return true; } catch (_) { return false; } }")
    "el_remove_child" => Some("(p, c) => { try { const rt = globalThis.__selune_web_rt; const pe = rt.get(p); const ce = rt.get(c); if (!pe || !ce || typeof pe.removeChild !== \"function\") return false; pe.removeChild(ce); return true; } catch (_) { return false; } }")
    "el_parent" => Some("(h) => { const rt = globalThis.__selune_web_rt; const e = rt.get(h); return rt.allocTemp(e ? e.parentElement : null); }")
    "el_child_count" => Some("(h) => { const e = globalThis.__selune_web_rt.get(h); return e && e.childNodes ? e.childNodes.length : 0; }")
    "el_child_at" => Some("(h, i) => { const rt = globalThis.__selune_web_rt; const e = rt.get(h); return (e && e.childNodes && i >= 0 && i < e.childNodes.length) ? rt.alloc(e.childNodes[i]) : 0; }")
    "el_node_type" => Some("(h) => { const e = globalThis.__selune_web_rt.get(h); return e && typeof e.nodeType === \"number\" ? e.nodeType : 0; }")
    "el_tag_name" => Some("(h) => { const e = globalThis.__selune_web_rt.get(h); return e && typeof e.tagName === \"string\" ? e.tagName.toLowerCase() : \"\"; }")
    "el_is_connected" => Some("(h) => { const e = globalThis.__selune_web_rt.get(h); return !!(e && e.isConnected); }")
    "el_matches_doc_id" => Some("(h, id) => { const e = globalThis.__selune_web_rt.get(h); return !!(e && e.isConnected && typeof document !== \"undefined\" && document.getElementById(id) === e); }")
    "el_attr_names_json" => Some("(h) => { const e = globalThis.__selune_web_rt.get(h); if (!e || !e.attributes) return \"[]\"; const a = []; for (let i = 0; i < e.attributes.length; i++) a.push(e.attributes[i].name); return JSON.stringify(a); }")
    "el_same" => Some("(a, b) => globalThis.__selune_web_rt.same(a, b)")
    "el_canonical" => Some("(h) => globalThis.__selune_web_rt.canonical(h)")
    "el_remove" => Some("(h) => { try { const e = globalThis.__selune_web_rt.get(h); if (e && e.parentNode && typeof e.parentNode.removeChild === \"function\") e.parentNode.removeChild(e); } catch (_) {} }")
    "el_click" => Some("(h) => { try { const e = globalThis.__selune_web_rt.get(h); if (e && typeof e.click === \"function\") e.click(); } catch (_) {} }")
    "el_focus" => Some("(h) => { try { const e = globalThis.__selune_web_rt.get(h); if (e && typeof e.focus === \"function\") e.focus(); } catch (_) {} }")
    "el_blur" => Some("(h) => { try { const e = globalThis.__selune_web_rt.get(h); if (e && typeof e.blur === \"function\") e.blur(); } catch (_) {} }")
    "el_set_selection" => Some("(h, s, e2, b) => { const el = globalThis.__selune_web_rt.get(h); try { if (!el || typeof el.setSelectionRange !== \"function\") return false; el.setSelectionRange(s, e2, b ? \"backward\" : \"forward\"); return true; } catch (_) { return false; } }")
    "el_set_selection_dir" => Some("(h, s, e2, d) => { const el = globalThis.__selune_web_rt.get(h); try { if (!el || typeof el.setSelectionRange !== \"function\") return false; el.setSelectionRange(s, e2, d); return true; } catch (_) { return false; } }")
    "el_get_selection_start" => Some("(h) => { const el = globalThis.__selune_web_rt.get(h); try { return el && typeof el.selectionStart === \"number\" ? el.selectionStart : -1; } catch (_) { return -1; } }")
    "el_get_selection_end" => Some("(h) => { const el = globalThis.__selune_web_rt.get(h); try { return el && typeof el.selectionEnd === \"number\" ? el.selectionEnd : -1; } catch (_) { return -1; } }")
    "el_get_selection_direction" => Some("(h) => { const el = globalThis.__selune_web_rt.get(h); try { return el && typeof el.selectionDirection === \"string\" ? el.selectionDirection : \"forward\"; } catch (_) { return \"forward\"; } }")
    "el_scroll_into_view" => Some("(h, sm) => { try { const e = globalThis.__selune_web_rt.get(h); if (e && typeof e.scrollIntoView === \"function\") e.scrollIntoView({ behavior: sm ? \"smooth\" : \"instant\", block: \"nearest\" }); } catch (_) {} }")
    "el_measure_rect_json" => Some("(h) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e || typeof e.getBoundingClientRect !== \"function\") return \"\"; const r = e.getBoundingClientRect(); return JSON.stringify({ x: r.x, y: r.y, width: r.width, height: r.height, top: r.top, left: r.left, right: r.right, bottom: r.bottom }); } catch (_) { return \"\"; } }")
    "el_show_modal" => Some("(h) => { const e = globalThis.__selune_web_rt.get(h); try { if (!e || typeof e.showModal !== \"function\") return false; e.showModal(); return true; } catch (_) { return false; } }")
    "el_close_dialog" => Some("(h) => { const e = globalThis.__selune_web_rt.get(h); try { if (e && typeof e.close === \"function\") e.close(); } catch (_) {} }")
    "el_show_popover" => Some("(h) => { const e = globalThis.__selune_web_rt.get(h); try { if (!e || typeof e.showPopover !== \"function\") return false; e.showPopover(); return true; } catch (_) { return false; } }")
    "el_hide_popover" => Some("(h) => { const e = globalThis.__selune_web_rt.get(h); try { if (e && typeof e.hidePopover === \"function\") e.hidePopover(); } catch (_) {} }")
    "doc_active_element" => Some("() => globalThis.__selune_web_rt.allocTemp(typeof document !== \"undefined\" ? document.activeElement : null)")
    "canvas_create" => Some("(w, h) => { if (typeof document === \"undefined\") return 0; const c = document.createElement(\"canvas\"); c.width = w; c.height = h; return globalThis.__selune_web_rt.alloc(c); }")
    "canvas_resize" => Some("(h, w, ht) => { const e = globalThis.__selune_web_rt.get(h); if (!e) return false; e.width = w; e.height = ht; return true; }")
    "el_add_event_listener" => Some("(h, t, cap, pas, cb) => globalThis.__selune_web_rt.addListener(h, t, cap, pas, cb)")
    "doc_add_event_listener" => Some("(t, cap, pas, cb) => globalThis.__selune_web_rt.addDocListener(t, cap, pas, cb)")
    "el_remove_event_listener" => Some("(id) => globalThis.__selune_web_rt.rmListener(id)")
    "window_on_popstate" => Some("(cb) => globalThis.__selune_web_rt.addPopstate(cb)")
    "window_on_storage" => Some("(cb) => globalThis.__selune_web_rt.addStorage(cb)")
    "window_remove_listener" => Some("(id) => globalThis.__selune_web_rt.rmListener(id)")
    "media_query_subscribe" => Some("(q, cb) => globalThis.__selune_web_rt.addMedia(q, cb)")
    "media_query_unsubscribe" => Some("(id) => globalThis.__selune_web_rt.rmListener(id)")
    "audio_context_create" => Some("() => { try { const C = typeof window !== \"undefined\" ? (window.AudioContext || window.webkitAudioContext) : null; return typeof C === \"function\" ? globalThis.__selune_web_rt.allocTemp(new C()) : 0; } catch (_) { return 0; } }")
    "audio_context_state" => Some("(h) => { const c = globalThis.__selune_web_rt.get(h); return c && typeof c.state === \"string\" ? c.state : \"\"; }")
    "audio_context_current_time" => Some("(h) => { const c = globalThis.__selune_web_rt.get(h); return c && typeof c.currentTime === \"number\" ? c.currentTime : 0; }")
    "audio_context_destination" => Some("(h) => { const c = globalThis.__selune_web_rt.get(h); return c && c.destination ? globalThis.__selune_web_rt.allocTemp(c.destination) : 0; }")
    "audio_context_resume" => Some("(h, on_ok, on_err) => globalThis.__selune_web_rt.resumeAudio(h, on_ok, on_err)")
    "audio_context_create_oscillator" => Some("(h) => { try { const c = globalThis.__selune_web_rt.get(h); return c && typeof c.createOscillator === \"function\" ? globalThis.__selune_web_rt.allocTemp(c.createOscillator()) : 0; } catch (_) { return 0; } }")
    "audio_context_create_gain" => Some("(h) => { try { const c = globalThis.__selune_web_rt.get(h); return c && typeof c.createGain === \"function\" ? globalThis.__selune_web_rt.allocTemp(c.createGain()) : 0; } catch (_) { return 0; } }")
    "audio_context_create_stereo_panner" => Some("(h) => { try { const c = globalThis.__selune_web_rt.get(h); return c && typeof c.createStereoPanner === \"function\" ? globalThis.__selune_web_rt.allocTemp(c.createStereoPanner()) : 0; } catch (_) { return 0; } }")
    "oscillator_set_frequency" => Some("(h, f) => { try { const o = globalThis.__selune_web_rt.get(h); if (!o || !o.frequency) return false; o.frequency.value = f; return true; } catch (_) { return false; } }")
    "gain_set_value" => Some("(h, v) => { try { const g = globalThis.__selune_web_rt.get(h); if (!g || !g.gain) return false; g.gain.value = v; return true; } catch (_) { return false; } }")
    "stereo_panner_set_pan" => Some("(h, p) => { try { const n = globalThis.__selune_web_rt.get(h); if (!n || !n.pan) return false; n.pan.value = p; return true; } catch (_) { return false; } }")
    "oscillator_connect_gain" => Some("(a, b) => { try { const rt = globalThis.__selune_web_rt; const oa = rt.get(a); const db = rt.get(b); if (!oa || !db || typeof oa.connect !== \"function\") return false; oa.connect(db); return true; } catch (_) { return false; } }")
    "gain_connect_panner" => Some("(a, b) => { try { const rt = globalThis.__selune_web_rt; const ga = rt.get(a); const db = rt.get(b); if (!ga || !db || typeof ga.connect !== \"function\") return false; ga.connect(db); return true; } catch (_) { return false; } }")
    "gain_connect_destination" => Some("(a, b) => { try { const rt = globalThis.__selune_web_rt; const ga = rt.get(a); const db = rt.get(b); if (!ga || !db || typeof ga.connect !== \"function\") return false; ga.connect(db); return true; } catch (_) { return false; } }")
    "panner_connect_destination" => Some("(a, b) => { try { const rt = globalThis.__selune_web_rt; const pa = rt.get(a); const db = rt.get(b); if (!pa || !db || typeof pa.connect !== \"function\") return false; pa.connect(db); return true; } catch (_) { return false; } }")
    "oscillator_start" => Some("(h) => { try { const o = globalThis.__selune_web_rt.get(h); if (!o || typeof o.start !== \"function\") return false; o.start(); return true; } catch (_) { return false; } }")
    "oscillator_stop_at" => Some("(h, w) => { try { const o = globalThis.__selune_web_rt.get(h); if (!o || typeof o.stop !== \"function\") return false; o.stop(w); return true; } catch (_) { return false; } }")
    "audio_context_release" => Some("(h) => globalThis.__selune_web_rt.release(h)")
    "oscillator_release" => Some("(h) => globalThis.__selune_web_rt.release(h)")
    "gain_release" => Some("(h) => globalThis.__selune_web_rt.release(h)")
    "stereo_panner_release" => Some("(h) => globalThis.__selune_web_rt.release(h)")
    "audio_destination_release" => Some("(h) => globalThis.__selune_web_rt.release(h)")
    "file_read_text_async" => Some("(name, on_ok, on_err) => globalThis.__selune_web_rt.readFileText(name, on_ok, on_err)")
    _ => None
  }
}

///|
fn op_matches_approved_js(op : IdlOp, approved : ApprovedWasmGcOp) -> Bool {
  let trimmed = op.js_expr.trim().to_owned()
  if trimmed == approved.js_impl {
    return true
  }
  match lookup_approved_idl_js_expr(op.name) {
    Some(expected_idl_js) => trimmed == expected_idl_js
    None => false
  }
}

///|
fn contains_disallowed_js_sink(js_expr : String) -> Bool {
  js_expr.contains("eval(") ||
  js_expr.contains("new Function") ||
  js_expr.contains("Function(") ||
  js_expr.contains(".innerHTML") ||
  js_expr.contains(".outerHTML") ||
  js_expr.contains("insertAdjacentHTML") ||
  js_expr.contains("document.write")
}

///|
fn op_matches_approved_signature(op : IdlOp, approved : ApprovedWasmGcOp) -> Bool {
  if op.ret != approved.ret || op.params.length() != approved.params.length() {
    return false
  }
  for i = 0; i < op.params.length(); i = i + 1 {
    if op.params[i].ty != approved.params[i] {
      return false
    }
  }
  op.default_expr == approved.default_expr
}

///|
fn validate_wasm_gc_allowlist(manifest : IdlManifest) -> Result[Unit, IdlError] {
  for iface in manifest.interfaces {
    for op in iface.ops {
      match lookup_approved_wasm_gc_op(op.name) {
        None =>
          return Err({
            kind: UnsupportedConstruct,
            path: manifest.path,
            line: op.line,
            decl_name: op.name,
            message: "operation not in curated Wasm-GC bridge positive allowlist",
          })
        Some(approved) => {
          if !op_matches_approved_signature(op, approved) {
            return Err({
              kind: UnsupportedConstruct,
              path: manifest.path,
              line: op.line,
              decl_name: op.name,
              message: "operation signature or default does not match Wasm-GC bridge positive allowlist",
            })
          }
          if contains_disallowed_js_sink(op.js_expr) {
            return Err({
              kind: UnsupportedConstruct,
              path: manifest.path,
              line: op.line,
              decl_name: op.name,
              message: "disallowed dynamic code or unsafe HTML sink in @js expression",
            })
          }
          if !op_matches_approved_js(op, approved) {
            return Err({
              kind: UnsupportedConstruct,
              path: manifest.path,
              line: op.line,
              decl_name: op.name,
              message: "tampered @js body does not match Wasm-GC bridge positive allowlist",
            })
          }
        }
      }
    }
  }
  Ok(())
}

///|
fn handle_kind_expr(ty : IdlType) -> String {
  match ty {
    TDomEl | TDomElOpt => "DomElKind"
    TAudioContext | TAudioContextOpt => "AudioContextKind"
    TOscillatorNode | TOscillatorNodeOpt => "OscillatorNodeKind"
    TGainNode | TGainNodeOpt => "GainNodeKind"
    TStereoPannerNode | TStereoPannerNodeOpt => "StereoPannerNodeKind"
    TAudioDestinationNode | TAudioDestinationNodeOpt => "AudioDestinationNodeKind"
    _ => "DomElKind"
  }
}

///|
fn is_release_op(name : String) -> Bool {
  name == "dom_release" ||
  name == "audio_context_release" ||
  name == "oscillator_release" ||
  name == "gain_release" ||
  name == "stereo_panner_release" ||
  name == "audio_destination_release"
}

///|
fn is_borrowed_return_op(name : String) -> Bool {
  name == "el_parent" || name == "doc_active_element"
}

///|
fn is_listener_remove_op(name : String) -> Bool {
  name == "el_remove_event_listener" ||
  name == "window_remove_listener" ||
  name == "media_query_unsubscribe"
}

///|
fn raw_wasm_param_mbt_type(ty : IdlType) -> String {
  match ty {
    TBool => "Bool"
    TInt => "Int"
    TDouble => "Double"
    TString | TStringOpt => "Int"
    TDomEl
    | TDomElOpt
    | TAudioContext
    | TAudioContextOpt
    | TOscillatorNode
    | TOscillatorNodeOpt
    | TGainNode
    | TGainNodeOpt
    | TStereoPannerNode
    | TStereoPannerNodeOpt
    | TAudioDestinationNode
    | TAudioDestinationNodeOpt => "Int"
    TVoidCallback => "() -> Unit"
    TFrameCallback => "(Double) -> Unit"
    TEventCallback => "(Int) -> Bool"
    TTargetEventCallback => "(Int, Int) -> Bool"
    TStringCallback => "(Int) -> Unit"
    TBoolCallback => "(Bool) -> Unit"
    TStorageEventCallback => "(Int, Int) -> Unit"
    _ => "Int"
  }
}

///|
fn raw_wasm_ret_mbt_type(ty : IdlType) -> String {
  match ty {
    TBool => "Bool"
    TInt => "Int"
    TDouble => "Double"
    TString | TStringOpt => "Int"
    TDomEl
    | TDomElOpt
    | TAudioContext
    | TAudioContextOpt
    | TOscillatorNode
    | TOscillatorNodeOpt
    | TGainNode
    | TGainNodeOpt
    | TStereoPannerNode
    | TStereoPannerNodeOpt
    | TAudioDestinationNode
    | TAudioDestinationNodeOpt => "Int"
    TUnit => "Unit"
    TAbortHandle => "Int"
    _ => "Unit"
  }
}

///|
fn wasm_abi_type_name(ty : IdlType) -> String {
  match ty {
    TBool => "i32"
    TInt => "i32"
    TDouble => "f64"
    TString | TStringOpt => "i32"
    TDomEl
    | TDomElOpt
    | TAudioContext
    | TAudioContextOpt
    | TOscillatorNode
    | TOscillatorNodeOpt
    | TGainNode
    | TGainNodeOpt
    | TStereoPannerNode
    | TStereoPannerNodeOpt
    | TAudioDestinationNode
    | TAudioDestinationNodeOpt => "i32"
    TUnit => "void"
    TAbortHandle => "i32"
    TVoidCallback
    | TFrameCallback
    | TEventCallback
    | TTargetEventCallback
    | TStringCallback
    | TBoolCallback
    | TStorageEventCallback
    | TAsyncUnitCallback
    | TAsyncStringCallback => "externref"
  }
}

///|
fn op_wasm_signature(op : IdlOp) -> String {
  let buf = StringBuilder()
  buf.write_string("(i32")
  if op.ret == TAbortHandle {
    let cb_idx = op.params.length() - 1
    for i = 0; i < cb_idx; i = i + 1 {
      buf.write_string(", ")
      buf.write_string(wasm_abi_type_name(op.params[i].ty))
    }
    buf.write_string(", externref, externref) -> i32")
    return buf.to_string()
  }
  for p in op.params {
    buf.write_string(", ")
    buf.write_string(wasm_abi_type_name(p.ty))
  }
  buf.write_string(") -> ")
  buf.write_string(wasm_abi_type_name(op.ret))
  buf.to_string()
}

///|
fn op_uses_string(op : IdlOp) -> Bool {
  if op.ret == TString || op.ret == TStringOpt {
    return true
  }
  for p in op.params {
    match p.ty {
      TString
      | TStringOpt
      | TEventCallback
      | TTargetEventCallback
      | TStringCallback
      | TStorageEventCallback
      | TAsyncUnitCallback
      | TAsyncStringCallback => return true
      _ => ()
    }
  }
  false
}

///|
fn op_ownership_label(op : IdlOp) -> String {
  if is_release_op(op.name) {
    "release"
  } else if is_borrowed_return_op(op.name) {
    "borrowed"
  } else if is_opaque_handle_opt_type(op.ret) || is_opaque_handle_type(op.ret) {
    "retained"
  } else if op.ret == TAbortHandle {
    "cancelable-async"
  } else {
    let mut takes_handle = false
    for p in op.params {
      if is_opaque_handle_type(p.ty) || is_opaque_handle_opt_type(p.ty) {
        takes_handle = true
      }
    }
    if takes_handle {
      "borrowed-arg"
    } else {
      "instance-scoped"
    }
  }
}

///|
fn op_callback_semantics(op : IdlOp) -> String {
  if op.ret == TAbortHandle {
    return "async-cancelable"
  }
  for p in op.params {
    match p.ty {
      TEventCallback | TTargetEventCallback => return "sync-prevent-default"
      TVoidCallback
      | TFrameCallback
      | TStringCallback
      | TBoolCallback
      | TStorageEventCallback => return "sync"
      _ => ()
    }
  }
  "none"
}

///|
fn json_escape_str(s : String) -> String {
  let buf = StringBuilder()
  buf.write_char('"')
  let n = s.length()
  for i = 0; i < n; i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu == 0x22 {
      buf.write_string("\\\"")
    } else if cu == 0x5C {
      buf.write_string("\\\\")
    } else if cu == 0x0A {
      buf.write_string("\\n")
    } else if cu == 0x0D {
      buf.write_string("\\r")
    } else if cu == 0x09 {
      buf.write_string("\\t")
    } else {
      buf.write_char(cu.unsafe_to_char())
    }
  }
  buf.write_char('"')
  buf.to_string()
}

///|
fn sort_abi_entries(entries : Array[WasmAbiImportEntry]) -> Unit {
  let n = entries.length()
  for i = 1; i < n; i = i + 1 {
    let key = entries[i]
    let mut j = i - 1
    while j >= 0 {
      let cur = entries[j]
      let cmp_mod = lexical_compare(cur.module_name, key.module_name)
      let gt = if cmp_mod != 0 {
        cmp_mod > 0
      } else {
        lexical_compare(cur.field_name, key.field_name) > 0
      }
      if gt {
        entries[j + 1] = cur
        j -= 1
      } else {
        break
      }
    }
    entries[j + 1] = key
  }
}

///|
fn collect_abi_entries(manifest : IdlManifest) -> Array[WasmAbiImportEntry] {
  let entries : Array[WasmAbiImportEntry] = [
    {
      module_name: "moonbit:ffi",
      field_name: "make_closure",
      iface_name: "CompilerRuntime",
      wasm_signature: "(funcref, anyref) -> externref",
      string_mode: "none",
      ownership: "compiler-managed",
      callback_semantics: "closure-bind",
    },
    {
      module_name: wasm_gc_abi_module,
      field_name: "bridge_handshake",
      iface_name: "SeluneBridgeLifecycle",
      wasm_signature: "(i32, i32) -> i32",
      string_mode: "none",
      ownership: "instance-scoped",
      callback_semantics: "none",
    },
    {
      module_name: wasm_gc_abi_module,
      field_name: "bridge_dispose",
      iface_name: "SeluneBridgeLifecycle",
      wasm_signature: "(i32) -> void",
      string_mode: "none",
      ownership: "instance-scoped",
      callback_semantics: "none",
    },
    {
      module_name: wasm_gc_abi_module,
      field_name: "handle_release",
      iface_name: "SeluneBridgeLifecycle",
      wasm_signature: "(i32, i32) -> void",
      string_mode: "none",
      ownership: "release",
      callback_semantics: "none",
    },
    {
      module_name: wasm_gc_abi_module,
      field_name: "handle_retain",
      iface_name: "SeluneBridgeLifecycle",
      wasm_signature: "(i32, i32) -> i32",
      string_mode: "none",
      ownership: "retain",
      callback_semantics: "none",
    },
    {
      module_name: wasm_gc_abi_module,
      field_name: "cancel_async",
      iface_name: "SeluneBridgeLifecycle",
      wasm_signature: "(i32, i32) -> void",
      string_mode: "none",
      ownership: "cancelable-async",
      callback_semantics: "async-cancelable",
    },
    {
      module_name: wasm_gc_abi_module,
      field_name: "str_drop",
      iface_name: "SeluneBridgeStrings",
      wasm_signature: "(i32, i32) -> void",
      string_mode: "transfer-id",
      ownership: "release",
      callback_semantics: "none",
    },
    {
      module_name: wasm_gc_abi_module,
      field_name: "str_intern_js",
      iface_name: "SeluneBridgeStrings",
      wasm_signature: "(i32, externref) -> i32",
      string_mode: "js-builtin",
      ownership: "transfer-scoped",
      callback_semantics: "none",
    },
    {
      module_name: wasm_gc_abi_module,
      field_name: "str_take_js",
      iface_name: "SeluneBridgeStrings",
      wasm_signature: "(i32, i32) -> externref",
      string_mode: "js-builtin",
      ownership: "transfer-scoped",
      callback_semantics: "none",
    },
    {
      module_name: wasm_gc_abi_module,
      field_name: "str_buf_begin_write",
      iface_name: "SeluneBridgeStrings",
      wasm_signature: "(i32, i32) -> i32",
      string_mode: "chunked-utf16",
      ownership: "transfer-scoped",
      callback_semantics: "none",
    },
    {
      module_name: wasm_gc_abi_module,
      field_name: "str_buf_write_pack2",
      iface_name: "SeluneBridgeStrings",
      wasm_signature: "(i32, i32, i32, i32, i32) -> i32",
      string_mode: "chunked-utf16",
      ownership: "transfer-scoped",
      callback_semantics: "none",
    },
    {
      module_name: wasm_gc_abi_module,
      field_name: "str_buf_finish_write",
      iface_name: "SeluneBridgeStrings",
      wasm_signature: "(i32, i32) -> i32",
      string_mode: "chunked-utf16",
      ownership: "transfer-scoped",
      callback_semantics: "none",
    },
    {
      module_name: wasm_gc_abi_module,
      field_name: "str_buf_abort_write",
      iface_name: "SeluneBridgeStrings",
      wasm_signature: "(i32, i32) -> void",
      string_mode: "chunked-utf16",
      ownership: "release",
      callback_semantics: "none",
    },
    {
      module_name: wasm_gc_abi_module,
      field_name: "str_buf_begin_read",
      iface_name: "SeluneBridgeStrings",
      wasm_signature: "(i32, i32) -> i32",
      string_mode: "chunked-utf16",
      ownership: "transfer-scoped",
      callback_semantics: "none",
    },
    {
      module_name: wasm_gc_abi_module,
      field_name: "str_buf_read_len",
      iface_name: "SeluneBridgeStrings",
      wasm_signature: "(i32, i32) -> i32",
      string_mode: "chunked-utf16",
      ownership: "transfer-scoped",
      callback_semantics: "none",
    },
    {
      module_name: wasm_gc_abi_module,
      field_name: "str_buf_read_pack2",
      iface_name: "SeluneBridgeStrings",
      wasm_signature: "(i32, i32, i32) -> i32",
      string_mode: "chunked-utf16",
      ownership: "transfer-scoped",
      callback_semantics: "none",
    },
    {
      module_name: wasm_gc_abi_module,
      field_name: "str_buf_finish_read",
      iface_name: "SeluneBridgeStrings",
      wasm_signature: "(i32, i32) -> void",
      string_mode: "chunked-utf16",
      ownership: "release",
      callback_semantics: "none",
    },
  ]
  for iface in manifest.interfaces {
    for op in iface.ops {
      entries.push({
        module_name: wasm_gc_abi_module,
        field_name: op.name,
        iface_name: iface.name,
        wasm_signature: op_wasm_signature(op),
        string_mode: if op_uses_string(op) { "transfer-id" } else { "none" },
        ownership: op_ownership_label(op),
        callback_semantics: op_callback_semantics(op),
      })
    }
  }
  sort_abi_entries(entries)
  entries
}

///|
let abi_sha256_k : FixedArray[UInt] = [
  0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U, 0x3956c25bU, 0x59f111f1U,
  0x923f82a4U, 0xab1c5ed5U, 0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U,
  0x72be5d74U, 0x80deb1feU, 0x9bdc06a7U, 0xc19bf174U, 0xe49b69c1U, 0xefbe4786U,
  0x0fc19dc6U, 0x240ca1ccU, 0x2de92c6fU, 0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU,
  0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U, 0xc6e00bf3U, 0xd5a79147U,
  0x06ca6351U, 0x14292967U, 0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU, 0x53380d13U,
  0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U, 0xa2bfe8a1U, 0xa81a664bU,
  0xc24b8b70U, 0xc76c51a3U, 0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U,
  0x19a4c116U, 0x1e376c08U, 0x2748774cU, 0x34b0bcb5U, 0x391c0cb3U, 0x4ed8aa4aU,
  0x5b9cca4fU, 0x682e6ff3U, 0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U,
  0x90befffaU, 0xa4506cebU, 0xbef9a3f7U, 0xc67178f2U,
]

///|
let abi_sha256_hex_digits : Array[String] = [
  "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "a", "b", "c", "d", "e", "f",
]

///|
fn abi_rotr32(x : UInt, n : Int) -> UInt {
  (x >> n) | (x << (32 - n))
}

///|
fn abi_sha256_compress(
  state : FixedArray[UInt],
  w : FixedArray[UInt],
  block : FixedArray[Byte],
  offset : Int,
) -> Unit {
  for i = 0; i < 16; i = i + 1 {
    let j = offset + i * 4
    let b0 = (block[j].to_int() & 0xFF).reinterpret_as_uint()
    let b1 = (block[j + 1].to_int() & 0xFF).reinterpret_as_uint()
    let b2 = (block[j + 2].to_int() & 0xFF).reinterpret_as_uint()
    let b3 = (block[j + 3].to_int() & 0xFF).reinterpret_as_uint()
    w[i] = (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
  }
  for i = 16; i < 64; i = i + 1 {
    let w15 = w[i - 15]
    let w2 = w[i - 2]
    let s0 = abi_rotr32(w15, 7) ^ abi_rotr32(w15, 18) ^ (w15 >> 3)
    let s1 = abi_rotr32(w2, 17) ^ abi_rotr32(w2, 19) ^ (w2 >> 10)
    w[i] = w[i - 16] + s0 + w[i - 7] + s1
  }
  let mut a = state[0]
  let mut b = state[1]
  let mut c = state[2]
  let mut d = state[3]
  let mut e = state[4]
  let mut f = state[5]
  let mut g = state[6]
  let mut h = state[7]
  for i = 0; i < 64; i = i + 1 {
    let s1 = abi_rotr32(e, 6) ^ abi_rotr32(e, 11) ^ abi_rotr32(e, 25)
    let ch = (e & f) ^ (e.lnot() & g)
    let temp1 = h + s1 + ch + abi_sha256_k[i] + w[i]
    let s0 = abi_rotr32(a, 2) ^ abi_rotr32(a, 13) ^ abi_rotr32(a, 22)
    let maj = (a & b) ^ (a & c) ^ (b & c)
    let temp2 = s0 + maj
    h = g
    g = f
    f = e
    e = d + temp1
    d = c
    c = b
    b = a
    a = temp1 + temp2
  }
  state[0] = state[0] + a
  state[1] = state[1] + b
  state[2] = state[2] + c
  state[3] = state[3] + d
  state[4] = state[4] + e
  state[5] = state[5] + f
  state[6] = state[6] + g
  state[7] = state[7] + h
}

///|
fn abi_string_to_utf8_array(s : String) -> FixedArray[Byte] {
  let len = s.length()
  let out : Array[Byte] = []
  let mut i = 0
  while i < len {
    let cu = s.code_unit_at(i).to_int()
    if cu < 0x80 {
      out.push(cu.to_byte())
      i += 1
    } else if cu < 0x800 {
      out.push((0xC0 | (cu >> 6)).to_byte())
      out.push((0x80 | (cu & 0x3F)).to_byte())
      i += 1
    } else if cu >= 0xD800 && cu <= 0xDBFF && i + 1 < len {
      let lo = s.code_unit_at(i + 1).to_int()
      if lo >= 0xDC00 && lo <= 0xDFFF {
        let cp = 0x10000 + ((cu - 0xD800) << 10) + (lo - 0xDC00)
        out.push((0xF0 | (cp >> 18)).to_byte())
        out.push((0x80 | ((cp >> 12) & 0x3F)).to_byte())
        out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
        out.push((0x80 | (cp & 0x3F)).to_byte())
        i += 2
      } else {
        out.push((0xE0 | (cu >> 12)).to_byte())
        out.push((0x80 | ((cu >> 6) & 0x3F)).to_byte())
        out.push((0x80 | (cu & 0x3F)).to_byte())
        i += 1
      }
    } else {
      out.push((0xE0 | (cu >> 12)).to_byte())
      out.push((0x80 | ((cu >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cu & 0x3F)).to_byte())
      i += 1
    }
  }
  let arr : FixedArray[Byte] = FixedArray::make(out.length(), b'\x00')
  for k = 0; k < out.length(); k = k + 1 {
    arr[k] = out[k]
  }
  arr
}

///|
/// Computes the FIPS 180-4 SHA-256 digest of a UTF-8 string as 64 lowercase hex characters.
fn abi_sha256_hex(input : String) -> String {
  let data = abi_string_to_utf8_array(input)
  let total_len = data.length()
  let state : FixedArray[UInt] = [
    0x6a09e667U, 0xbb67ae85U, 0x3c6ef372U, 0xa54ff53aU, 0x510e527fU, 0x9b05688cU,
    0x1f83d9abU, 0x5be0cd19U,
  ]
  let w : FixedArray[UInt] = FixedArray::make(64, 0U)
  let mut pos = 0
  while pos + 64 <= total_len {
    abi_sha256_compress(state, w, data, pos)
    pos += 64
  }
  let rem = total_len - pos
  let pad_len = if rem < 56 { 64 } else { 128 }
  let tail : FixedArray[Byte] = FixedArray::make(pad_len, b'\x00')
  for i = 0; i < rem; i = i + 1 {
    tail[i] = data[pos + i]
  }
  tail[rem] = b'\x80'
  let bit_len : UInt64 = total_len.to_int64().reinterpret_as_uint64() << 3
  let len_off = pad_len - 8
  tail[len_off] = ((bit_len >> 56) & 0xFFUL).to_int().to_byte()
  tail[len_off + 1] = ((bit_len >> 48) & 0xFFUL).to_int().to_byte()
  tail[len_off + 2] = ((bit_len >> 40) & 0xFFUL).to_int().to_byte()
  tail[len_off + 3] = ((bit_len >> 32) & 0xFFUL).to_int().to_byte()
  tail[len_off + 4] = ((bit_len >> 24) & 0xFFUL).to_int().to_byte()
  tail[len_off + 5] = ((bit_len >> 16) & 0xFFUL).to_int().to_byte()
  tail[len_off + 6] = ((bit_len >> 8) & 0xFFUL).to_int().to_byte()
  tail[len_off + 7] = (bit_len & 0xFFUL).to_int().to_byte()
  abi_sha256_compress(state, w, tail, 0)
  if pad_len == 128 {
    abi_sha256_compress(state, w, tail, 64)
  }
  let out = StringBuilder(capacity=64)
  for i = 0; i < 8; i = i + 1 {
    let word = state[i]
    let mut shift = 28
    while shift >= 0 {
      let nib = ((word >> shift) & 0xFU).reinterpret_as_int()
      out.write_string(abi_sha256_hex_digits[nib])
      shift -= 4
    }
  }
  out.to_string()
}

///|
/// Builds the canonical deterministic preimage for the ABI import-table SHA-256 digest.
fn canonical_abi_manifest_payload(entries : Array[WasmAbiImportEntry]) -> String {
  let buf = StringBuilder()
  buf.write_string(wasm_gc_abi_version_string)
  buf.write_char('\n')
  for e in entries {
    buf.write_string(e.module_name)
    buf.write_char('\t')
    buf.write_string(e.field_name)
    buf.write_char('\t')
    buf.write_string(e.iface_name)
    buf.write_char('\t')
    buf.write_string(e.wasm_signature)
    buf.write_char('\t')
    buf.write_string(e.string_mode)
    buf.write_char('\t')
    buf.write_string(e.ownership)
    buf.write_char('\t')
    buf.write_string(e.callback_semantics)
    buf.write_char('\n')
  }
  buf.to_string()
}

///|
/// Computes the canonical SHA-256 digest of the sorted Wasm-GC import table (`SWB2-002`).
pub fn compute_abi_manifest_digest(manifest : IdlManifest) -> String {
  abi_sha256_hex(canonical_abi_manifest_payload(collect_abi_entries(manifest)))
}

///|
fn emit_abi_manifest_json(manifest : IdlManifest) -> String {
  let entries = collect_abi_entries(manifest)
  let digest = abi_sha256_hex(canonical_abi_manifest_payload(entries))
  let buf = StringBuilder()
  buf.write_string("{\n")
  buf.write_string("  \"module\": " + json_escape_str(wasm_gc_abi_module) + ",\n")
  buf.write_string("  \"abiVersion\": " + wasm_gc_abi_version.to_string() + ",\n")
  buf.write_string(
    "  \"abiVersionString\": " + json_escape_str(wasm_gc_abi_version_string) + ",\n",
  )
  buf.write_string("  \"abiDigestAlgorithm\": \"sha256\",\n")
  buf.write_string("  \"abiDigestSha256\": " + json_escape_str(digest) + ",\n")
  buf.write_string("  \"stringModes\": [\"js-string-builtins\", \"chunked-utf16\"],\n")
  buf.write_string("  \"importedStringConstantsNamespace\": \"_\",\n")
  buf.write_string(
    "  \"cspPolicy\": \"script-src 'self' 'wasm-unsafe-eval'\",\n",
  )
  buf.write_string("  \"maxGlueBrotliBytes\": 16384,\n")
  buf.write_string("  \"imports\": [\n")
  for i = 0; i < entries.length(); i = i + 1 {
    let e = entries[i]
    buf.write_string("    {\n")
    buf.write_string("      \"module\": " + json_escape_str(e.module_name) + ",\n")
    buf.write_string("      \"field\": " + json_escape_str(e.field_name) + ",\n")
    buf.write_string("      \"interface\": " + json_escape_str(e.iface_name) + ",\n")
    buf.write_string(
      "      \"wasmSignature\": " + json_escape_str(e.wasm_signature) + ",\n",
    )
    buf.write_string("      \"stringMode\": " + json_escape_str(e.string_mode) + ",\n")
    buf.write_string("      \"ownership\": " + json_escape_str(e.ownership) + ",\n")
    buf.write_string(
      "      \"callbackSemantics\": " + json_escape_str(e.callback_semantics) + "\n",
    )
    if i + 1 < entries.length() {
      buf.write_string("    },\n")
    } else {
      buf.write_string("    }\n")
    }
  }
  buf.write_string("  ]\n")
  buf.write_string("}\n")
  buf.to_string()
}

///|
fn emit_wasm_gc_mbt_prelude(buf : StringBuilder) -> Unit {
  buf.write_string(
    "///|\n" +
    "/// GENERATED FILE — DO NOT EDIT BY HAND.\n" +
    "/// Source: `libs/jenevelle/idl/jenevelle.webidl`\n" +
    "/// Generator: `libs/jenevelle/codegen` (`SWB2-001`, `SWB2-002`, `SWB2-003`).\n" +
    "/// Target: `wasm-gc` only. Exposes exact v1 public `.mbti` parity, defaults to\n" +
    "/// headless unsupported mode until explicit `bootstrap_wasm_gc_bridge(...)`, and\n" +
    "/// contains ZERO `String`-typed raw `extern \"wasm\"` imports.\n\n",
  )
  emit_opaque_handle_decls(buf)
  buf.write_string(
    "\n///|\n" +
    "fn decode_tagged_opt(raw : String) -> String? {\n" +
    "  match raw.strip_prefix(\"F:\") {\n" +
    "    Some(view) => Some(view.to_owned())\n" +
    "    None => None\n" +
    "  }\n" +
    "}\n\n" +
    "///|\n" +
    "fn decode_target_error(code : Int, msg : String) -> TargetError {\n" +
    "  if code == 0 {\n" +
    "    UnsupportedTarget(msg)\n" +
    "  } else if code == 1 {\n" +
    "    Aborted(msg)\n" +
    "  } else {\n" +
    "    HostError(msg)\n" +
    "  }\n" +
    "}\n\n" +
    "///|\n" +
    "fn wasm_decode_str_or(\n" +
    "  bridge : WasmBridgeInstance,\n" +
    "  sid : Int,\n" +
    "  fallback : String,\n" +
    ") -> String {\n" +
    "  match bridge.decode_string(sid) {\n" +
    "    Ok(s) => s\n" +
    "    Err(_) => fallback\n" +
    "  }\n" +
    "}\n",
  )
}

///|
fn emit_wasm_gc_mbt_op(buf : StringBuilder, op : IdlOp) -> Unit {
  let pub_params : Array[(String, String)] = []
  for p in op.params {
    pub_params.push((p.name, pub_type_str(p.ty)))
  }
  buf.write_string("\n///|\n")
  write_fn_header(
    buf,
    "pub fn " + op.name,
    pub_params,
    pub_type_str(op.ret),
    " {\n",
  )
  // Category 1: async AbortHandle ops
  if op.ret == TAbortHandle {
    let cb_idx = op.params.length() - 1
    let cb_param = op.params[cb_idx]
    let is_str_cb = cb_param.ty == TAsyncStringCallback
    buf.write_string("  let bridge = match active_wasm_gc_bridge() {\n")
    buf.write_string("    Some(inst) =>\n")
    buf.write_string("      if inst.is_disposed() {\n")
    for i = 0; i < cb_idx; i = i + 1 {
      buf.write_string("        ignore(" + op.params[i].name + ")\n")
    }
    buf.write_string("        " + cb_param.name + "(Err(Aborted(\"disposed\")))\n")
    buf.write_string("        return AbortHandle::noop()\n")
    buf.write_string("      } else {\n")
    buf.write_string("        inst\n")
    buf.write_string("      }\n")
    buf.write_string("    None => {\n")
    for i = 0; i < cb_idx; i = i + 1 {
      buf.write_string("      ignore(" + op.params[i].name + ")\n")
    }
    buf.write_string(
      "      " + cb_param.name + "(Err(UnsupportedTarget(\"" + op.name + "\")))\n",
    )
    buf.write_string("      return AbortHandle::noop()\n")
    buf.write_string("    }\n")
    buf.write_string("  }\n")
    let call_args : Array[String] = ["bridge.host_instance_id()"]
    let encoded_sids : Array[String] = []
    for i = 0; i < cb_idx; i = i + 1 {
      let p = op.params[i]
      if is_opaque_handle_type(p.ty) {
        let v = p.name + "_href"
        buf.write_string(
          "  let " + v + " = bridge.resolve_public_handle(" + p.name + ".handle, " +
          handle_kind_expr(p.ty) + ")\n",
        )
        buf.write_string("  if " + v + " <= 0 {\n")
        for s in encoded_sids {
          buf.write_string("    bridge.drop_string(" + s + ")\n")
        }
        buf.write_string(
          "    " + cb_param.name + "(Err(HostError(\"invalid handle\")))\n",
        )
        buf.write_string("    return AbortHandle::noop()\n")
        buf.write_string("  }\n")
        call_args.push(v)
      } else if p.ty == TString {
        let v = p.name + "_sid"
        buf.write_string("  let " + v + " = match bridge.encode_string(" + p.name + ") {\n")
        buf.write_string("    Ok(sid) => sid\n")
        buf.write_string("    Err(err) => {\n")
        for s in encoded_sids {
          buf.write_string("      bridge.drop_string(" + s + ")\n")
        }
        buf.write_string(
          "      " + cb_param.name + "(Err(HostError(err.format())))\n",
        )
        buf.write_string("      return AbortHandle::noop()\n")
        buf.write_string("    }\n")
        buf.write_string("  }\n")
        encoded_sids.push(v)
        call_args.push(v)
      } else {
        call_args.push(p.name)
      }
    }
    buf.write_string("  let op_id = bridge.register_async_op()\n")
    buf.write_string("  if op_id <= 0 {\n")
    for s in encoded_sids {
      buf.write_string("    bridge.drop_string(" + s + ")\n")
    }
    buf.write_string("    " + cb_param.name + "(Err(Aborted(\"disposed\")))\n")
    buf.write_string("    return AbortHandle::noop()\n")
    buf.write_string("  }\n")
    buf.write_string("  let host_cid = (bridge.transport()." + op.name + ")(\n")
    for a in call_args {
      buf.write_string("    " + a + ",\n")
    }
    if is_str_cb {
      buf.write_string("    fn(val_sid) {\n")
      buf.write_string("      let val = wasm_decode_str_or(bridge, val_sid, \"\")\n")
      buf.write_string("      if bridge.complete_async_op(op_id) {\n")
      buf.write_string("        " + cb_param.name + "(Ok(val))\n")
      buf.write_string("      }\n")
      buf.write_string("    },\n")
    } else {
      buf.write_string("    fn() {\n")
      buf.write_string("      if bridge.complete_async_op(op_id) {\n")
      buf.write_string("        " + cb_param.name + "(Ok(()))\n")
      buf.write_string("      }\n")
      buf.write_string("    },\n")
    }
    buf.write_string("    fn(code, msg_sid) {\n")
    buf.write_string("      let msg = wasm_decode_str_or(bridge, msg_sid, \"async_error\")\n")
    buf.write_string("      if bridge.complete_async_op(op_id) {\n")
    buf.write_string(
      "        " + cb_param.name + "(Err(decode_target_error(code, msg)))\n",
    )
    buf.write_string("      }\n")
    buf.write_string("    },\n")
    buf.write_string("  )\n")
    buf.write_string("  bridge.bind_async_host_id(op_id, host_cid)\n")
    buf.write_string("  AbortHandle::new(fn() { bridge.cancel_async_op(op_id) })\n")
    buf.write_string("}\n")
    return
  }

  // Headless guard for all non-AbortHandle ops
  buf.write_string("  let bridge = match active_wasm_gc_bridge() {\n")
  buf.write_string("    Some(inst) =>\n")
  buf.write_string("      if inst.is_disposed() {\n")
  for p in op.params {
    buf.write_string("        ignore(" + p.name + ")\n")
  }
  if op.ret != TUnit {
    buf.write_string("        return " + default_ret_expr(op) + "\n")
  } else {
    buf.write_string("        return\n")
  }
  buf.write_string("      } else {\n")
  buf.write_string("        inst\n")
  buf.write_string("      }\n")
  buf.write_string("    None => {\n")
  for p in op.params {
    buf.write_string("      ignore(" + p.name + ")\n")
  }
  if op.ret != TUnit {
    buf.write_string("      return " + default_ret_expr(op) + "\n")
  } else {
    buf.write_string("      return\n")
  }
  buf.write_string("    }\n")
  buf.write_string("  }\n")

  // Category 2: opaque handle release ops
  if is_release_op(op.name) && op.params.length() == 1 {
    let p = op.params[0]
    buf.write_string(
      "  bridge.release_public_handle(" + p.name + ".handle, " + handle_kind_expr(p.ty) +
      ")\n}\n",
    )
    return
  }

  // Category 3: listener removal ops
  if is_listener_remove_op(op.name) && op.params.length() == 1 {
    let p = op.params[0]
    buf.write_string("  bridge.remove_listener(" + p.name + ")\n}\n")
    return
  }

  // Category 4: el_canonical special mapping
  if op.name == "el_canonical" && op.params.length() == 1 {
    let p = op.params[0]
    buf.write_string(
      "  let href = bridge.resolve_public_handle(" + p.name + ".handle, DomElKind)\n",
    )
    buf.write_string("  if href <= 0 {\n")
    buf.write_string("    return dom_el_from_handle(0)\n")
    buf.write_string("  }\n")
    buf.write_string(
      "  let canon = (bridge.transport().el_canonical)(bridge.host_instance_id(), href)\n",
    )
    buf.write_string("  dom_el_from_handle(bridge.public_handle_for_canonical(canon))\n}\n")
    return
  }

  // Category 5: listener registration ops
  if op.name == "el_add_event_listener" {
    buf.write_string(
      "  let el_href = bridge.resolve_public_handle(el.handle, DomElKind)\n",
    )
    buf.write_string("  if el_href <= 0 {\n    return 0\n  }\n")
    buf.write_string("  let ev_sid = match bridge.encode_string(event_type) {\n")
    buf.write_string("    Ok(sid) => sid\n    Err(_) => return 0\n  }\n")
    buf.write_string("  let lid = bridge.register_listener(0)\n")
    buf.write_string(
      "  if lid <= 0 {\n    bridge.drop_string(ev_sid)\n    return 0\n  }\n",
    )
    buf.write_string(
      "  let hlid = (bridge.transport().el_add_event_listener)(\n" +
      "    bridge.host_instance_id(),\n" +
      "    el_href,\n" +
      "    ev_sid,\n" +
      "    capture,\n" +
      "    passive,\n" +
      "    fn(raw_sid) {\n" +
      "      if !bridge.is_listener_active(lid) {\n" +
      "        bridge.drop_string(raw_sid)\n" +
      "        false\n" +
      "      } else {\n" +
      "        let raw = wasm_decode_str_or(bridge, raw_sid, \"{}\")\n" +
      "        cb(raw)\n" +
      "      }\n" +
      "    },\n" +
      "  )\n" +
      "  bridge.bind_listener_host_id(lid, hlid)\n}\n",
    )
    return
  }
  if op.name == "doc_add_event_listener" {
    buf.write_string("  let ev_sid = match bridge.encode_string(event_type) {\n")
    buf.write_string("    Ok(sid) => sid\n    Err(_) => return 0\n  }\n")
    buf.write_string("  let lid = bridge.register_listener(0)\n")
    buf.write_string(
      "  if lid <= 0 {\n    bridge.drop_string(ev_sid)\n    return 0\n  }\n",
    )
    buf.write_string(
      "  let hlid = (bridge.transport().doc_add_event_listener)(\n" +
      "    bridge.host_instance_id(),\n" +
      "    ev_sid,\n" +
      "    capture,\n" +
      "    passive,\n" +
      "    fn(th_ref, raw_sid) {\n" +
      "      if !bridge.is_listener_active(lid) {\n" +
      "        bridge.drop_string(raw_sid)\n" +
      "        false\n" +
      "      } else {\n" +
      "        let raw = wasm_decode_str_or(bridge, raw_sid, \"{}\")\n" +
      "        let tpid = if th_ref > 0 {\n" +
      "          bridge.alloc_public_handle(DomElKind, Borrowed, th_ref)\n" +
      "        } else {\n" +
      "          0\n" +
      "        }\n" +
      "        let prevent = cb(dom_el_from_handle(tpid), raw)\n" +
      "        if tpid > 0 {\n" +
      "          match bridge.token_for_public_handle(tpid) {\n" +
      "            Some(tok) =>\n" +
      "              if tok.lifetime == Borrowed {\n" +
      "                bridge.release_public_handle(tpid, DomElKind)\n" +
      "              }\n" +
      "            None => ()\n" +
      "          }\n" +
      "        }\n" +
      "        prevent\n" +
      "      }\n" +
      "    },\n" +
      "  )\n" +
      "  bridge.bind_listener_host_id(lid, hlid)\n}\n",
    )
    return
  }
  if op.name == "window_on_popstate" {
    buf.write_string(
      "  let lid = bridge.register_listener(1)\n" +
      "  if lid <= 0 {\n    return 0\n  }\n" +
      "  let hlid = (bridge.transport().window_on_popstate)(bridge.host_instance_id(), fn(url_sid) {\n" +
      "    if !bridge.is_listener_active(lid) {\n" +
      "      bridge.drop_string(url_sid)\n" +
      "    } else {\n" +
      "      cb(wasm_decode_str_or(bridge, url_sid, \"\"))\n" +
      "    }\n" +
      "  })\n" +
      "  bridge.bind_listener_host_id(lid, hlid)\n}\n",
    )
    return
  }
  if op.name == "window_on_storage" {
    buf.write_string(
      "  let lid = bridge.register_listener(1)\n" +
      "  if lid <= 0 {\n    return 0\n  }\n" +
      "  let hlid = (bridge.transport().window_on_storage)(bridge.host_instance_id(), fn(k_sid, v_sid) {\n" +
      "    if !bridge.is_listener_active(lid) {\n" +
      "      bridge.drop_string(k_sid)\n" +
      "      bridge.drop_string(v_sid)\n" +
      "    } else {\n" +
      "      let k = wasm_decode_str_or(bridge, k_sid, \"\")\n" +
      "      let v = wasm_decode_str_or(bridge, v_sid, \"A\")\n" +
      "      cb(k, v)\n" +
      "    }\n" +
      "  })\n" +
      "  bridge.bind_listener_host_id(lid, hlid)\n}\n",
    )
    return
  }
  if op.name == "media_query_subscribe" {
    buf.write_string(
      "  let q_sid = match bridge.encode_string(query) {\n" +
      "    Ok(sid) => sid\n    Err(_) => return 0\n  }\n" +
      "  let lid = bridge.register_listener(2)\n" +
      "  if lid <= 0 {\n    bridge.drop_string(q_sid)\n    return 0\n  }\n" +
      "  let hlid = (bridge.transport().media_query_subscribe)(bridge.host_instance_id(), q_sid, fn(m) {\n" +
      "    if bridge.is_listener_active(lid) {\n" +
      "      cb(m)\n" +
      "    }\n" +
      "  })\n" +
      "  bridge.bind_listener_host_id(lid, hlid)\n}\n",
    )
    return
  }

  // Category 6: Standard operations
  let call_args : Array[String] = ["bridge.host_instance_id()"]
  let encoded_sids : Array[String] = []
  let ret_default = if op.ret == TUnit { "" } else { " " + default_ret_expr(op) }
  for p in op.params {
    if is_opaque_handle_type(p.ty) {
      let v = p.name + "_href"
      buf.write_string(
        "  let " + v + " = bridge.resolve_public_handle(" + p.name + ".handle, " +
        handle_kind_expr(p.ty) + ")\n",
      )
      buf.write_string("  if " + v + " <= 0 {\n")
      for s in encoded_sids {
        buf.write_string("    bridge.drop_string(" + s + ")\n")
      }
      buf.write_string("    return" + ret_default + "\n")
      buf.write_string("  }\n")
      call_args.push(v)
    } else if is_opaque_handle_opt_type(p.ty) {
      let v = p.name + "_href"
      buf.write_string("  let " + v + " = match " + p.name + " {\n")
      buf.write_string("    Some(e) => {\n")
      buf.write_string(
        "      let r = bridge.resolve_public_handle(e.handle, " + handle_kind_expr(p.ty) +
        ")\n",
      )
      buf.write_string("      if r <= 0 {\n")
      for s in encoded_sids {
        buf.write_string("        bridge.drop_string(" + s + ")\n")
      }
      buf.write_string("        return" + ret_default + "\n")
      buf.write_string("      }\n")
      buf.write_string("      r\n")
      buf.write_string("    }\n")
      buf.write_string("    None => 0\n")
      buf.write_string("  }\n")
      call_args.push(v)
    } else if p.ty == TString {
      let v = p.name + "_sid"
      buf.write_string("  let " + v + " = match bridge.encode_string(" + p.name + ") {\n")
      buf.write_string("    Ok(sid) => sid\n")
      buf.write_string("    Err(_) => {\n")
      for s in encoded_sids {
        buf.write_string("      bridge.drop_string(" + s + ")\n")
      }
      buf.write_string("      return" + ret_default + "\n")
      buf.write_string("    }\n")
      buf.write_string("  }\n")
      encoded_sids.push(v)
      call_args.push(v)
    } else if p.ty == TVoidCallback {
      call_args.push("fn() { if !bridge.is_disposed() { " + p.name + "() } }")
    } else if p.ty == TFrameCallback {
      call_args.push("fn(ts) { if !bridge.is_disposed() { " + p.name + "(ts) } }")
    } else {
      call_args.push(p.name)
    }
  }
  let args_buf = StringBuilder()
  for i = 0; i < call_args.length(); i = i + 1 {
    if i > 0 {
      args_buf.write_string(", ")
    }
    args_buf.write_string(call_args[i])
  }
  let call_expr = "(bridge.transport()." + op.name + ")(" + args_buf.to_string() + ")"
  match opt_handle_ctor_name(op.ret) {
    Some(ctor) => {
      let lifetime = if is_borrowed_return_op(op.name) {
        "Borrowed"
      } else {
        "Retained"
      }
      buf.write_string("  let raw_ref = " + call_expr + "\n")
      buf.write_string(
        "  " + ctor + "(bridge.alloc_public_handle(" + handle_kind_expr(op.ret) + ", " +
        lifetime + ", raw_ref))\n",
      )
    }
    None =>
      match op.ret {
        TString =>
          buf.write_string(
            "  wasm_decode_str_or(bridge, " + call_expr + ", " + default_ret_expr(op) +
            ")\n",
          )
        TStringOpt =>
          buf.write_string(
            "  decode_tagged_opt(wasm_decode_str_or(bridge, " + call_expr + ", \"\"))\n",
          )
        _ => buf.write_string("  " + call_expr + "\n")
      }
  }
  buf.write_string("}\n")
}

///|
fn emit_raw_wasm_externs_and_builder(
  buf : StringBuilder,
  manifest : IdlManifest,
) -> Unit {
  buf.write_string(
    "\n///|\n" +
    "extern \"wasm\" fn raw_wasm_bridge_handshake(expected_abi : Int, string_mode : Int) -> Int = \"selune.web.v2\" \"bridge_handshake\"\n\n" +
    "///|\n" +
    "extern \"wasm\" fn raw_wasm_bridge_dispose(inst : Int) -> Unit = \"selune.web.v2\" \"bridge_dispose\"\n\n" +
    "///|\n" +
    "extern \"wasm\" fn raw_wasm_handle_release(inst : Int, host_ref : Int) -> Unit = \"selune.web.v2\" \"handle_release\"\n\n" +
    "///|\n" +
    "extern \"wasm\" fn raw_wasm_handle_retain(inst : Int, host_ref : Int) -> Int = \"selune.web.v2\" \"handle_retain\"\n\n" +
    "///|\n" +
    "extern \"wasm\" fn raw_wasm_cancel_async(inst : Int, cancel_id : Int) -> Unit = \"selune.web.v2\" \"cancel_async\"\n\n" +
    "///|\n" +
    "extern \"wasm\" fn raw_wasm_str_drop(inst : Int, sid : Int) -> Unit = \"selune.web.v2\" \"str_drop\"\n",
  )
  let op_names : Array[String] = []
  for iface in manifest.interfaces {
    for op in iface.ops {
      op_names.push(op.name)
      let params : Array[(String, String)] = [("inst", "Int")]
      if op.ret == TAbortHandle {
        let cb_idx = op.params.length() - 1
        let cb_param = op.params[cb_idx]
        for i = 0; i < cb_idx; i = i + 1 {
          let p = op.params[i]
          params.push((p.name, raw_wasm_param_mbt_type(p.ty)))
        }
        if cb_param.ty == TAsyncStringCallback {
          params.push(("on_ok", "(Int) -> Unit"))
        } else {
          params.push(("on_ok", "() -> Unit"))
        }
        params.push(("on_err", "(Int, Int) -> Unit"))
      } else {
        for p in op.params {
          params.push((p.name, raw_wasm_param_mbt_type(p.ty)))
        }
      }
      buf.write_string("\n///|\n")
      write_fn_header(
        buf,
        "extern \"wasm\" fn raw_wasm_" + op.name,
        params,
        raw_wasm_ret_mbt_type(op.ret),
        " = \"" + wasm_gc_abi_module + "\" \"" + op.name + "\"\n",
      )
    }
  }
  buf.write_string("\n///|\n")
  buf.write_string("fn wasm_gc_build_live_transport() -> WasmHostTransport {\n")
  buf.write_string("  {\n")
  if op_names.length() < 104 {
    buf.write_string("    ..WasmHostTransport::noop(),\n")
  }
  buf.write_string(
    "    bridge_handshake: fn(a, m) { raw_wasm_bridge_handshake(a, m) },\n",
  )
  buf.write_string("    bridge_dispose: fn(i) { raw_wasm_bridge_dispose(i) },\n")
  buf.write_string(
    "    handle_release: fn(i, h) { raw_wasm_handle_release(i, h) },\n",
  )
  buf.write_string(
    "    handle_retain: fn(i, h) { raw_wasm_handle_retain(i, h) },\n",
  )
  buf.write_string("    cancel_async: fn(i, c) { raw_wasm_cancel_async(i, c) },\n")
  buf.write_string("    str_drop: fn(i, s) { raw_wasm_str_drop(i, s) },\n")
  for iface in manifest.interfaces {
    for op in iface.ops {
      buf.write_string("    " + op.name + ": ")
      let arg_names : Array[String] = ["i"]
      if op.ret == TAbortHandle {
        let cb_idx = op.params.length() - 1
        for k = 0; k < cb_idx; k = k + 1 {
          arg_names.push("a" + k.to_string())
        }
        arg_names.push("ok")
        arg_names.push("err")
      } else {
        for k = 0; k < op.params.length(); k = k + 1 {
          arg_names.push("a" + k.to_string())
        }
      }
      let pbuf = StringBuilder()
      for k = 0; k < arg_names.length(); k = k + 1 {
        if k > 0 {
          pbuf.write_string(", ")
        }
        pbuf.write_string(arg_names[k])
      }
      let ps = pbuf.to_string()
      buf.write_string("fn(" + ps + ") { raw_wasm_" + op.name + "(" + ps + ") },\n")
    }
  }
  ignore(op_names)
  buf.write_string("  }\n}\n")
}

///|
fn js_default_for_op(op : IdlOp, approved : ApprovedWasmGcOp) -> String {
  match approved.default_expr {
    Some(expr) =>
      if op.ret == TString {
        "putStr(" + expr + ")"
      } else {
        expr
      }
    None =>
      match op.ret {
        TBool => "false"
        TInt => "0"
        TDouble => "0"
        TString | TStringOpt => "0"
        TUnit => "undefined"
        _ => "0"
      }
  }
}

///|
fn emit_js_glue_op(buf : StringBuilder, op : IdlOp) -> Unit {
  let approved = match lookup_approved_wasm_gc_op(op.name) {
    Some(a) => a
    None => return
  }
  let raw_fn = approved.js_impl
  let fail_ret = js_default_for_op(op, approved)
  if op.ret == TAbortHandle {
    let cb_idx = op.params.length() - 1
    let cb_param = op.params[cb_idx]
    let is_str_cb = cb_param.ty == TAsyncStringCallback
    buf.write_string("    " + op.name + "(inst")
    for i = 0; i < cb_idx; i = i + 1 {
      buf.write_string(", a" + i.to_string())
    }
    buf.write_string(", onOk, onErr) {\n")
    buf.write_string("      if (!ok(inst)) return 0;\n")
    let call_args : Array[String] = []
    for i = 0; i < cb_idx; i = i + 1 {
      let p = op.params[i]
      if p.ty == TString {
        buf.write_string("      const s" + i.to_string() + " = takeStr(a" + i.to_string() + ");\n")
        call_args.push("s" + i.to_string() + " ?? \"\"")
      } else {
        call_args.push("a" + i.to_string())
      }
    }
    let ab = StringBuilder()
    for i = 0; i < call_args.length(); i = i + 1 {
      if i > 0 {
        ab.write_string(", ")
      }
      ab.write_string(call_args[i])
    }
    if call_args.length() > 0 {
      ab.write_string(", ")
    }
    if is_str_cb {
      ab.write_string(
        "(v) => { const sid = putStr(String(v)); try { onOk(sid); } finally { dropStr(sid); } }",
      )
    } else {
      ab.write_string("() => onOk()")
    }
    ab.write_string(
      ", (c, m) => { const sid = putStr(String(m ?? \"\")); try { onErr(c | 0, sid); } finally { dropStr(sid); } }",
    )
    buf.write_string("      const cancel = (" + raw_fn + ")(" + ab.to_string() + ");\n")
    buf.write_string("      return rt.regAsync(cancel);\n")
    buf.write_string("    },\n")
    return
  }

  buf.write_string("    " + op.name + "(inst")
  for i = 0; i < op.params.length(); i = i + 1 {
    buf.write_string(", a" + i.to_string())
  }
  buf.write_string(") {\n")
  buf.write_string("      if (!ok(inst)) return " + fail_ret + ";\n")
  let call_args : Array[String] = []
  for i = 0; i < op.params.length(); i = i + 1 {
    let p = op.params[i]
    let an = "a" + i.to_string()
    match p.ty {
      TString => {
        buf.write_string("      const s" + i.to_string() + " = takeStr(" + an + ");\n")
        call_args.push("s" + i.to_string() + " ?? \"\"")
      }
      TEventCallback =>
        call_args.push(
          "(raw) => { const sid = putStr(raw); try { return !!" + an +
          "(sid); } finally { dropStr(sid); } }",
        )
      TTargetEventCallback =>
        call_args.push(
          "(th, raw) => { const sid = putStr(raw); try { return !!" + an +
          "(th | 0, sid); } finally { dropStr(sid); } }",
        )
      TStringCallback =>
        call_args.push(
          "(s) => { const sid = putStr(s); try { " + an +
          "(sid); } finally { dropStr(sid); } }",
        )
      TStorageEventCallback =>
        call_args.push(
          "(k, v) => { const ks = putStr(k), vs = putStr(v); try { " + an +
          "(ks, vs); } finally { dropStr(ks); dropStr(vs); } }",
        )
      _ => call_args.push(an)
    }
  }
  let ab = StringBuilder()
  for i = 0; i < call_args.length(); i = i + 1 {
    if i > 0 {
      ab.write_string(", ")
    }
    ab.write_string(call_args[i])
  }
  let call_str = "(" + raw_fn + ")(" + ab.to_string() + ")"
  if op.ret == TString || op.ret == TStringOpt {
    buf.write_string("      const res = " + call_str + ";\n")
    buf.write_string("      return putStr(res == null ? \"\" : String(res));\n")
  } else if op.ret == TUnit {
    buf.write_string("      " + call_str + ";\n")
  } else if op.ret == TBool {
    buf.write_string("      return !!" + call_str + ";\n")
  } else if op.ret == TDouble {
    buf.write_string("      return Number(" + call_str + ") || 0;\n")
  } else {
    buf.write_string("      return (" + call_str + ") | 0;\n")
  }
  buf.write_string("    },\n")
}

///|
fn emit_js_glue_source(manifest : IdlManifest) -> String {
  let digest = compute_abi_manifest_digest(manifest)
  let buf = StringBuilder()
  buf.write_string(
    "// GENERATED FILE — DO NOT EDIT BY HAND.\n" +
    "// Source: libs/jenevelle/idl/jenevelle.webidl | Generator: libs/jenevelle/codegen\n" +
    "// Strict CSP static ES module: zero dynamic codegen or inline script (SWB2-001..006).\n\n" +
    "export const BRIDGE_MODULE = \"selune.web.v2\";\n" +
    "export const ABI_VERSION = 2;\n" +
    "export const ABI_VERSION_STRING = \"selune.web.v2/2\";\n" +
    "export const ABI_MANIFEST_DIGEST = " + json_escape_str(digest) + ";\n" +
    "export const IMPORTED_STRING_CONSTANTS = \"_\";\n" +
    "export const STRING_MODES = Object.freeze({ FAST: \"js-string-builtins\", BASELINE: \"chunked-utf16\" });\n\n" +
    "const WASM_GC_PROBE = new Uint8Array([0,97,115,109,1,0,0,0,1,3,1,95,0]);\n" +
    "const JS_STR_DIFF_PROBE = new Uint8Array([0,97,115,109,1,0,0,0,1,4,1,96,0,0,2,23,1,14,119,97,115,109,58,106,115,45,115,116,114,105,110,103,4,99,97,115,116,0,0]);\n" +
    "const JS_STR_EXEC_PROBE = new Uint8Array([0,97,115,109,1,0,0,0,1,6,1,96,1,111,1,127,2,25,1,14,119,97,115,109,58,106,115,45,115,116,114,105,110,103,6,108,101,110,103,116,104,0,0,7,7,1,3,108,101,110,0,0]);\n\n" +
    "export class SeluneBridgeError extends Error {\n" +
    "  constructor(code, message, details = null) {\n" +
    "    super(message);\n" +
    "    this.name = \"SeluneBridgeError\";\n" +
    "    this.code = code;\n" +
    "    this.details = details;\n" +
    "  }\n" +
    "}\n\n" +
    "function isCspError(err) {\n" +
    "  const m = String(err && err.message ? err.message : err || \"\");\n" +
    "  return /content[- ]security[- ]policy|wasm-unsafe-eval|unsafe-eval|wasm code generation disallowed|blocked by csp|violates.*csp/i.test(m);\n" +
    "}\n\n" +
    "function classifyLoadError(err) {\n" +
    "  if (err instanceof SeluneBridgeError) return err;\n" +
    "  if (isCspError(err)) return new SeluneBridgeError(\"CspBlocked\", String(err.message || err));\n" +
    "  if (err instanceof WebAssembly.CompileError) return new SeluneBridgeError(\"CompileError\", String(err.message || err));\n" +
    "  if (err instanceof WebAssembly.LinkError) return new SeluneBridgeError(\"LinkError\", String(err.message || err));\n" +
    "  return new SeluneBridgeError(\"StartError\", String(err && err.message ? err.message : err));\n" +
    "}\n\n" +
    "export function probeWasmGc() {\n" +
    "  try {\n" +
    "    return typeof WebAssembly === \"object\" && typeof WebAssembly.validate === \"function\" && WebAssembly.validate(WASM_GC_PROBE);\n" +
    "  } catch (_) {\n" +
    "    return false;\n" +
    "  }\n" +
    "}\n\n" +
    "export function probeJsStringBuiltins() {\n" +
    "  try {\n" +
    "    if (typeof WebAssembly !== \"object\" || typeof WebAssembly.validate !== \"function\") return { supported: false, reason: \"no_wasm\" };\n" +
    "    const opts = { builtins: [\"js-string\"] };\n" +
    "    if (!(WebAssembly.validate(JS_STR_DIFF_PROBE) === true && WebAssembly.validate(JS_STR_DIFF_PROBE, opts) === false)) {\n" +
    "      return { supported: false, reason: \"diff_probe_negative\" };\n" +
    "    }\n" +
    "    const mod = new WebAssembly.Module(JS_STR_EXEC_PROBE, opts);\n" +
    "    const inst = new WebAssembly.Instance(mod, {});\n" +
    "    const sample = \"a\\u0000\\uD83D\\uDE00\\uD800\";\n" +
    "    if (inst.exports.len(sample) !== 5) return { supported: false, reason: \"exec_probe_mismatch\" };\n" +
    "    return { supported: true, reason: \"verified\" };\n" +
    "  } catch (err) {\n" +
    "    if (isCspError(err)) throw new SeluneBridgeError(\"CspBlocked\", String(err.message || err));\n" +
    "    return { supported: false, reason: \"exec_probe_failed\" };\n" +
    "  }\n" +
    "}\n\n" +
    "let nextInstId = 1;\n\n" +
    "export function createWasmBridgeInstance(options = {}) {\n" +
    "  const id = nextInstId++;\n" +
    "  const state = {\n" +
    "    id,\n" +
    "    abiVersion: ABI_VERSION,\n" +
    "    abiDigest: ABI_MANIFEST_DIGEST,\n" +
    "    maxStringUnits: options.maxStringUnits ?? 1048576,\n" +
    "    chunkUnits: Math.max(2, options.chunkUnits ?? 4096),\n" +
    "    maxHandles: Math.max(1, options.maxHandles ?? 65536),\n" +
    "    generationLimit: Math.max(1, options.generationLimit ?? 2147483647),\n" +
    "    handshakeOk: false,\n" +
    "    abiError: null,\n" +
    "    disposed: false,\n" +
    "    stringMode: STRING_MODES.BASELINE,\n" +
    "    slots: [null],\n" +
    "    freeSlots: [],\n" +
    "    primary: new WeakMap(),\n" +
    "    liveHandles: 0,\n" +
    "    retiredSlots: 0,\n" +
    "    strs: new Map(),\n" +
    "    nextStr: 1,\n" +
    "    strTx: new Map(),\n" +
    "    nextTx: 1,\n" +
    "    listeners: new Map(),\n" +
    "    nextLid: 1,\n" +
    "    asyncOps: new Map(),\n" +
    "    nextAid: 1,\n" +
    "    timers: new Map(),\n" +
    "    nextTid: 1,\n" +
    "    rafs: new Map(),\n" +
    "    nextRid: 1,\n" +
    "    files: options.files ?? null,\n" +
    "  };\n\n" +
    "  const ok = (inst) => !state.disposed && state.handshakeOk && inst === state.id;\n" +
    "  const putStr = (s) => {\n" +
    "    const str = String(s);\n" +
    "    if (str.length > state.maxStringUnits) return -1;\n" +
    "    const sid = state.nextStr++;\n" +
    "    state.strs.set(sid, str);\n" +
    "    return sid;\n" +
    "  };\n" +
    "  const takeStr = (sid) => {\n" +
    "    if (sid <= 0) return sid === 0 ? \"\" : null;\n" +
    "    const s = state.strs.get(sid);\n" +
    "    if (s === undefined) return null;\n" +
    "    state.strs.delete(sid);\n" +
    "    return s;\n" +
    "  };\n" +
    "  const dropStr = (sid) => { if (sid > 0) state.strs.delete(sid); };\n\n" +
    "  const rt = {\n" +
    "    alloc(el, temp = false) {\n" +
    "      if (state.disposed || !el) return 0;\n" +
    "      let s = 0;\n" +
    "      while (state.freeSlots.length > 0) {\n" +
    "        const cand = state.freeSlots.pop();\n" +
    "        const e = state.slots[cand];\n" +
    "        if (e && !e.alive && !e.retired) { s = cand; break; }\n" +
    "      }\n" +
    "      if (s === 0) {\n" +
    "        if (state.slots.length > state.maxHandles) return 0;\n" +
    "        s = state.slots.length;\n" +
    "        state.slots.push({ alive: true, retired: false, gen: 1, val: el, temp });\n" +
    "      } else {\n" +
    "        const e = state.slots[s];\n" +
    "        e.alive = true; e.val = el; e.temp = temp;\n" +
    "      }\n" +
    "      state.liveHandles++;\n" +
    "      if (!temp && typeof el === \"object\" && !state.primary.has(el)) state.primary.set(el, s);\n" +
    "      return s;\n" +
    "    },\n" +
    "    allocTemp(el) { return rt.alloc(el, true); },\n" +
    "    get(h) {\n" +
    "      if (state.disposed || h <= 0 || h >= state.slots.length) return null;\n" +
    "      const e = state.slots[h];\n" +
    "      return e && e.alive ? e.val : null;\n" +
    "    },\n" +
    "    canonical(h) {\n" +
    "      const el = rt.get(h);\n" +
    "      return el && typeof el === \"object\" ? (state.primary.get(el) || 0) : 0;\n" +
    "    },\n" +
    "    same(a, b) {\n" +
    "      const ea = rt.get(a), eb = rt.get(b);\n" +
    "      return ea !== null && ea === eb;\n" +
    "    },\n" +
    "    release(h) {\n" +
    "      if (h <= 0 || h >= state.slots.length) return;\n" +
    "      const e = state.slots[h];\n" +
    "      if (!e || !e.alive) return;\n" +
    "      const el = e.val;\n" +
    "      e.alive = false;\n" +
    "      e.val = null;\n" +
    "      if (e.gen < state.generationLimit) { e.gen++; state.freeSlots.push(h); }\n" +
    "      else { e.retired = true; state.retiredSlots++; }\n" +
    "      state.liveHandles--;\n" +
    "      if (el && typeof el === \"object\" && state.primary.get(el) === h) state.primary.delete(el);\n" +
    "    },\n" +
    "    genOf(h) {\n" +
    "      const e = h > 0 && h < state.slots.length ? state.slots[h] : null;\n" +
    "      return e && e.alive ? e.gen : 0;\n" +
    "    },\n" +
    "    retain(h) {\n" +
    "      if (state.disposed || h <= 0 || h >= state.slots.length) return 0;\n" +
    "      const e = state.slots[h];\n" +
    "      if (!e || !e.alive) return 0;\n" +
    "      e.temp = false;\n" +
    "      if (e.val && typeof e.val === \"object\" && !state.primary.has(e.val)) state.primary.set(e.val, h);\n" +
    "      return h;\n" +
    "    },\n" +
    "    releaseTemp(h, expectedGen) {\n" +
    "      if (h <= 0 || h >= state.slots.length) return;\n" +
    "      const e = state.slots[h];\n" +
    "      if (e && e.alive && e.temp && (expectedGen === undefined || e.gen === expectedGen)) rt.release(h);\n" +
    "    },\n" +
    "    setTimeout(cb, ms) {\n" +
    "      if (state.disposed || typeof setTimeout !== \"function\") return 0;\n" +
    "      const tid = state.nextTid++;\n" +
    "      const raw = setTimeout(() => {\n" +
    "        state.timers.delete(tid);\n" +
    "        if (!state.disposed) cb();\n" +
    "      }, ms);\n" +
    "      state.timers.set(tid, raw);\n" +
    "      return tid;\n" +
    "    },\n" +
    "    clearTimeout(id) {\n" +
    "      const raw = state.timers.get(id);\n" +
    "      if (raw !== undefined) {\n" +
    "        state.timers.delete(id);\n" +
    "        if (typeof clearTimeout === \"function\") clearTimeout(raw);\n" +
    "      }\n" +
    "    },\n" +
    "    reqRaf(cb) {\n" +
    "      if (state.disposed || typeof requestAnimationFrame !== \"function\") return 0;\n" +
    "      const rid = state.nextRid++;\n" +
    "      const raw = requestAnimationFrame((ts) => {\n" +
    "        state.rafs.delete(rid);\n" +
    "        if (!state.disposed) cb(ts);\n" +
    "      });\n" +
    "      state.rafs.set(rid, raw);\n" +
    "      return rid;\n" +
    "    },\n" +
    "    cancelRaf(id) {\n" +
    "      const raw = state.rafs.get(id);\n" +
    "      if (raw !== undefined) {\n" +
    "        state.rafs.delete(id);\n" +
    "        if (typeof cancelAnimationFrame === \"function\") cancelAnimationFrame(raw);\n" +
    "      }\n" +
    "    },\n" +
    "    queueMicrotask(cb) {\n" +
    "      if (state.disposed) return;\n" +
    "      const run = () => { if (!state.disposed) cb(); };\n" +
    "      if (typeof queueMicrotask === \"function\") queueMicrotask(run);\n" +
    "      else if (typeof Promise === \"function\") Promise.resolve().then(run);\n" +
    "    },\n" +
    "    normEvent(ev) {\n" +
    "      const t = ev && ev.target ? ev.target : null;\n" +
    "      return JSON.stringify({\n" +
    "        type: ev && ev.type ? String(ev.type) : \"\",\n" +
    "        key: ev && typeof ev.key === \"string\" ? ev.key : \"\",\n" +
    "        code: ev && typeof ev.code === \"string\" ? ev.code : \"\",\n" +
    "        ctrl: !!(ev && ev.ctrlKey), alt: !!(ev && ev.altKey),\n" +
    "        shift: !!(ev && ev.shiftKey), meta: !!(ev && ev.metaKey),\n" +
    "        repeat: !!(ev && ev.repeat), composing: !!(ev && ev.isComposing),\n" +
    "        defaultPrevented: !!(ev && ev.defaultPrevented),\n" +
    "        clientX: ev && typeof ev.clientX === \"number\" ? ev.clientX : 0,\n" +
    "        clientY: ev && typeof ev.clientY === \"number\" ? ev.clientY : 0,\n" +
    "        button: ev && typeof ev.button === \"number\" ? ev.button : 0,\n" +
    "        buttons: ev && typeof ev.buttons === \"number\" ? ev.buttons : 0,\n" +
    "        pointerId: ev && typeof ev.pointerId === \"number\" ? ev.pointerId : 0,\n" +
    "        value: t && typeof t.value === \"string\" ? t.value : \"\",\n" +
    "        selectionStart: t && typeof t.selectionStart === \"number\" ? t.selectionStart : -1,\n" +
    "        selectionEnd: t && typeof t.selectionEnd === \"number\" ? t.selectionEnd : -1,\n" +
    "        detail: ev && ev.detail != null ? (typeof ev.detail === \"string\" ? ev.detail : JSON.stringify(ev.detail)) : \"\"\n" +
    "      });\n" +
    "    },\n" +
    "    addListener(h, type, cap, pas, cb) {\n" +
    "      const e = rt.get(h);\n" +
    "      if (!e || typeof e.addEventListener !== \"function\") return 0;\n" +
    "      const lid = state.nextLid++;\n" +
    "      let active = true;\n" +
    "      const fn = (ev) => {\n" +
    "        if (!active || state.disposed) return;\n" +
    "        const prevent = cb(rt.normEvent(ev));\n" +
    "        if (!pas && prevent && ev && typeof ev.preventDefault === \"function\") ev.preventDefault();\n" +
    "      };\n" +
    "      e.addEventListener(type, fn, { capture: !!cap, passive: !!pas });\n" +
    "      state.listeners.set(lid, () => { active = false; e.removeEventListener(type, fn, { capture: !!cap }); });\n" +
    "      return lid;\n" +
    "    },\n" +
    "    addDocListener(type, cap, pas, cb) {\n" +
    "      if (typeof document === \"undefined\" || typeof document.addEventListener !== \"function\") return 0;\n" +
    "      const lid = state.nextLid++;\n" +
    "      let active = true;\n" +
    "      const fn = (ev) => {\n" +
    "        if (!active || state.disposed) return;\n" +
    "        const th = rt.allocTemp(ev && ev.target ? ev.target : null);\n" +
    "        const thGen = rt.genOf(th);\n" +
    "        let prevent = false;\n" +
    "        try { prevent = cb(th, rt.normEvent(ev)); } finally { rt.releaseTemp(th, thGen); }\n" +
    "        if (!pas && prevent && ev && typeof ev.preventDefault === \"function\") ev.preventDefault();\n" +
    "      };\n" +
    "      document.addEventListener(type, fn, { capture: !!cap, passive: !!pas });\n" +
    "      state.listeners.set(lid, () => { active = false; document.removeEventListener(type, fn, { capture: !!cap }); });\n" +
    "      return lid;\n" +
    "    },\n" +
    "    rmListener(lid) {\n" +
    "      const rm = state.listeners.get(lid);\n" +
    "      if (rm) { state.listeners.delete(lid); try { rm(); } catch (_) {} }\n" +
    "    },\n" +
    "    addPopstate(cb) {\n" +
    "      if (typeof window === \"undefined\" || typeof window.addEventListener !== \"function\") return 0;\n" +
    "      const lid = state.nextLid++;\n" +
    "      let active = true;\n" +
    "      const fn = () => { if (active && !state.disposed) cb(typeof location !== \"undefined\" ? String(location.href || \"\") : \"\"); };\n" +
    "      window.addEventListener(\"popstate\", fn);\n" +
    "      state.listeners.set(lid, () => { active = false; window.removeEventListener(\"popstate\", fn); });\n" +
    "      return lid;\n" +
    "    },\n" +
    "    addStorage(cb) {\n" +
    "      if (typeof window === \"undefined\" || typeof window.addEventListener !== \"function\") return 0;\n" +
    "      const lid = state.nextLid++;\n" +
    "      let active = true;\n" +
    "      const fn = (ev) => { if (active && !state.disposed) cb(ev && ev.key != null ? String(ev.key) : \"\", ev && ev.newValue != null ? \"F:\" + String(ev.newValue) : \"A\"); };\n" +
    "      window.addEventListener(\"storage\", fn);\n" +
    "      state.listeners.set(lid, () => { active = false; window.removeEventListener(\"storage\", fn); });\n" +
    "      return lid;\n" +
    "    },\n" +
    "    addMedia(q, cb) {\n" +
    "      if (typeof window === \"undefined\" || typeof window.matchMedia !== \"function\") return 0;\n" +
    "      const mql = window.matchMedia(q);\n" +
    "      const lid = state.nextLid++;\n" +
    "      let active = true;\n" +
    "      const fn = (ev) => { if (active && !state.disposed) cb(!!ev.matches); };\n" +
    "      mql.addEventListener(\"change\", fn);\n" +
    "      state.listeners.set(lid, () => { active = false; mql.removeEventListener(\"change\", fn); });\n" +
    "      return lid;\n" +
    "    },\n" +
    "    regAsync(cancelFn) {\n" +
    "      if (state.disposed || typeof cancelFn !== \"function\") return 0;\n" +
    "      const aid = state.nextAid++;\n" +
    "      state.asyncOps.set(aid, cancelFn);\n" +
    "      return aid;\n" +
    "    },\n" +
    "    cancelAsync(aid) {\n" +
    "      const fn = state.asyncOps.get(aid);\n" +
    "      if (fn) { state.asyncOps.delete(aid); try { fn(); } catch (_) {} }\n" +
    "    },\n" +
    "    lockRequest(name, onOk, onErr) {\n" +
    "      if (typeof window === \"undefined\" || typeof navigator === \"undefined\" || !navigator.locks || typeof navigator.locks.request !== \"function\") {\n" +
    "        onErr(0, \"web_lock_request\"); return () => {};\n" +
    "      }\n" +
    "      const ac = typeof AbortController === \"function\" ? new AbortController() : null;\n" +
    "      let done = false;\n" +
    "      navigator.locks.request(name, ac ? { signal: ac.signal } : {}, () => {\n" +
    "        if (!done && !state.disposed) { done = true; onOk(); }\n" +
    "      }).catch((err) => {\n" +
    "        if (!done && !state.disposed) { done = true; onErr(err && err.name === \"AbortError\" ? 1 : 2, err ? String(err.message || err) : \"lock_error\"); }\n" +
    "      });\n" +
    "      return () => { if (!done) { done = true; if (ac) ac.abort(); } };\n" +
    "    },\n" +
    "    resumeAudio(h, onOk, onErr) {\n" +
    "      const ctx = rt.get(h);\n" +
    "      if (!ctx || typeof ctx.resume !== \"function\") { onErr(0, \"audio_context_resume\"); return () => {}; }\n" +
    "      let done = false;\n" +
    "      try {\n" +
    "        Promise.resolve(ctx.resume()).then(\n" +
    "          () => { if (!done && !state.disposed) { done = true; onOk(); } },\n" +
    "          (err) => { if (!done && !state.disposed) { done = true; onErr(2, err ? String(err.message || err) : \"audio_unlock_rejected\"); } }\n" +
    "        );\n" +
    "      } catch (err) { done = true; onErr(2, err ? String(err.message || err) : \"audio_unlock_rejected\"); }\n" +
    "      return () => { done = true; };\n" +
    "    },\n" +
    "    readFileText(name, onOk, onErr) {\n" +
    "      if (typeof window === \"undefined\" || typeof FileReader !== \"function\") { onErr(0, \"file_read_text_async\"); return () => {}; }\n" +
    "      const f = state.files && typeof state.files.get === \"function\" ? state.files.get(name) : null;\n" +
    "      if (!f) { onErr(2, \"NotFound:\" + name); return () => {}; }\n" +
    "      let done = false;\n" +
    "      Promise.resolve(f.text()).then(\n" +
    "        (txt) => { if (!done && !state.disposed) { done = true; onOk(String(txt)); } },\n" +
    "        (err) => { if (!done && !state.disposed) { done = true; onErr(2, err ? String(err.message || err) : \"file_read_error\"); } }\n" +
    "      );\n" +
    "      return () => { done = true; };\n" +
    "    },\n" +
    "    get files() { return state.files; }\n" +
    "  };\n\n" +
    "  const dispose = () => {\n" +
    "    if (state.disposed) return;\n" +
    "    state.disposed = true;\n" +
    "    for (const raw of [...state.timers.values()]) { try { if (typeof clearTimeout === \"function\") clearTimeout(raw); } catch (_) {} }\n" +
    "    state.timers.clear();\n" +
    "    for (const raw of [...state.rafs.values()]) { try { if (typeof cancelAnimationFrame === \"function\") cancelAnimationFrame(raw); } catch (_) {} }\n" +
    "    state.rafs.clear();\n" +
    "    for (const rm of [...state.listeners.values()]) { try { rm(); } catch (_) {} }\n" +
    "    state.listeners.clear();\n" +
    "    for (const c of [...state.asyncOps.values()]) { try { c(); } catch (_) {} }\n" +
    "    state.asyncOps.clear();\n" +
    "    for (let i = 1; i < state.slots.length; i++) rt.release(i);\n" +
    "    state.freeSlots.length = 0;\n" +
    "    state.strs.clear();\n" +
    "    state.strTx.clear();\n" +
    "    state.liveHandles = 0;\n" +
    "  };\n\n" +
    "  const bridgeImports = Object.assign(Object.create(null), {\n" +
    "    bridge_handshake(expectedAbi, stringModeCode) {\n" +
    "      if (state.disposed) return -2;\n" +
    "      if (typeof expectedAbi !== \"number\" || !Number.isInteger(expectedAbi) || expectedAbi !== state.abiVersion) {\n" +
    "        state.abiError = new SeluneBridgeError(\"AbiMismatch\", \"ABI version mismatch: expected \" + String(expectedAbi) + \", host has \" + state.abiVersion, { expected: expectedAbi, actual: state.abiVersion });\n" +
    "        return -Math.max(1, state.abiVersion);\n" +
    "      }\n" +
    "      state.stringMode = stringModeCode === 1 ? STRING_MODES.FAST : STRING_MODES.BASELINE;\n" +
    "      state.handshakeOk = true;\n" +
    "      return state.id;\n" +
    "    },\n" +
    "    bridge_dispose(inst) { if (inst === state.id) dispose(); },\n" +
    "    handle_release(inst, h) { if (inst === state.id) rt.release(h); },\n" +
    "    handle_retain(inst, h) { return ok(inst) ? rt.retain(h) : 0; },\n" +
    "    cancel_async(inst, aid) { if (inst === state.id) rt.cancelAsync(aid); },\n" +
    "    str_drop(inst, sid) { if (inst === state.id) dropStr(sid); },\n" +
    "    str_intern_js(inst, jsStr) {\n" +
    "      if (state.disposed || inst !== state.id) return -2;\n" +
    "      return putStr(jsStr);\n" +
    "    },\n" +
    "    str_take_js(inst, sid) {\n" +
    "      if (state.disposed || inst !== state.id) return \"\";\n" +
    "      const s = takeStr(sid);\n" +
    "      return s === null ? \"\" : s;\n" +
    "    },\n" +
    "    str_buf_begin_write(inst, total) {\n" +
    "      if (state.disposed || inst !== state.id) return -2;\n" +
    "      if (total < 0 || total > state.maxStringUnits) return -1;\n" +
    "      const txId = state.nextTx++;\n" +
    "      state.strTx.set(txId, { kind: \"w\", buf: new Uint16Array(total) });\n" +
    "      return txId;\n" +
    "    },\n" +
    "    str_buf_write_pack2(inst, txId, off, count, packed) {\n" +
    "      if (state.disposed || inst !== state.id) return -2;\n" +
    "      const tx = state.strTx.get(txId);\n" +
    "      if (!tx || tx.kind !== \"w\" || off < 0 || count < 1 || count > 2 || off + count > tx.buf.length) return -3;\n" +
    "      tx.buf[off] = packed & 0xFFFF;\n" +
    "      if (count === 2) tx.buf[off + 1] = (packed >>> 16) & 0xFFFF;\n" +
    "      return 0;\n" +
    "    },\n" +
    "    str_buf_finish_write(inst, txId) {\n" +
    "      if (state.disposed || inst !== state.id) return -2;\n" +
    "      const tx = state.strTx.get(txId);\n" +
    "      if (!tx || tx.kind !== \"w\") return -3;\n" +
    "      state.strTx.delete(txId);\n" +
    "      try {\n" +
    "        const b = tx.buf, n = b.length;\n" +
    "        if (n === 0) return putStr(\"\");\n" +
    "        const c = state.chunkUnits;\n" +
    "        if (n <= c) return putStr(String.fromCharCode.apply(null, b));\n" +
    "        let out = \"\";\n" +
    "        for (let o = 0; o < n; o += c) out += String.fromCharCode.apply(null, b.subarray(o, o + c < n ? o + c : n));\n" +
    "        return putStr(out);\n" +
    "      } catch (_) { return -4; }\n" +
    "    },\n" +
    "    str_buf_abort_write(inst, txId) { if (inst === state.id) state.strTx.delete(txId); },\n" +
    "    str_buf_begin_read(inst, sid) {\n" +
    "      if (state.disposed || inst !== state.id) return -2;\n" +
    "      const s = takeStr(sid);\n" +
    "      if (s === null) return -3;\n" +
    "      if (s.length > state.maxStringUnits) return -1;\n" +
    "      const txId = state.nextTx++;\n" +
    "      state.strTx.set(txId, { kind: \"r\", str: s, len: s.length });\n" +
    "      return txId;\n" +
    "    },\n" +
    "    str_buf_read_len(inst, txId) {\n" +
    "      if (state.disposed || inst !== state.id) return -2;\n" +
    "      const tx = state.strTx.get(txId);\n" +
    "      return tx && tx.kind === \"r\" ? tx.len : -3;\n" +
    "    },\n" +
    "    str_buf_read_pack2(inst, txId, off) {\n" +
    "      if (state.disposed || inst !== state.id) return 0;\n" +
    "      const tx = state.strTx.get(txId);\n" +
    "      if (!tx || tx.kind !== \"r\" || off < 0 || off >= tx.len) return 0;\n" +
    "      const u0 = tx.str.charCodeAt(off);\n" +
    "      const u1 = off + 1 < tx.len ? tx.str.charCodeAt(off + 1) : 0;\n" +
    "      return (u0 | (u1 << 16)) | 0;\n" +
    "    },\n" +
    "    str_buf_finish_read(inst, txId) { if (inst === state.id) state.strTx.delete(txId); },\n",
  )
  for iface in manifest.interfaces {
    for op in iface.ops {
      emit_js_glue_op(buf, op)
    }
  }
  buf.write_string(
    "  });\n\n" +
    "  const importObject = Object.assign(Object.create(null), {\n" +
    "    [BRIDGE_MODULE]: bridgeImports,\n" +
    "    \"moonbit:ffi\": Object.assign(Object.create(null), { make_closure: (fn, env) => fn.bind(null, env) }),\n" +
    "  });\n\n" +
    "  return {\n" +
    "    id,\n" +
    "    abiVersion: state.abiVersion,\n" +
    "    abiDigest: state.abiDigest,\n" +
    "    importObject,\n" +
    "    dispose,\n" +
    "    putStr,\n" +
    "    takeStr,\n" +
    "    get abiError() { return state.abiError; },\n" +
    "    get disposed() { return state.disposed; },\n" +
    "    get liveHandles() { return state.liveHandles; },\n" +
    "    get retiredSlots() { return state.retiredSlots; },\n" +
    "    get liveListeners() { return state.listeners.size; },\n" +
    "    get liveAsyncOps() { return state.asyncOps.size; },\n" +
    "    get liveTimers() { return state.timers.size; },\n" +
    "    get liveRafs() { return state.rafs.size; },\n" +
    "    get liveStrings() { return state.strs.size; },\n" +
    "    get liveTransfers() { return state.strTx.size; },\n" +
    "  };\n" +
    "}\n\n" +
    "function isWasmMime(ct) {\n" +
    "  return typeof ct === \"string\" && ct.split(\";\")[0].trim().toLowerCase() === \"application/wasm\";\n" +
    "}\n\n" +
    "export async function loadSeluneWasmGc(options = {}) {\n" +
    "  if (!probeWasmGc()) throw new SeluneBridgeError(\"WasmGcUnsupported\", \"Host does not support Wasm-GC\");\n" +
    "  let stringMode;\n" +
    "  if (options.forceStringMode === STRING_MODES.FAST || options.forceStringMode === STRING_MODES.BASELINE) {\n" +
    "    stringMode = options.forceStringMode;\n" +
    "  } else {\n" +
    "    const probe = probeJsStringBuiltins();\n" +
    "    stringMode = probe.supported ? STRING_MODES.FAST : STRING_MODES.BASELINE;\n" +
    "  }\n" +
    "  const url = stringMode === STRING_MODES.FAST ? options.fastUrl : options.baselineUrl;\n" +
    "  if (!url) throw new SeluneBridgeError(\"StartupFailure\", \"Missing artifact URL for \" + stringMode);\n" +
    "  const compileOptions = stringMode === STRING_MODES.FAST ? { builtins: [\"js-string\"], importedStringConstants: IMPORTED_STRING_CONSTANTS } : undefined;\n" +
    "  const bridge = createWasmBridgeInstance(options);\n" +
    "  const fetchFn = options.fetchFn ?? fetch;\n" +
    "  let res;\n" +
    "  try { res = await fetchFn(url); } catch (err) {\n" +
    "    bridge.dispose();\n" +
    "    throw new SeluneBridgeError(\"HttpError\", \"Fetch failed: \" + String(err && err.message ? err.message : err));\n" +
    "  }\n" +
    "  if (!res || !res.ok) {\n" +
    "    bridge.dispose();\n" +
    "    throw new SeluneBridgeError(\"HttpError\", \"HTTP \" + (res ? res.status : 0), { status: res ? res.status : 0 });\n" +
    "  }\n" +
    "  const ct = res.headers && typeof res.headers.get === \"function\" ? res.headers.get(\"content-type\") : \"\";\n" +
    "  const canStream = !options.forceBuffered && typeof WebAssembly.instantiateStreaming === \"function\" && isWasmMime(ct) && !res.bodyUsed && res.body != null;\n" +
    "  const fallbackReason = canStream ? null : (options.forceBuffered ? \"forced_buffered\" : (typeof WebAssembly.instantiateStreaming !== \"function\" ? \"no_instantiate_streaming\" : (!isWasmMime(ct) ? \"non_wasm_mime\" : \"unreadable_body\")));\n" +
    "  let instantiated;\n" +
    "  try {\n" +
    "    if (canStream) {\n" +
    "      instantiated = compileOptions ? await WebAssembly.instantiateStreaming(Promise.resolve(res), bridge.importObject, compileOptions) : await WebAssembly.instantiateStreaming(Promise.resolve(res), bridge.importObject);\n" +
    "    } else {\n" +
    "      const bytes = await res.arrayBuffer();\n" +
    "      instantiated = compileOptions ? await WebAssembly.instantiate(bytes, bridge.importObject, compileOptions) : await WebAssembly.instantiate(bytes, bridge.importObject);\n" +
    "    }\n" +
    "  } catch (err) {\n" +
    "    bridge.dispose();\n" +
    "    throw classifyLoadError(err);\n" +
    "  }\n" +
    "  const instance = instantiated.instance;\n" +
    "  if (options.abiVersion !== undefined && (typeof options.abiVersion !== \"number\" || !Number.isInteger(options.abiVersion) || options.abiVersion !== ABI_VERSION)) {\n" +
    "    bridge.dispose();\n" +
    "    throw new SeluneBridgeError(\"AbiMismatch\", \"Caller abiVersion \" + String(options.abiVersion) + \" != host \" + ABI_VERSION, { expected: ABI_VERSION, actual: options.abiVersion });\n" +
    "  }\n" +
    "  if (typeof instance.exports.selune_abi_version !== \"function\") {\n" +
    "    bridge.dispose();\n" +
    "    throw new SeluneBridgeError(\"AbiMismatch\", \"Missing mandatory selune_abi_version export\");\n" +
    "  }\n" +
    "  const modAbi = instance.exports.selune_abi_version();\n" +
    "  if (typeof modAbi !== \"number\" || !Number.isInteger(modAbi) || modAbi !== ABI_VERSION) {\n" +
    "    bridge.dispose();\n" +
    "    throw new SeluneBridgeError(\"AbiMismatch\", \"ABI version mismatch before start: module \" + String(modAbi) + \" != host \" + ABI_VERSION, { expected: ABI_VERSION, actual: modAbi });\n" +
    "  }\n" +
    "  const hostDigest = ABI_MANIFEST_DIGEST.toLowerCase();\n" +
    "  if (options.abiDigest != null && String(options.abiDigest).toLowerCase() !== hostDigest) {\n" +
    "    bridge.dispose();\n" +
    "    throw new SeluneBridgeError(\"AbiMismatch\", \"Caller abiDigest != host \" + hostDigest, { expected: hostDigest, actual: String(options.abiDigest).toLowerCase() });\n" +
    "  }\n" +
    "  if (typeof instance.exports.selune_abi_digest_word !== \"function\") {\n" +
    "    bridge.dispose();\n" +
    "    throw new SeluneBridgeError(\"AbiMismatch\", \"Missing mandatory selune_abi_digest_word export\");\n" +
    "  }\n" +
    "  let modDigest = \"\";\n" +
    "  for (let wi = 0; wi < 8; wi++) {\n" +
    "    modDigest += (instance.exports.selune_abi_digest_word(wi) >>> 0).toString(16).padStart(8, \"0\");\n" +
    "  }\n" +
    "  if (modDigest !== hostDigest) {\n" +
    "    bridge.dispose();\n" +
    "    throw new SeluneBridgeError(\"AbiMismatch\", \"ABI digest mismatch before start: module \" + modDigest + \" != host \" + hostDigest, { expected: hostDigest, actual: modDigest });\n" +
    "  }\n" +
    "  const startFn = typeof instance.exports._start === \"function\" ? instance.exports._start : (typeof instance.exports.selune_start === \"function\" ? instance.exports.selune_start : null);\n" +
    "  if (startFn) {\n" +
    "    try { startFn(); } catch (err) {\n" +
    "      const abiErr = bridge.abiError;\n" +
    "      bridge.dispose();\n" +
    "      throw abiErr || classifyLoadError(err);\n" +
    "    }\n" +
    "  }\n" +
    "  if (bridge.abiError) {\n" +
    "    const abiErr = bridge.abiError;\n" +
    "    bridge.dispose();\n" +
    "    throw abiErr;\n" +
    "  }\n" +
    "  return {\n" +
    "    instance,\n" +
    "    exports: instance.exports,\n" +
    "    bridge,\n" +
    "    stringMode,\n" +
    "    loadPath: canStream ? \"streaming\" : \"buffered\",\n" +
    "    fallbackReason,\n" +
    "    dispose: () => bridge.dispose(),\n" +
    "  };\n" +
    "}\n",
  )
  buf.to_string()
}

///|
/// Deterministically generates `web_api_wasm_gc.mbt`, `abi_manifest.json`, and
/// `selune_wasm_gc_bridge.mjs` from a validated `IdlManifest` (`SWB2-002`).
pub fn generate_wasm_gc_bridge(
  manifest : IdlManifest,
) -> Result[GeneratedWasmGcBridge, IdlError] {
  match validate_wasm_gc_allowlist(manifest) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let mbt_buf = StringBuilder()
  emit_wasm_gc_mbt_prelude(mbt_buf)
  for iface in manifest.interfaces {
    for op in iface.ops {
      emit_wasm_gc_mbt_op(mbt_buf, op)
    }
  }
  emit_raw_wasm_externs_and_builder(mbt_buf, manifest)
  let manifest_json = emit_abi_manifest_json(manifest)
  let js_glue = emit_js_glue_source(manifest)
  Ok({
    mbt_source: mbt_buf.to_string(),
    abi_manifest_json: manifest_json,
    js_glue_source: js_glue,
  })
}

///|
/// Parses a WebIDL manifest string and generates all 3 Wasm-GC bridge outputs purely in memory.
pub fn generate_wasm_gc_bridge_from_source(
  path : String,
  source : String,
) -> Result[GeneratedWasmGcBridge, IdlError] {
  match parse_idl(path, source) {
    Ok(manifest) => generate_wasm_gc_bridge(manifest)
    Err(e) => Err(e)
  }
}

///|
fn[S : OutputSink] write_three_atomic_locked(
  paths : Array[String],
  contents : Array[String],
  sink : S,
) -> Result[Unit, IoError] {
  let n = paths.length()
  let prevs : Array[String?] = []
  for i = 0; i < n; i = i + 1 {
    match sink.read_file(paths[i]) {
      Ok(v) => prevs.push(v)
      Err(e) => return Err(e)
    }
  }
  let nonce = staging_nonce()
  let tmps : Array[String] = []
  let baks : Array[String] = []
  let has_bak : Array[Bool] = []
  for i = 0; i < n; i = i + 1 {
    tmps.push(paths[i] + ".selune." + nonce + ".tmp")
    baks.push(paths[i] + ".selune." + nonce + ".bak")
    has_bak.push(false)
  }
  // Stage all temporary outputs first
  for i = 0; i < n; i = i + 1 {
    match sink.write_file(tmps[i], contents[i]) {
      Ok(_) => ()
      Err(e) => {
        for j = 0; j < i; j = j + 1 {
          ignore(sink.remove_file(tmps[j]))
        }
        return Err(e)
      }
    }
  }
  // Write verified backups for any pre-existing outputs BEFORE replacing
  for i = 0; i < n; i = i + 1 {
    match prevs[i] {
      Some(old_c) =>
        match sink.write_file(baks[i], old_c) {
          Ok(_) => has_bak[i] = true
          Err(e) => {
            for j = 0; j < n; j = j + 1 {
              ignore(sink.remove_file(tmps[j]))
            }
            for j = 0; j < i; j = j + 1 {
              if has_bak[j] {
                ignore(sink.remove_file(baks[j]))
              }
            }
            return Err(e)
          }
        }
      None => ()
    }
  }
  // Atomically rename staged files into place, rolling back all published outputs on any fault
  for i = 0; i < n; i = i + 1 {
    match sink.rename_file(tmps[i], paths[i]) {
      Ok(_) => ()
      Err(e) => {
        for j = i; j < n; j = j + 1 {
          ignore(sink.remove_file(tmps[j]))
        }
        let mut rb_msgs = ""
        for j = 0; j < i; j = j + 1 {
          if has_bak[j] {
            match sink.rename_file(baks[j], paths[j]) {
              Ok(_) => ()
              Err(re) =>
                rb_msgs = rb_msgs + "; rollback rename failed (" + re.message + ")"
            }
          } else {
            match sink.remove_file(paths[j]) {
              Ok(_) => ()
              Err(re) =>
                rb_msgs = rb_msgs + "; rollback remove failed (" + re.message + ")"
            }
          }
        }
        for j = i; j < n; j = j + 1 {
          if has_bak[j] {
            ignore(sink.remove_file(baks[j]))
          }
        }
        return Err({ path: e.path, message: e.message + rb_msgs })
      }
    }
  }
  for i = 0; i < n; i = i + 1 {
    if has_bak[i] {
      ignore(sink.remove_file(baks[i]))
    }
  }
  Ok(())
}

///|
/// Atomically stages and publishes all 3 Wasm-GC bridge files under an exclusive publish lock
/// with verified backups and checked rollback (`SWB2-002`).
pub fn[S : OutputSink] write_wasm_gc_bridge_atomic(
  mbt_out_path : String,
  manifest_out_path : String,
  glue_out_path : String,
  generated : GeneratedWasmGcBridge,
  sink : S,
) -> Result[Unit, IoError] {
  let lock_path = mbt_out_path + ".selune.lock"
  let lock_token = match sink.acquire_publish_lock(lock_path) {
    Ok(tok) => tok
    Err(e) => return Err(e)
  }
  let res_ref : Ref[Result[Unit, IoError]] = Ref(
    Err({ path: mbt_out_path, message: "publish aborted before completion" }),
  )
  let rel_ref : Ref[Result[Unit, IoError]] = Ref(Ok(()))
  run_with_cleanup(
    fn() {
      res_ref.val = write_three_atomic_locked(
        [mbt_out_path, manifest_out_path, glue_out_path],
        [generated.mbt_source, generated.abi_manifest_json, generated.js_glue_source],
        sink,
      )
    },
    fn() { rel_ref.val = sink.release_publish_lock(lock_path, lock_token) },
  )
  match rel_ref.val {
    Ok(_) => res_ref.val
    Err(rel_err) =>
      match res_ref.val {
        Ok(_) => Err(rel_err)
        Err(e) =>
          Err({
            path: e.path,
            message: e.message +
            "; publish lock release failed (" +
            rel_err.message +
            ")",
          })
      }
  }
}

///|
/// Validates, generates, and atomically publishes the 3 Wasm-GC bridge artifacts to `sink`.
/// On any `IdlError`, zero calls to `sink.write_file` occur.
pub fn[S : OutputSink] generate_wasm_gc_bridge_to_sink(
  idl_path : String,
  idl_source : String,
  mbt_out_path : String,
  manifest_out_path : String,
  glue_out_path : String,
  sink : S,
) -> Result[GeneratedWasmGcBridge, IdlError] {
  let generated = match generate_wasm_gc_bridge_from_source(idl_path, idl_source) {
    Ok(g) => g
    Err(e) => return Err(e)
  }
  match
    write_wasm_gc_bridge_atomic(
      mbt_out_path,
      manifest_out_path,
      glue_out_path,
      generated,
      sink,
    ) {
    Ok(_) => Ok(generated)
    Err(io_err) =>
      Err({
        kind: IoError,
        path: io_err.path,
        line: 0,
        decl_name: "<io>",
        message: io_err.message,
      })
  }
}

///|
/// Reads `idl_path` from disk and atomically emits `web_api_wasm_gc.mbt`, `abi_manifest.json`,
/// and `selune_wasm_gc_bridge.mjs`.
pub fn emit_wasm_gc_bridge_to_disk(
  idl_path : String,
  mbt_out_path : String,
  manifest_out_path : String,
  glue_out_path : String,
) -> Result[GeneratedWasmGcBridge, IdlError] {
  match read_text_file(idl_path) {
    Ok(Some(source)) =>
      generate_wasm_gc_bridge_to_sink(
        idl_path,
        source,
        mbt_out_path,
        manifest_out_path,
        glue_out_path,
        DiskOutputSink::new(),
      )
    Ok(None) =>
      Err({
        kind: IoError,
        path: idl_path,
        line: 0,
        decl_name: "<io>",
        message: "WebIDL manifest file not found",
      })
    Err(io_err) =>
      Err({
        kind: IoError,
        path: io_err.path,
        line: 0,
        decl_name: "<io>",
        message: io_err.message,
      })
  }
}
