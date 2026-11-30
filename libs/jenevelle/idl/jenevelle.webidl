// Curated WebIDL subset manifest for Jenevelle (`libs/jenevelle`, `SWB-001`, `SWB-002`, `SWB-022`).
// Strictly thin 1-line direct WebIDL host primitives covering:
//   DOM, Storage, EventTarget, Focus, Timers, Blob, Canvas element handle,
//   Audio, History, Location, MediaQuery, and Web Locks.
//
// Supported subset types:
//   boolean, long, double, DOMString, DOMString?, DomEl, DomEl?,
//   AudioContext, AudioContext?, OscillatorNode, OscillatorNode?,
//   GainNode, GainNode?, StereoPannerNode, StereoPannerNode?,
//   AudioDestinationNode, AudioDestinationNode?, undefined, AbortHandle,
//   VoidCallback, FrameCallback, EventCallback, TargetEventCallback, StringCallback,
//   BoolCallback, StorageEventCallback, AsyncUnitCallback, AsyncStringCallback.
//
// Unsupported WebIDL constructs (mixin, partial, callback interface, dictionary, enum,
// typedef, namespace, includes, unions, variadic args, Promise<T>, any, object) are
// rejected atomically by `libs/jenevelle/codegen` with typed declaration diagnostics.

interface SeluneEnvTime {
  @js("() => typeof window !== \"undefined\" && typeof document !== \"undefined\"")
  boolean is_browser();

  @js("() => (typeof performance !== \"undefined\" && typeof performance.now === \"function\") ? performance.now() : Date.now()")
  double now_ms();

  @js("(cb, ms) => (typeof setTimeout === \"function\") ? Number(setTimeout(cb, ms)) : 0")
  long set_timeout(VoidCallback cb, long delay_ms);

  @js("(id) => { if (id > 0 && typeof clearTimeout === \"function\") clearTimeout(id); }")
  undefined clear_timeout(long timer_id);

  @js("(cb) => (typeof requestAnimationFrame === \"function\") ? Number(requestAnimationFrame(cb)) : 0")
  long request_animation_frame(FrameCallback cb);

  @js("(id) => { if (id > 0 && typeof cancelAnimationFrame === \"function\") cancelAnimationFrame(id); }")
  undefined cancel_animation_frame(long raf_id);

  @js("(cb) => { if (typeof queueMicrotask === \"function\") queueMicrotask(cb); else Promise.resolve().then(cb); }")
  undefined queue_microtask(VoidCallback cb);

  @js("() => typeof queueMicrotask === \"function\" || typeof Promise === \"function\"")
  boolean microtask_supported();

  @js("() => { try { if (typeof crypto !== \"undefined\" && typeof crypto.getRandomValues === \"function\") { const a = new Uint32Array(2); crypto.getRandomValues(a); return a[0].toString(16).padStart(8, \"0\") + a[1].toString(16).padStart(8, \"0\"); } } catch (_) {} return Math.floor(Math.random() * 0xffffffff).toString(16).padStart(8, \"0\") + Math.floor(Date.now() % 0xffffffff).toString(16).padStart(8, \"0\"); }")
  DOMString random_hex();
};

interface SeluneStorageLocks {
  @default("\"U\"")
  @js("(k) => { try { if (typeof window === \"undefined\" || !window.localStorage || typeof window.localStorage.getItem !== \"function\") return \"U\"; const v = window.localStorage.getItem(k); return v === null ? \"A\" : \"F:\" + v; } catch (_) { return \"D\"; } }")
  DOMString storage_read_tagged(DOMString key);

  @default("3")
  @js("(k, v) => { try { if (typeof window === \"undefined\" || !window.localStorage || typeof window.localStorage.setItem !== \"function\") return 3; window.localStorage.setItem(k, v); return 0; } catch (e) { const n = e && e.name ? String(e.name) : \"\"; return (n === \"QuotaExceededError\" || n === \"NS_ERROR_DOM_QUOTA_REACHED\") ? 1 : 2; } }")
  long storage_write_code(DOMString key, DOMString value);

  @default("3")
  @js("(k) => { try { if (typeof window === \"undefined\" || !window.localStorage || typeof window.localStorage.removeItem !== \"function\") return 3; window.localStorage.removeItem(k); return 0; } catch (_) { return 2; } }")
  long storage_remove_code(DOMString key);

  @default("-1")
  @js("() => { try { return (typeof window === \"undefined\" || !window.localStorage) ? -1 : window.localStorage.length; } catch (_) { return -1; } }")
  long storage_len();

  @js("(i) => { try { if (typeof window === \"undefined\" || !window.localStorage || i < 0) return \"\"; const k = window.localStorage.key(i); return k === null ? \"\" : \"F:\" + k; } catch (_) { return \"\"; } }")
  DOMString? storage_key(long index);

  @js("() => typeof window !== \"undefined\" && typeof navigator !== \"undefined\" && !!navigator.locks && typeof navigator.locks.request === \"function\"")
  boolean web_lock_supported();

  @js("(name, on_ok, on_err) => globalThis.__selune_web_rt.lockRequest(name, on_ok, on_err)")
  AbortHandle web_lock_request(DOMString name, AsyncUnitCallback cb);
};

interface SeluneDom {
  @js("() => globalThis.__selune_web_rt.alloc(typeof document !== \"undefined\" ? document.head : null)")
  DomEl? dom_head();

  @js("() => globalThis.__selune_web_rt.alloc(typeof document !== \"undefined\" ? document.body : null)")
  DomEl? dom_body();

  @js("(id) => globalThis.__selune_web_rt.alloc(typeof document !== \"undefined\" ? document.getElementById(id) : null)")
  DomEl? dom_get(DOMString id);

  @js("(id) => typeof document !== \"undefined\" && document.getElementById(id) !== null")
  boolean dom_exists(DOMString id);

  @js("(tag) => { try { return globalThis.__selune_web_rt.alloc(typeof document !== \"undefined\" ? document.createElement(tag) : null); } catch (_) { return 0; } }")
  DomEl? dom_create(DOMString tag);

  @js("(t) => { try { return globalThis.__selune_web_rt.alloc(typeof document !== \"undefined\" ? document.createTextNode(t) : null); } catch (_) { return 0; } }")
  DomEl? dom_create_text(DOMString text);

  @js("(h) => globalThis.__selune_web_rt.release(h)")
  undefined dom_release(DomEl el);

  @js("(h, t) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e) return false; e.textContent = t; return true; } catch (_) { return false; } }")
  boolean el_set_text(DomEl el, DOMString text);

  @js("(h) => { try { const e = globalThis.__selune_web_rt.get(h); return e && typeof e.textContent === \"string\" ? e.textContent : \"\"; } catch (_) { return \"\"; } }")
  DOMString el_get_text(DomEl el);

  @js("(h, c) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e) return false; e.className = c; return true; } catch (_) { return false; } }")
  boolean el_set_class(DomEl el, DOMString cls);

  @js("(h, n, v) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e || typeof e.setAttribute !== \"function\") return false; e.setAttribute(n, v); return true; } catch (_) { return false; } }")
  boolean el_set_attr(DomEl el, DOMString name, DOMString value);

  @js("(h, n) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e || typeof e.removeAttribute !== \"function\") return false; e.removeAttribute(n); return true; } catch (_) { return false; } }")
  boolean el_remove_attr(DomEl el, DOMString name);

  @js("(h, n) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e || typeof e.getAttribute !== \"function\") return \"\"; const v = e.getAttribute(n); return v === null ? \"\" : \"F:\" + v; } catch (_) { return \"\"; } }")
  DOMString? el_get_attr(DomEl el, DOMString name);

  @js("(h, n, v) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e) return false; e[n] = v; return true; } catch (_) { return false; } }")
  boolean el_set_prop_str(DomEl el, DOMString name, DOMString value);

  @js("(h, n) => { try { const e = globalThis.__selune_web_rt.get(h); return e && e[n] != null ? String(e[n]) : \"\"; } catch (_) { return \"\"; } }")
  DOMString el_get_prop_str(DomEl el, DOMString name);

  @js("(h, n, v) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e) return false; e[n] = v; return true; } catch (_) { return false; } }")
  boolean el_set_prop_bool(DomEl el, DOMString name, boolean value);

  @js("(h, n) => { try { const e = globalThis.__selune_web_rt.get(h); return !!(e && e[n]); } catch (_) { return false; } }")
  boolean el_get_prop_bool(DomEl el, DOMString name);

  @js("(p, c) => { try { const rt = globalThis.__selune_web_rt; const pe = rt.get(p); const ce = rt.get(c); if (!pe || !ce || typeof pe.appendChild !== \"function\") return false; pe.appendChild(ce); return true; } catch (_) { return false; } }")
  boolean el_append_child(DomEl parent, DomEl child);

  @js("(p, c, r) => { try { const rt = globalThis.__selune_web_rt; const pe = rt.get(p); const ce = rt.get(c); if (!pe || !ce || typeof pe.insertBefore !== \"function\") return false; const re = r > 0 ? rt.get(r) : null; if (r > 0 && !re) return false; pe.insertBefore(ce, re); return true; } catch (_) { return false; } }")
  boolean el_insert_before(DomEl parent, DomEl child, DomEl? reference);

  @js("(p, c) => { try { const rt = globalThis.__selune_web_rt; const pe = rt.get(p); const ce = rt.get(c); if (!pe || !ce || typeof pe.removeChild !== \"function\") return false; pe.removeChild(ce); return true; } catch (_) { return false; } }")
  boolean el_remove_child(DomEl parent, DomEl child);

  @js("(h) => { const rt = globalThis.__selune_web_rt; const e = rt.get(h); return rt.allocTemp(e ? e.parentElement : null); }")
  DomEl? el_parent(DomEl el);

  @js("(h) => { const e = globalThis.__selune_web_rt.get(h); return e && e.childNodes ? e.childNodes.length : 0; }")
  long el_child_count(DomEl el);

  @js("(h, i) => { const rt = globalThis.__selune_web_rt; const e = rt.get(h); return (e && e.childNodes && i >= 0 && i < e.childNodes.length) ? rt.alloc(e.childNodes[i]) : 0; }")
  DomEl? el_child_at(DomEl el, long index);

  @js("(h) => { const e = globalThis.__selune_web_rt.get(h); return e && typeof e.nodeType === \"number\" ? e.nodeType : 0; }")
  long el_node_type(DomEl el);

  @js("(h) => { const e = globalThis.__selune_web_rt.get(h); return e && typeof e.tagName === \"string\" ? e.tagName.toLowerCase() : \"\"; }")
  DOMString el_tag_name(DomEl el);

  @js("(h) => { const e = globalThis.__selune_web_rt.get(h); return !!(e && e.isConnected); }")
  boolean el_is_connected(DomEl el);

  @js("(h, id) => { const e = globalThis.__selune_web_rt.get(h); return !!(e && e.isConnected && typeof document !== \"undefined\" && document.getElementById(id) === e); }")
  boolean el_matches_doc_id(DomEl el, DOMString id);

  @default("\"[]\"")
  @js("(h) => { const e = globalThis.__selune_web_rt.get(h); if (!e || !e.attributes) return \"[]\"; const a = []; for (let i = 0; i < e.attributes.length; i++) a.push(e.attributes[i].name); return JSON.stringify(a); }")
  DOMString el_attr_names_json(DomEl el);

  @js("(a, b) => globalThis.__selune_web_rt.same(a, b)")
  boolean el_same(DomEl a, DomEl b);

  @js("(h) => globalThis.__selune_web_rt.canonical(h)")
  DomEl? el_canonical(DomEl el);

  @js("(h) => { try { const e = globalThis.__selune_web_rt.get(h); if (e && e.parentNode && typeof e.parentNode.removeChild === \"function\") e.parentNode.removeChild(e); } catch (_) {} }")
  undefined el_remove(DomEl el);

  @js("(h) => { try { const e = globalThis.__selune_web_rt.get(h); if (e && typeof e.click === \"function\") e.click(); } catch (_) {} }")
  undefined el_click(DomEl el);

  @js("(h) => { try { const e = globalThis.__selune_web_rt.get(h); if (e && typeof e.focus === \"function\") e.focus(); } catch (_) {} }")
  undefined el_focus(DomEl el);

  @js("(h) => { try { const e = globalThis.__selune_web_rt.get(h); if (e && typeof e.blur === \"function\") e.blur(); } catch (_) {} }")
  undefined el_blur(DomEl el);

  @js("(h, s, e2, b) => { const el = globalThis.__selune_web_rt.get(h); try { if (!el || typeof el.setSelectionRange !== \"function\") return false; el.setSelectionRange(s, e2, b ? \"backward\" : \"forward\"); return true; } catch (_) { return false; } }")
  boolean el_set_selection(DomEl el, long start, long end, boolean backward);

  @js("(h, s, e2, d) => { const el = globalThis.__selune_web_rt.get(h); try { if (!el || typeof el.setSelectionRange !== \"function\") return false; el.setSelectionRange(s, e2, d); return true; } catch (_) { return false; } }")
  boolean el_set_selection_dir(DomEl el, long start, long end, DOMString direction);

  @default("-1")
  @js("(h) => { const el = globalThis.__selune_web_rt.get(h); try { return el && typeof el.selectionStart === \"number\" ? el.selectionStart : -1; } catch (_) { return -1; } }")
  long el_get_selection_start(DomEl el);

  @default("-1")
  @js("(h) => { const el = globalThis.__selune_web_rt.get(h); try { return el && typeof el.selectionEnd === \"number\" ? el.selectionEnd : -1; } catch (_) { return -1; } }")
  long el_get_selection_end(DomEl el);

  @default("\"forward\"")
  @js("(h) => { const el = globalThis.__selune_web_rt.get(h); try { return el && typeof el.selectionDirection === \"string\" ? el.selectionDirection : \"forward\"; } catch (_) { return \"forward\"; } }")
  DOMString el_get_selection_direction(DomEl el);

  @js("(h, sm) => { try { const e = globalThis.__selune_web_rt.get(h); if (e && typeof e.scrollIntoView === \"function\") e.scrollIntoView({ behavior: sm ? \"smooth\" : \"instant\", block: \"nearest\" }); } catch (_) {} }")
  undefined el_scroll_into_view(DomEl el, boolean smooth);

  @js("(h) => { try { const e = globalThis.__selune_web_rt.get(h); if (!e || typeof e.getBoundingClientRect !== \"function\") return \"\"; const r = e.getBoundingClientRect(); return JSON.stringify({ x: r.x, y: r.y, width: r.width, height: r.height, top: r.top, left: r.left, right: r.right, bottom: r.bottom }); } catch (_) { return \"\"; } }")
  DOMString el_measure_rect_json(DomEl el);

  @js("(h) => { const e = globalThis.__selune_web_rt.get(h); try { if (!e || typeof e.showModal !== \"function\") return false; e.showModal(); return true; } catch (_) { return false; } }")
  boolean el_show_modal(DomEl el);

  @js("(h) => { const e = globalThis.__selune_web_rt.get(h); try { if (e && typeof e.close === \"function\") e.close(); } catch (_) {} }")
  undefined el_close_dialog(DomEl el);

  @js("(h) => { const e = globalThis.__selune_web_rt.get(h); try { if (!e || typeof e.showPopover !== \"function\") return false; e.showPopover(); return true; } catch (_) { return false; } }")
  boolean el_show_popover(DomEl el);

  @js("(h) => { const e = globalThis.__selune_web_rt.get(h); try { if (e && typeof e.hidePopover === \"function\") e.hidePopover(); } catch (_) {} }")
  undefined el_hide_popover(DomEl el);

  @js("() => globalThis.__selune_web_rt.allocTemp(typeof document !== \"undefined\" ? document.activeElement : null)")
  DomEl? doc_active_element();

  @js("(w, h) => { if (typeof document === \"undefined\") return 0; const c = document.createElement(\"canvas\"); c.width = w; c.height = h; return globalThis.__selune_web_rt.alloc(c); }")
  DomEl? canvas_create(long width, long height);

  @js("(h, w, ht) => { const e = globalThis.__selune_web_rt.get(h); if (!e) return false; e.width = w; e.height = ht; return true; }")
  boolean canvas_resize(DomEl el, long width, long height);
};

interface SeluneEventsHistory {
  @js("(h, t, cap, pas, cb) => globalThis.__selune_web_rt.addListener(h, t, cap, pas, cb)")
  long el_add_event_listener(DomEl el, DOMString event_type, boolean capture, boolean passive, EventCallback cb);

  @js("(t, cap, pas, cb) => globalThis.__selune_web_rt.addDocListener(t, cap, pas, cb)")
  long doc_add_event_listener(DOMString event_type, boolean capture, boolean passive, TargetEventCallback cb);

  @js("(id) => globalThis.__selune_web_rt.rmListener(id)")
  undefined el_remove_event_listener(long listener_id);

  @js("(x, y) => { if (typeof window !== \"undefined\" && typeof window.scrollTo === \"function\") window.scrollTo(x, y); }")
  undefined window_scroll_to(long x, long y);

  @js("(u) => { try { if (typeof history === \"undefined\" || typeof history.pushState !== \"function\") return false; history.pushState(null, \"\", u); return true; } catch (_) { return false; } }")
  boolean history_push_state(DOMString url);

  @js("(u) => { try { if (typeof history === \"undefined\" || typeof history.replaceState !== \"function\") return false; history.replaceState(null, \"\", u); return true; } catch (_) { return false; } }")
  boolean history_replace_state(DOMString url);

  @js("() => (typeof location !== \"undefined\" && typeof location.href === \"string\") ? location.href : \"\"")
  DOMString location_href();

  @js("() => (typeof location !== \"undefined\" && typeof location.origin === \"string\") ? location.origin : \"\"")
  DOMString location_origin();

  @js("(cb) => globalThis.__selune_web_rt.addPopstate(cb)")
  long window_on_popstate(StringCallback cb);

  @js("(cb) => globalThis.__selune_web_rt.addStorage(cb)")
  long window_on_storage(StorageEventCallback cb);

  @js("(id) => globalThis.__selune_web_rt.rmListener(id)")
  undefined window_remove_listener(long listener_id);

  @js("(q) => (typeof window !== \"undefined\" && typeof window.matchMedia === \"function\") ? !!window.matchMedia(q).matches : false")
  boolean media_query_matches(DOMString query);

  @js("(q, cb) => globalThis.__selune_web_rt.addMedia(q, cb)")
  long media_query_subscribe(DOMString query, BoolCallback cb);

  @js("(id) => globalThis.__selune_web_rt.rmListener(id)")
  undefined media_query_unsubscribe(long listener_id);
};

interface SeluneAudioBlob {
  @js("() => typeof window !== \"undefined\" && (typeof window.AudioContext === \"function\" || typeof window.webkitAudioContext === \"function\")")
  boolean audio_unlock_supported();

  @js("() => { try { const C = typeof window !== \"undefined\" ? (window.AudioContext || window.webkitAudioContext) : null; return typeof C === \"function\" ? globalThis.__selune_web_rt.allocTemp(new C()) : 0; } catch (_) { return 0; } }")
  AudioContext? audio_context_create();

  @js("(h) => { const c = globalThis.__selune_web_rt.get(h); return c && typeof c.state === \"string\" ? c.state : \"\"; }")
  DOMString audio_context_state(AudioContext ctx);

  @js("(h) => { const c = globalThis.__selune_web_rt.get(h); return c && typeof c.currentTime === \"number\" ? c.currentTime : 0; }")
  double audio_context_current_time(AudioContext ctx);

  @js("(h) => { const c = globalThis.__selune_web_rt.get(h); return c && c.destination ? globalThis.__selune_web_rt.allocTemp(c.destination) : 0; }")
  AudioDestinationNode? audio_context_destination(AudioContext ctx);

  @js("(h, on_ok, on_err) => globalThis.__selune_web_rt.resumeAudio(h, on_ok, on_err)")
  AbortHandle audio_context_resume(AudioContext ctx, AsyncUnitCallback cb);

  @js("(h) => { try { const c = globalThis.__selune_web_rt.get(h); return c && typeof c.createOscillator === \"function\" ? globalThis.__selune_web_rt.allocTemp(c.createOscillator()) : 0; } catch (_) { return 0; } }")
  OscillatorNode? audio_context_create_oscillator(AudioContext ctx);

  @js("(h) => { try { const c = globalThis.__selune_web_rt.get(h); return c && typeof c.createGain === \"function\" ? globalThis.__selune_web_rt.allocTemp(c.createGain()) : 0; } catch (_) { return 0; } }")
  GainNode? audio_context_create_gain(AudioContext ctx);

  @js("(h) => { try { const c = globalThis.__selune_web_rt.get(h); return c && typeof c.createStereoPanner === \"function\" ? globalThis.__selune_web_rt.allocTemp(c.createStereoPanner()) : 0; } catch (_) { return 0; } }")
  StereoPannerNode? audio_context_create_stereo_panner(AudioContext ctx);

  @js("(h, f) => { try { const o = globalThis.__selune_web_rt.get(h); if (!o || !o.frequency) return false; o.frequency.value = f; return true; } catch (_) { return false; } }")
  boolean oscillator_set_frequency(OscillatorNode osc, double freq_hz);

  @js("(h, v) => { try { const g = globalThis.__selune_web_rt.get(h); if (!g || !g.gain) return false; g.gain.value = v; return true; } catch (_) { return false; } }")
  boolean gain_set_value(GainNode gain, double value);

  @js("(h, p) => { try { const n = globalThis.__selune_web_rt.get(h); if (!n || !n.pan) return false; n.pan.value = p; return true; } catch (_) { return false; } }")
  boolean stereo_panner_set_pan(StereoPannerNode panner, double pan);

  @js("(a, b) => { try { const rt = globalThis.__selune_web_rt; const oa = rt.get(a); const db = rt.get(b); if (!oa || !db || typeof oa.connect !== \"function\") return false; oa.connect(db); return true; } catch (_) { return false; } }")
  boolean oscillator_connect_gain(OscillatorNode osc, GainNode dst);

  @js("(a, b) => { try { const rt = globalThis.__selune_web_rt; const ga = rt.get(a); const db = rt.get(b); if (!ga || !db || typeof ga.connect !== \"function\") return false; ga.connect(db); return true; } catch (_) { return false; } }")
  boolean gain_connect_panner(GainNode gain, StereoPannerNode dst);

  @js("(a, b) => { try { const rt = globalThis.__selune_web_rt; const ga = rt.get(a); const db = rt.get(b); if (!ga || !db || typeof ga.connect !== \"function\") return false; ga.connect(db); return true; } catch (_) { return false; } }")
  boolean gain_connect_destination(GainNode gain, AudioDestinationNode dst);

  @js("(a, b) => { try { const rt = globalThis.__selune_web_rt; const pa = rt.get(a); const db = rt.get(b); if (!pa || !db || typeof pa.connect !== \"function\") return false; pa.connect(db); return true; } catch (_) { return false; } }")
  boolean panner_connect_destination(StereoPannerNode panner, AudioDestinationNode dst);

  @js("(h) => { try { const o = globalThis.__selune_web_rt.get(h); if (!o || typeof o.start !== \"function\") return false; o.start(); return true; } catch (_) { return false; } }")
  boolean oscillator_start(OscillatorNode osc);

  @js("(h, w) => { try { const o = globalThis.__selune_web_rt.get(h); if (!o || typeof o.stop !== \"function\") return false; o.stop(w); return true; } catch (_) { return false; } }")
  boolean oscillator_stop_at(OscillatorNode osc, double when_sec);

  @js("(h) => globalThis.__selune_web_rt.release(h)")
  undefined audio_context_release(AudioContext ctx);

  @js("(h) => globalThis.__selune_web_rt.release(h)")
  undefined oscillator_release(OscillatorNode osc);

  @js("(h) => globalThis.__selune_web_rt.release(h)")
  undefined gain_release(GainNode gain);

  @js("(h) => globalThis.__selune_web_rt.release(h)")
  undefined stereo_panner_release(StereoPannerNode panner);

  @js("(h) => globalThis.__selune_web_rt.release(h)")
  undefined audio_destination_release(AudioDestinationNode dst);

  @js("(content, mime) => { try { if (typeof Blob !== \"function\" || typeof URL === \"undefined\" || typeof URL.createObjectURL !== \"function\") return \"\"; return URL.createObjectURL(new Blob([content], { type: mime })); } catch (_) { return \"\"; } }")
  DOMString blob_create_url(DOMString content, DOMString mime_type);

  @js("(url) => { try { if (url && typeof URL !== \"undefined\" && typeof URL.revokeObjectURL === \"function\") URL.revokeObjectURL(url); } catch (_) {} }")
  undefined blob_revoke_url(DOMString url);

  @js("(name, on_ok, on_err) => globalThis.__selune_web_rt.readFileText(name, on_ok, on_err)")
  AbortHandle file_read_text_async(DOMString name, AsyncStringCallback cb);
};
