// GENERATED FILE — DO NOT EDIT BY HAND.
// Source: libs/jenevelle/idl/jenevelle.webidl | Generator: libs/jenevelle/codegen
// Strict CSP static ES module: zero dynamic codegen or inline script (SWB2-001..006).

export const BRIDGE_MODULE = "selune.web.v2";
export const ABI_VERSION = 2;
export const ABI_VERSION_STRING = "selune.web.v2/2";
export const ABI_MANIFEST_DIGEST = "ca73ea231aafd3eb8b15943ed4944a8f7fd887fb468704743d90d567252a5f2d";
export const IMPORTED_STRING_CONSTANTS = "_";
export const STRING_MODES = Object.freeze({ FAST: "js-string-builtins", BASELINE: "chunked-utf16" });

const WASM_GC_PROBE = new Uint8Array([0,97,115,109,1,0,0,0,1,3,1,95,0]);
const JS_STR_DIFF_PROBE = new Uint8Array([0,97,115,109,1,0,0,0,1,4,1,96,0,0,2,23,1,14,119,97,115,109,58,106,115,45,115,116,114,105,110,103,4,99,97,115,116,0,0]);
const JS_STR_EXEC_PROBE = new Uint8Array([0,97,115,109,1,0,0,0,1,6,1,96,1,111,1,127,2,25,1,14,119,97,115,109,58,106,115,45,115,116,114,105,110,103,6,108,101,110,103,116,104,0,0,7,7,1,3,108,101,110,0,0]);

export class SeluneBridgeError extends Error {
  constructor(code, message, details = null) {
    super(message);
    this.name = "SeluneBridgeError";
    this.code = code;
    this.details = details;
  }
}

function isCspError(err) {
  const m = String(err && err.message ? err.message : err || "");
  return /content[- ]security[- ]policy|wasm-unsafe-eval|unsafe-eval|wasm code generation disallowed|blocked by csp|violates.*csp/i.test(m);
}

function classifyLoadError(err) {
  if (err instanceof SeluneBridgeError) return err;
  if (isCspError(err)) return new SeluneBridgeError("CspBlocked", String(err.message || err));
  if (err instanceof WebAssembly.CompileError) return new SeluneBridgeError("CompileError", String(err.message || err));
  if (err instanceof WebAssembly.LinkError) return new SeluneBridgeError("LinkError", String(err.message || err));
  return new SeluneBridgeError("StartError", String(err && err.message ? err.message : err));
}

export function probeWasmGc() {
  try {
    return typeof WebAssembly === "object" && typeof WebAssembly.validate === "function" && WebAssembly.validate(WASM_GC_PROBE);
  } catch (_) {
    return false;
  }
}

export function probeJsStringBuiltins() {
  try {
    if (typeof WebAssembly !== "object" || typeof WebAssembly.validate !== "function") return { supported: false, reason: "no_wasm" };
    const opts = { builtins: ["js-string"] };
    if (!(WebAssembly.validate(JS_STR_DIFF_PROBE) === true && WebAssembly.validate(JS_STR_DIFF_PROBE, opts) === false)) {
      return { supported: false, reason: "diff_probe_negative" };
    }
    const mod = new WebAssembly.Module(JS_STR_EXEC_PROBE, opts);
    const inst = new WebAssembly.Instance(mod, {});
    const sample = "a\u0000\uD83D\uDE00\uD800";
    if (inst.exports.len(sample) !== 5) return { supported: false, reason: "exec_probe_mismatch" };
    return { supported: true, reason: "verified" };
  } catch (err) {
    if (isCspError(err)) throw new SeluneBridgeError("CspBlocked", String(err.message || err));
    return { supported: false, reason: "exec_probe_failed" };
  }
}

let nextInstId = 1;

export function createWasmBridgeInstance(options = {}) {
  const id = nextInstId++;
  const state = {
    id,
    abiVersion: ABI_VERSION,
    abiDigest: ABI_MANIFEST_DIGEST,
    maxStringUnits: options.maxStringUnits ?? 1048576,
    chunkUnits: Math.max(2, options.chunkUnits ?? 4096),
    maxHandles: Math.max(1, options.maxHandles ?? 65536),
    generationLimit: Math.max(1, options.generationLimit ?? 2147483647),
    handshakeOk: false,
    abiError: null,
    disposed: false,
    stringMode: STRING_MODES.BASELINE,
    slots: [null],
    freeSlots: [],
    primary: new WeakMap(),
    liveHandles: 0,
    retiredSlots: 0,
    strs: new Map(),
    nextStr: 1,
    strTx: new Map(),
    nextTx: 1,
    listeners: new Map(),
    nextLid: 1,
    asyncOps: new Map(),
    nextAid: 1,
    timers: new Map(),
    nextTid: 1,
    rafs: new Map(),
    nextRid: 1,
    files: options.files ?? null,
  };

  const ok = (inst) => !state.disposed && state.handshakeOk && inst === state.id;
  const putStr = (s) => {
    const str = String(s);
    if (str.length > state.maxStringUnits) return -1;
    const sid = state.nextStr++;
    state.strs.set(sid, str);
    return sid;
  };
  const takeStr = (sid) => {
    if (sid <= 0) return sid === 0 ? "" : null;
    const s = state.strs.get(sid);
    if (s === undefined) return null;
    state.strs.delete(sid);
    return s;
  };
  const dropStr = (sid) => { if (sid > 0) state.strs.delete(sid); };

  const rt = {
    alloc(el, temp = false) {
      if (state.disposed || !el) return 0;
      let s = 0;
      while (state.freeSlots.length > 0) {
        const cand = state.freeSlots.pop();
        const e = state.slots[cand];
        if (e && !e.alive && !e.retired) { s = cand; break; }
      }
      if (s === 0) {
        if (state.slots.length > state.maxHandles) return 0;
        s = state.slots.length;
        state.slots.push({ alive: true, retired: false, gen: 1, val: el, temp });
      } else {
        const e = state.slots[s];
        e.alive = true; e.val = el; e.temp = temp;
      }
      state.liveHandles++;
      if (!temp && typeof el === "object" && !state.primary.has(el)) state.primary.set(el, s);
      return s;
    },
    allocTemp(el) { return rt.alloc(el, true); },
    get(h) {
      if (state.disposed || h <= 0 || h >= state.slots.length) return null;
      const e = state.slots[h];
      return e && e.alive ? e.val : null;
    },
    canonical(h) {
      const el = rt.get(h);
      return el && typeof el === "object" ? (state.primary.get(el) || 0) : 0;
    },
    same(a, b) {
      const ea = rt.get(a), eb = rt.get(b);
      return ea !== null && ea === eb;
    },
    release(h) {
      if (h <= 0 || h >= state.slots.length) return;
      const e = state.slots[h];
      if (!e || !e.alive) return;
      const el = e.val;
      e.alive = false;
      e.val = null;
      if (e.gen < state.generationLimit) { e.gen++; state.freeSlots.push(h); }
      else { e.retired = true; state.retiredSlots++; }
      state.liveHandles--;
      if (el && typeof el === "object" && state.primary.get(el) === h) state.primary.delete(el);
    },
    genOf(h) {
      const e = h > 0 && h < state.slots.length ? state.slots[h] : null;
      return e && e.alive ? e.gen : 0;
    },
    retain(h) {
      if (state.disposed || h <= 0 || h >= state.slots.length) return 0;
      const e = state.slots[h];
      if (!e || !e.alive) return 0;
      e.temp = false;
      if (e.val && typeof e.val === "object" && !state.primary.has(e.val)) state.primary.set(e.val, h);
      return h;
    },
    releaseTemp(h, expectedGen) {
      if (h <= 0 || h >= state.slots.length) return;
      const e = state.slots[h];
      if (e && e.alive && e.temp && (expectedGen === undefined || e.gen === expectedGen)) rt.release(h);
    },
    setTimeout(cb, ms) {
      if (state.disposed || typeof setTimeout !== "function") return 0;
      const tid = state.nextTid++;
      const raw = setTimeout(() => {
        state.timers.delete(tid);
        if (!state.disposed) cb();
      }, ms);
      state.timers.set(tid, raw);
      return tid;
    },
    clearTimeout(id) {
      const raw = state.timers.get(id);
      if (raw !== undefined) {
        state.timers.delete(id);
        if (typeof clearTimeout === "function") clearTimeout(raw);
      }
    },
    reqRaf(cb) {
      if (state.disposed || typeof requestAnimationFrame !== "function") return 0;
      const rid = state.nextRid++;
      const raw = requestAnimationFrame((ts) => {
        state.rafs.delete(rid);
        if (!state.disposed) cb(ts);
      });
      state.rafs.set(rid, raw);
      return rid;
    },
    cancelRaf(id) {
      const raw = state.rafs.get(id);
      if (raw !== undefined) {
        state.rafs.delete(id);
        if (typeof cancelAnimationFrame === "function") cancelAnimationFrame(raw);
      }
    },
    queueMicrotask(cb) {
      if (state.disposed) return;
      const run = () => { if (!state.disposed) cb(); };
      if (typeof queueMicrotask === "function") queueMicrotask(run);
      else if (typeof Promise === "function") Promise.resolve().then(run);
    },
    normEvent(ev) {
      const t = ev && ev.target ? ev.target : null;
      return JSON.stringify({
        type: ev && ev.type ? String(ev.type) : "",
        key: ev && typeof ev.key === "string" ? ev.key : "",
        code: ev && typeof ev.code === "string" ? ev.code : "",
        ctrl: !!(ev && ev.ctrlKey), alt: !!(ev && ev.altKey),
        shift: !!(ev && ev.shiftKey), meta: !!(ev && ev.metaKey),
        repeat: !!(ev && ev.repeat), composing: !!(ev && ev.isComposing),
        defaultPrevented: !!(ev && ev.defaultPrevented),
        clientX: ev && typeof ev.clientX === "number" ? ev.clientX : 0,
        clientY: ev && typeof ev.clientY === "number" ? ev.clientY : 0,
        button: ev && typeof ev.button === "number" ? ev.button : 0,
        buttons: ev && typeof ev.buttons === "number" ? ev.buttons : 0,
        pointerId: ev && typeof ev.pointerId === "number" ? ev.pointerId : 0,
        value: t && typeof t.value === "string" ? t.value : "",
        selectionStart: t && typeof t.selectionStart === "number" ? t.selectionStart : -1,
        selectionEnd: t && typeof t.selectionEnd === "number" ? t.selectionEnd : -1,
        detail: ev && ev.detail != null ? (typeof ev.detail === "string" ? ev.detail : JSON.stringify(ev.detail)) : ""
      });
    },
    addListener(h, type, cap, pas, cb) {
      const e = rt.get(h);
      if (!e || typeof e.addEventListener !== "function") return 0;
      const lid = state.nextLid++;
      let active = true;
      const fn = (ev) => {
        if (!active || state.disposed) return;
        const prevent = cb(rt.normEvent(ev));
        if (!pas && prevent && ev && typeof ev.preventDefault === "function") ev.preventDefault();
      };
      e.addEventListener(type, fn, { capture: !!cap, passive: !!pas });
      state.listeners.set(lid, () => { active = false; e.removeEventListener(type, fn, { capture: !!cap }); });
      return lid;
    },
    addDocListener(type, cap, pas, cb) {
      if (typeof document === "undefined" || typeof document.addEventListener !== "function") return 0;
      const lid = state.nextLid++;
      let active = true;
      const fn = (ev) => {
        if (!active || state.disposed) return;
        const th = rt.allocTemp(ev && ev.target ? ev.target : null);
        const thGen = rt.genOf(th);
        let prevent = false;
        try { prevent = cb(th, rt.normEvent(ev)); } finally { rt.releaseTemp(th, thGen); }
        if (!pas && prevent && ev && typeof ev.preventDefault === "function") ev.preventDefault();
      };
      document.addEventListener(type, fn, { capture: !!cap, passive: !!pas });
      state.listeners.set(lid, () => { active = false; document.removeEventListener(type, fn, { capture: !!cap }); });
      return lid;
    },
    rmListener(lid) {
      const rm = state.listeners.get(lid);
      if (rm) { state.listeners.delete(lid); try { rm(); } catch (_) {} }
    },
    addPopstate(cb) {
      if (typeof window === "undefined" || typeof window.addEventListener !== "function") return 0;
      const lid = state.nextLid++;
      let active = true;
      const fn = () => { if (active && !state.disposed) cb(typeof location !== "undefined" ? String(location.href || "") : ""); };
      window.addEventListener("popstate", fn);
      state.listeners.set(lid, () => { active = false; window.removeEventListener("popstate", fn); });
      return lid;
    },
    addStorage(cb) {
      if (typeof window === "undefined" || typeof window.addEventListener !== "function") return 0;
      const lid = state.nextLid++;
      let active = true;
      const fn = (ev) => { if (active && !state.disposed) cb(ev && ev.key != null ? String(ev.key) : "", ev && ev.newValue != null ? "F:" + String(ev.newValue) : "A"); };
      window.addEventListener("storage", fn);
      state.listeners.set(lid, () => { active = false; window.removeEventListener("storage", fn); });
      return lid;
    },
    addMedia(q, cb) {
      if (typeof window === "undefined" || typeof window.matchMedia !== "function") return 0;
      const mql = window.matchMedia(q);
      const lid = state.nextLid++;
      let active = true;
      const fn = (ev) => { if (active && !state.disposed) cb(!!ev.matches); };
      mql.addEventListener("change", fn);
      state.listeners.set(lid, () => { active = false; mql.removeEventListener("change", fn); });
      return lid;
    },
    regAsync(cancelFn) {
      if (state.disposed || typeof cancelFn !== "function") return 0;
      const aid = state.nextAid++;
      state.asyncOps.set(aid, cancelFn);
      return aid;
    },
    cancelAsync(aid) {
      const fn = state.asyncOps.get(aid);
      if (fn) { state.asyncOps.delete(aid); try { fn(); } catch (_) {} }
    },
    lockRequest(name, onOk, onErr) {
      if (typeof window === "undefined" || typeof navigator === "undefined" || !navigator.locks || typeof navigator.locks.request !== "function") {
        onErr(0, "web_lock_request"); return () => {};
      }
      const ac = typeof AbortController === "function" ? new AbortController() : null;
      let done = false;
      navigator.locks.request(name, ac ? { signal: ac.signal } : {}, () => {
        if (!done && !state.disposed) { done = true; onOk(); }
      }).catch((err) => {
        if (!done && !state.disposed) { done = true; onErr(err && err.name === "AbortError" ? 1 : 2, err ? String(err.message || err) : "lock_error"); }
      });
      return () => { if (!done) { done = true; if (ac) ac.abort(); } };
    },
    resumeAudio(h, onOk, onErr) {
      const ctx = rt.get(h);
      if (!ctx || typeof ctx.resume !== "function") { onErr(0, "audio_context_resume"); return () => {}; }
      let done = false;
      try {
        Promise.resolve(ctx.resume()).then(
          () => { if (!done && !state.disposed) { done = true; onOk(); } },
          (err) => { if (!done && !state.disposed) { done = true; onErr(2, err ? String(err.message || err) : "audio_unlock_rejected"); } }
        );
      } catch (err) { done = true; onErr(2, err ? String(err.message || err) : "audio_unlock_rejected"); }
      return () => { done = true; };
    },
    readFileText(name, onOk, onErr) {
      if (typeof window === "undefined" || typeof FileReader !== "function") { onErr(0, "file_read_text_async"); return () => {}; }
      const f = state.files && typeof state.files.get === "function" ? state.files.get(name) : null;
      if (!f) { onErr(2, "NotFound:" + name); return () => {}; }
      let done = false;
      Promise.resolve(f.text()).then(
        (txt) => { if (!done && !state.disposed) { done = true; onOk(String(txt)); } },
        (err) => { if (!done && !state.disposed) { done = true; onErr(2, err ? String(err.message || err) : "file_read_error"); } }
      );
      return () => { done = true; };
    },
    get files() { return state.files; }
  };

  const dispose = () => {
    if (state.disposed) return;
    state.disposed = true;
    for (const raw of [...state.timers.values()]) { try { if (typeof clearTimeout === "function") clearTimeout(raw); } catch (_) {} }
    state.timers.clear();
    for (const raw of [...state.rafs.values()]) { try { if (typeof cancelAnimationFrame === "function") cancelAnimationFrame(raw); } catch (_) {} }
    state.rafs.clear();
    for (const rm of [...state.listeners.values()]) { try { rm(); } catch (_) {} }
    state.listeners.clear();
    for (const c of [...state.asyncOps.values()]) { try { c(); } catch (_) {} }
    state.asyncOps.clear();
    for (let i = 1; i < state.slots.length; i++) rt.release(i);
    state.freeSlots.length = 0;
    state.strs.clear();
    state.strTx.clear();
    state.liveHandles = 0;
  };

  const bridgeImports = Object.assign(Object.create(null), {
    bridge_handshake(expectedAbi, stringModeCode) {
      if (state.disposed) return -2;
      if (typeof expectedAbi !== "number" || !Number.isInteger(expectedAbi) || expectedAbi !== state.abiVersion) {
        state.abiError = new SeluneBridgeError("AbiMismatch", "ABI version mismatch: expected " + String(expectedAbi) + ", host has " + state.abiVersion, { expected: expectedAbi, actual: state.abiVersion });
        return -Math.max(1, state.abiVersion);
      }
      state.stringMode = stringModeCode === 1 ? STRING_MODES.FAST : STRING_MODES.BASELINE;
      state.handshakeOk = true;
      return state.id;
    },
    bridge_dispose(inst) { if (inst === state.id) dispose(); },
    handle_release(inst, h) { if (inst === state.id) rt.release(h); },
    handle_retain(inst, h) { return ok(inst) ? rt.retain(h) : 0; },
    cancel_async(inst, aid) { if (inst === state.id) rt.cancelAsync(aid); },
    str_drop(inst, sid) { if (inst === state.id) dropStr(sid); },
    str_intern_js(inst, jsStr) {
      if (state.disposed || inst !== state.id) return -2;
      return putStr(jsStr);
    },
    str_take_js(inst, sid) {
      if (state.disposed || inst !== state.id) return "";
      const s = takeStr(sid);
      return s === null ? "" : s;
    },
    str_buf_begin_write(inst, total) {
      if (state.disposed || inst !== state.id) return -2;
      if (total < 0 || total > state.maxStringUnits) return -1;
      const txId = state.nextTx++;
      state.strTx.set(txId, { kind: "w", buf: new Uint16Array(total) });
      return txId;
    },
    str_buf_write_pack2(inst, txId, off, count, packed) {
      if (state.disposed || inst !== state.id) return -2;
      const tx = state.strTx.get(txId);
      if (!tx || tx.kind !== "w" || off < 0 || count < 1 || count > 2 || off + count > tx.buf.length) return -3;
      tx.buf[off] = packed & 0xFFFF;
      if (count === 2) tx.buf[off + 1] = (packed >>> 16) & 0xFFFF;
      return 0;
    },
    str_buf_finish_write(inst, txId) {
      if (state.disposed || inst !== state.id) return -2;
      const tx = state.strTx.get(txId);
      if (!tx || tx.kind !== "w") return -3;
      state.strTx.delete(txId);
      try {
        const b = tx.buf, n = b.length;
        if (n === 0) return putStr("");
        const c = state.chunkUnits;
        if (n <= c) return putStr(String.fromCharCode.apply(null, b));
        let out = "";
        for (let o = 0; o < n; o += c) out += String.fromCharCode.apply(null, b.subarray(o, o + c < n ? o + c : n));
        return putStr(out);
      } catch (_) { return -4; }
    },
    str_buf_abort_write(inst, txId) { if (inst === state.id) state.strTx.delete(txId); },
    str_buf_begin_read(inst, sid) {
      if (state.disposed || inst !== state.id) return -2;
      const s = takeStr(sid);
      if (s === null) return -3;
      if (s.length > state.maxStringUnits) return -1;
      const txId = state.nextTx++;
      state.strTx.set(txId, { kind: "r", str: s, len: s.length });
      return txId;
    },
    str_buf_read_len(inst, txId) {
      if (state.disposed || inst !== state.id) return -2;
      const tx = state.strTx.get(txId);
      return tx && tx.kind === "r" ? tx.len : -3;
    },
    str_buf_read_pack2(inst, txId, off) {
      if (state.disposed || inst !== state.id) return 0;
      const tx = state.strTx.get(txId);
      if (!tx || tx.kind !== "r" || off < 0 || off >= tx.len) return 0;
      const u0 = tx.str.charCodeAt(off);
      const u1 = off + 1 < tx.len ? tx.str.charCodeAt(off + 1) : 0;
      return (u0 | (u1 << 16)) | 0;
    },
    str_buf_finish_read(inst, txId) { if (inst === state.id) state.strTx.delete(txId); },
    is_browser(inst) {
      if (!ok(inst)) return false;
      return !!(() => typeof window !== "undefined" && typeof document !== "undefined")();
    },
    now_ms(inst) {
      if (!ok(inst)) return 0;
      return Number((() => (typeof performance !== "undefined" && typeof performance.now === "function") ? performance.now() : Date.now())()) || 0;
    },
    set_timeout(inst, a0, a1) {
      if (!ok(inst)) return 0;
      return (((cb, ms) => rt.setTimeout(cb, ms))(a0, a1)) | 0;
    },
    clear_timeout(inst, a0) {
      if (!ok(inst)) return undefined;
      ((id) => rt.clearTimeout(id))(a0);
    },
    request_animation_frame(inst, a0) {
      if (!ok(inst)) return 0;
      return (((cb) => rt.reqRaf(cb))(a0)) | 0;
    },
    cancel_animation_frame(inst, a0) {
      if (!ok(inst)) return undefined;
      ((id) => rt.cancelRaf(id))(a0);
    },
    queue_microtask(inst, a0) {
      if (!ok(inst)) return undefined;
      ((cb) => rt.queueMicrotask(cb))(a0);
    },
    microtask_supported(inst) {
      if (!ok(inst)) return false;
      return !!(() => typeof queueMicrotask === "function" || typeof Promise === "function")();
    },
    random_hex(inst) {
      if (!ok(inst)) return 0;
      const res = (() => { try { if (typeof crypto !== "undefined" && typeof crypto.getRandomValues === "function") { const a = new Uint32Array(2); crypto.getRandomValues(a); return a[0].toString(16).padStart(8, "0") + a[1].toString(16).padStart(8, "0"); } } catch (_) {} return Math.floor(Math.random() * 0xffffffff).toString(16).padStart(8, "0") + Math.floor(Date.now() % 0xffffffff).toString(16).padStart(8, "0"); })();
      return putStr(res == null ? "" : String(res));
    },
    storage_read_tagged(inst, a0) {
      if (!ok(inst)) return putStr("U");
      const s0 = takeStr(a0);
      const res = ((k) => { try { if (typeof window === "undefined" || !window.localStorage || typeof window.localStorage.getItem !== "function") return "U"; const v = window.localStorage.getItem(k); return v === null ? "A" : "F:" + v; } catch (_) { return "D"; } })(s0 ?? "");
      return putStr(res == null ? "" : String(res));
    },
    storage_write_code(inst, a0, a1) {
      if (!ok(inst)) return 3;
      const s0 = takeStr(a0);
      const s1 = takeStr(a1);
      return (((k, v) => { try { if (typeof window === "undefined" || !window.localStorage || typeof window.localStorage.setItem !== "function") return 3; window.localStorage.setItem(k, v); return 0; } catch (e) { const n = e && e.name ? String(e.name) : ""; return (n === "QuotaExceededError" || n === "NS_ERROR_DOM_QUOTA_REACHED") ? 1 : 2; } })(s0 ?? "", s1 ?? "")) | 0;
    },
    storage_remove_code(inst, a0) {
      if (!ok(inst)) return 3;
      const s0 = takeStr(a0);
      return (((k) => { try { if (typeof window === "undefined" || !window.localStorage || typeof window.localStorage.removeItem !== "function") return 3; window.localStorage.removeItem(k); return 0; } catch (_) { return 2; } })(s0 ?? "")) | 0;
    },
    storage_len(inst) {
      if (!ok(inst)) return -1;
      return ((() => { try { return (typeof window === "undefined" || !window.localStorage) ? -1 : window.localStorage.length; } catch (_) { return -1; } })()) | 0;
    },
    storage_key(inst, a0) {
      if (!ok(inst)) return 0;
      const res = ((i) => { try { if (typeof window === "undefined" || !window.localStorage || i < 0) return ""; const k = window.localStorage.key(i); return k === null ? "" : "F:" + k; } catch (_) { return ""; } })(a0);
      return putStr(res == null ? "" : String(res));
    },
    web_lock_supported(inst) {
      if (!ok(inst)) return false;
      return !!(() => typeof window !== "undefined" && typeof navigator !== "undefined" && !!navigator.locks && typeof navigator.locks.request === "function")();
    },
    web_lock_request(inst, a0, onOk, onErr) {
      if (!ok(inst)) return 0;
      const s0 = takeStr(a0);
      const cancel = ((name, on_ok, on_err) => rt.lockRequest(name, on_ok, on_err))(s0 ?? "", () => onOk(), (c, m) => { const sid = putStr(String(m ?? "")); try { onErr(c | 0, sid); } finally { dropStr(sid); } });
      return rt.regAsync(cancel);
    },
    dom_head(inst) {
      if (!ok(inst)) return 0;
      return ((() => rt.alloc(typeof document !== "undefined" ? document.head : null))()) | 0;
    },
    dom_body(inst) {
      if (!ok(inst)) return 0;
      return ((() => rt.alloc(typeof document !== "undefined" ? document.body : null))()) | 0;
    },
    dom_get(inst, a0) {
      if (!ok(inst)) return 0;
      const s0 = takeStr(a0);
      return (((id) => rt.alloc(typeof document !== "undefined" ? document.getElementById(id) : null))(s0 ?? "")) | 0;
    },
    dom_exists(inst, a0) {
      if (!ok(inst)) return false;
      const s0 = takeStr(a0);
      return !!((id) => typeof document !== "undefined" && document.getElementById(id) !== null)(s0 ?? "");
    },
    dom_create(inst, a0) {
      if (!ok(inst)) return 0;
      const s0 = takeStr(a0);
      return (((tag) => { try { return rt.alloc(typeof document !== "undefined" ? document.createElement(tag) : null); } catch (_) { return 0; } })(s0 ?? "")) | 0;
    },
    dom_create_text(inst, a0) {
      if (!ok(inst)) return 0;
      const s0 = takeStr(a0);
      return (((t) => { try { return rt.alloc(typeof document !== "undefined" ? document.createTextNode(t) : null); } catch (_) { return 0; } })(s0 ?? "")) | 0;
    },
    dom_release(inst, a0) {
      if (!ok(inst)) return undefined;
      ((h) => rt.release(h))(a0);
    },
    el_set_text(inst, a0, a1) {
      if (!ok(inst)) return false;
      const s1 = takeStr(a1);
      return !!((h, t) => { try { const e = rt.get(h); if (!e) return false; e.textContent = t; return true; } catch (_) { return false; } })(a0, s1 ?? "");
    },
    el_get_text(inst, a0) {
      if (!ok(inst)) return 0;
      const res = ((h) => { try { const e = rt.get(h); return e && typeof e.textContent === "string" ? e.textContent : ""; } catch (_) { return ""; } })(a0);
      return putStr(res == null ? "" : String(res));
    },
    el_set_class(inst, a0, a1) {
      if (!ok(inst)) return false;
      const s1 = takeStr(a1);
      return !!((h, c) => { try { const e = rt.get(h); if (!e) return false; e.className = c; return true; } catch (_) { return false; } })(a0, s1 ?? "");
    },
    el_set_attr(inst, a0, a1, a2) {
      if (!ok(inst)) return false;
      const s1 = takeStr(a1);
      const s2 = takeStr(a2);
      return !!((h, n, v) => { try { const e = rt.get(h); if (!e || typeof e.setAttribute !== "function") return false; e.setAttribute(n, v); return true; } catch (_) { return false; } })(a0, s1 ?? "", s2 ?? "");
    },
    el_remove_attr(inst, a0, a1) {
      if (!ok(inst)) return false;
      const s1 = takeStr(a1);
      return !!((h, n) => { try { const e = rt.get(h); if (!e || typeof e.removeAttribute !== "function") return false; e.removeAttribute(n); return true; } catch (_) { return false; } })(a0, s1 ?? "");
    },
    el_get_attr(inst, a0, a1) {
      if (!ok(inst)) return 0;
      const s1 = takeStr(a1);
      const res = ((h, n) => { try { const e = rt.get(h); if (!e || typeof e.getAttribute !== "function") return ""; const v = e.getAttribute(n); return v === null ? "" : "F:" + v; } catch (_) { return ""; } })(a0, s1 ?? "");
      return putStr(res == null ? "" : String(res));
    },
    el_set_prop_str(inst, a0, a1, a2) {
      if (!ok(inst)) return false;
      const s1 = takeStr(a1);
      const s2 = takeStr(a2);
      return !!((h, n, v) => { try { const e = rt.get(h); if (!e) return false; e[n] = v; return true; } catch (_) { return false; } })(a0, s1 ?? "", s2 ?? "");
    },
    el_get_prop_str(inst, a0, a1) {
      if (!ok(inst)) return 0;
      const s1 = takeStr(a1);
      const res = ((h, n) => { try { const e = rt.get(h); return e && e[n] != null ? String(e[n]) : ""; } catch (_) { return ""; } })(a0, s1 ?? "");
      return putStr(res == null ? "" : String(res));
    },
    el_set_prop_bool(inst, a0, a1, a2) {
      if (!ok(inst)) return false;
      const s1 = takeStr(a1);
      return !!((h, n, v) => { try { const e = rt.get(h); if (!e) return false; e[n] = v; return true; } catch (_) { return false; } })(a0, s1 ?? "", a2);
    },
    el_get_prop_bool(inst, a0, a1) {
      if (!ok(inst)) return false;
      const s1 = takeStr(a1);
      return !!((h, n) => { try { const e = rt.get(h); return !!(e && e[n]); } catch (_) { return false; } })(a0, s1 ?? "");
    },
    el_append_child(inst, a0, a1) {
      if (!ok(inst)) return false;
      return !!((p, c) => { try { const pe = rt.get(p); const ce = rt.get(c); if (!pe || !ce || typeof pe.appendChild !== "function") return false; pe.appendChild(ce); return true; } catch (_) { return false; } })(a0, a1);
    },
    el_insert_before(inst, a0, a1, a2) {
      if (!ok(inst)) return false;
      return !!((p, c, r) => { try { const pe = rt.get(p); const ce = rt.get(c); if (!pe || !ce || typeof pe.insertBefore !== "function") return false; const re = r > 0 ? rt.get(r) : null; if (r > 0 && !re) return false; pe.insertBefore(ce, re); return true; } catch (_) { return false; } })(a0, a1, a2);
    },
    el_remove_child(inst, a0, a1) {
      if (!ok(inst)) return false;
      return !!((p, c) => { try { const pe = rt.get(p); const ce = rt.get(c); if (!pe || !ce || typeof pe.removeChild !== "function") return false; pe.removeChild(ce); return true; } catch (_) { return false; } })(a0, a1);
    },
    el_parent(inst, a0) {
      if (!ok(inst)) return 0;
      return (((h) => { const e = rt.get(h); return rt.allocTemp(e ? e.parentElement : null); })(a0)) | 0;
    },
    el_child_count(inst, a0) {
      if (!ok(inst)) return 0;
      return (((h) => { const e = rt.get(h); return e && e.childNodes ? e.childNodes.length : 0; })(a0)) | 0;
    },
    el_child_at(inst, a0, a1) {
      if (!ok(inst)) return 0;
      return (((h, i) => { const e = rt.get(h); return (e && e.childNodes && i >= 0 && i < e.childNodes.length) ? rt.alloc(e.childNodes[i]) : 0; })(a0, a1)) | 0;
    },
    el_node_type(inst, a0) {
      if (!ok(inst)) return 0;
      return (((h) => { const e = rt.get(h); return e && typeof e.nodeType === "number" ? e.nodeType : 0; })(a0)) | 0;
    },
    el_tag_name(inst, a0) {
      if (!ok(inst)) return 0;
      const res = ((h) => { const e = rt.get(h); return e && typeof e.tagName === "string" ? e.tagName.toLowerCase() : ""; })(a0);
      return putStr(res == null ? "" : String(res));
    },
    el_is_connected(inst, a0) {
      if (!ok(inst)) return false;
      return !!((h) => { const e = rt.get(h); return !!(e && e.isConnected); })(a0);
    },
    el_matches_doc_id(inst, a0, a1) {
      if (!ok(inst)) return false;
      const s1 = takeStr(a1);
      return !!((h, id) => { const e = rt.get(h); return !!(e && e.isConnected && typeof document !== "undefined" && document.getElementById(id) === e); })(a0, s1 ?? "");
    },
    el_attr_names_json(inst, a0) {
      if (!ok(inst)) return putStr("[]");
      const res = ((h) => { const e = rt.get(h); if (!e || !e.attributes) return "[]"; const a = []; for (let i = 0; i < e.attributes.length; i++) a.push(e.attributes[i].name); return JSON.stringify(a); })(a0);
      return putStr(res == null ? "" : String(res));
    },
    el_same(inst, a0, a1) {
      if (!ok(inst)) return false;
      return !!((a, b) => rt.same(a, b))(a0, a1);
    },
    el_canonical(inst, a0) {
      if (!ok(inst)) return 0;
      return (((h) => rt.canonical(h))(a0)) | 0;
    },
    el_remove(inst, a0) {
      if (!ok(inst)) return undefined;
      ((h) => { try { const e = rt.get(h); if (e && e.parentNode && typeof e.parentNode.removeChild === "function") e.parentNode.removeChild(e); } catch (_) {} })(a0);
    },
    el_click(inst, a0) {
      if (!ok(inst)) return undefined;
      ((h) => { try { const e = rt.get(h); if (e && typeof e.click === "function") e.click(); } catch (_) {} })(a0);
    },
    el_focus(inst, a0) {
      if (!ok(inst)) return undefined;
      ((h) => { try { const e = rt.get(h); if (e && typeof e.focus === "function") e.focus(); } catch (_) {} })(a0);
    },
    el_blur(inst, a0) {
      if (!ok(inst)) return undefined;
      ((h) => { try { const e = rt.get(h); if (e && typeof e.blur === "function") e.blur(); } catch (_) {} })(a0);
    },
    el_set_selection(inst, a0, a1, a2, a3) {
      if (!ok(inst)) return false;
      return !!((h, s, e2, b) => { const el = rt.get(h); try { if (!el || typeof el.setSelectionRange !== "function") return false; el.setSelectionRange(s, e2, b ? "backward" : "forward"); return true; } catch (_) { return false; } })(a0, a1, a2, a3);
    },
    el_set_selection_dir(inst, a0, a1, a2, a3) {
      if (!ok(inst)) return false;
      const s3 = takeStr(a3);
      return !!((h, s, e2, d) => { const el = rt.get(h); try { if (!el || typeof el.setSelectionRange !== "function") return false; el.setSelectionRange(s, e2, d); return true; } catch (_) { return false; } })(a0, a1, a2, s3 ?? "");
    },
    el_get_selection_start(inst, a0) {
      if (!ok(inst)) return -1;
      return (((h) => { const el = rt.get(h); try { return el && typeof el.selectionStart === "number" ? el.selectionStart : -1; } catch (_) { return -1; } })(a0)) | 0;
    },
    el_get_selection_end(inst, a0) {
      if (!ok(inst)) return -1;
      return (((h) => { const el = rt.get(h); try { return el && typeof el.selectionEnd === "number" ? el.selectionEnd : -1; } catch (_) { return -1; } })(a0)) | 0;
    },
    el_get_selection_direction(inst, a0) {
      if (!ok(inst)) return putStr("forward");
      const res = ((h) => { const el = rt.get(h); try { return el && typeof el.selectionDirection === "string" ? el.selectionDirection : "forward"; } catch (_) { return "forward"; } })(a0);
      return putStr(res == null ? "" : String(res));
    },
    el_scroll_into_view(inst, a0, a1) {
      if (!ok(inst)) return undefined;
      ((h, sm) => { try { const e = rt.get(h); if (e && typeof e.scrollIntoView === "function") e.scrollIntoView({ behavior: sm ? "smooth" : "instant", block: "nearest" }); } catch (_) {} })(a0, a1);
    },
    el_measure_rect_json(inst, a0) {
      if (!ok(inst)) return 0;
      const res = ((h) => { try { const e = rt.get(h); if (!e || typeof e.getBoundingClientRect !== "function") return ""; const r = e.getBoundingClientRect(); return JSON.stringify({ x: r.x, y: r.y, width: r.width, height: r.height, top: r.top, left: r.left, right: r.right, bottom: r.bottom }); } catch (_) { return ""; } })(a0);
      return putStr(res == null ? "" : String(res));
    },
    el_show_modal(inst, a0) {
      if (!ok(inst)) return false;
      return !!((h) => { const e = rt.get(h); try { if (!e || typeof e.showModal !== "function") return false; e.showModal(); return true; } catch (_) { return false; } })(a0);
    },
    el_close_dialog(inst, a0) {
      if (!ok(inst)) return undefined;
      ((h) => { const e = rt.get(h); try { if (e && typeof e.close === "function") e.close(); } catch (_) {} })(a0);
    },
    el_show_popover(inst, a0) {
      if (!ok(inst)) return false;
      return !!((h) => { const e = rt.get(h); try { if (!e || typeof e.showPopover !== "function") return false; e.showPopover(); return true; } catch (_) { return false; } })(a0);
    },
    el_hide_popover(inst, a0) {
      if (!ok(inst)) return undefined;
      ((h) => { const e = rt.get(h); try { if (e && typeof e.hidePopover === "function") e.hidePopover(); } catch (_) {} })(a0);
    },
    doc_active_element(inst) {
      if (!ok(inst)) return 0;
      return ((() => rt.allocTemp(typeof document !== "undefined" ? document.activeElement : null))()) | 0;
    },
    canvas_create(inst, a0, a1) {
      if (!ok(inst)) return 0;
      return (((w, h) => { if (typeof document === "undefined") return 0; const c = document.createElement("canvas"); c.width = w; c.height = h; return rt.alloc(c); })(a0, a1)) | 0;
    },
    canvas_resize(inst, a0, a1, a2) {
      if (!ok(inst)) return false;
      return !!((h, w, ht) => { const e = rt.get(h); if (!e) return false; e.width = w; e.height = ht; return true; })(a0, a1, a2);
    },
    el_add_event_listener(inst, a0, a1, a2, a3, a4) {
      if (!ok(inst)) return 0;
      const s1 = takeStr(a1);
      return (((h, t, cap, pas, cb) => rt.addListener(h, t, cap, pas, cb))(a0, s1 ?? "", a2, a3, (raw) => { const sid = putStr(raw); try { return !!a4(sid); } finally { dropStr(sid); } })) | 0;
    },
    doc_add_event_listener(inst, a0, a1, a2, a3) {
      if (!ok(inst)) return 0;
      const s0 = takeStr(a0);
      return (((t, cap, pas, cb) => rt.addDocListener(t, cap, pas, cb))(s0 ?? "", a1, a2, (th, raw) => { const sid = putStr(raw); try { return !!a3(th | 0, sid); } finally { dropStr(sid); } })) | 0;
    },
    el_remove_event_listener(inst, a0) {
      if (!ok(inst)) return undefined;
      ((id) => rt.rmListener(id))(a0);
    },
    window_scroll_to(inst, a0, a1) {
      if (!ok(inst)) return undefined;
      ((x, y) => { if (typeof window !== "undefined" && typeof window.scrollTo === "function") window.scrollTo(x, y); })(a0, a1);
    },
    history_push_state(inst, a0) {
      if (!ok(inst)) return false;
      const s0 = takeStr(a0);
      return !!((u) => { try { if (typeof history === "undefined" || typeof history.pushState !== "function") return false; history.pushState(null, "", u); return true; } catch (_) { return false; } })(s0 ?? "");
    },
    history_replace_state(inst, a0) {
      if (!ok(inst)) return false;
      const s0 = takeStr(a0);
      return !!((u) => { try { if (typeof history === "undefined" || typeof history.replaceState !== "function") return false; history.replaceState(null, "", u); return true; } catch (_) { return false; } })(s0 ?? "");
    },
    location_href(inst) {
      if (!ok(inst)) return 0;
      const res = (() => (typeof location !== "undefined" && typeof location.href === "string") ? location.href : "")();
      return putStr(res == null ? "" : String(res));
    },
    location_origin(inst) {
      if (!ok(inst)) return 0;
      const res = (() => (typeof location !== "undefined" && typeof location.origin === "string") ? location.origin : "")();
      return putStr(res == null ? "" : String(res));
    },
    window_on_popstate(inst, a0) {
      if (!ok(inst)) return 0;
      return (((cb) => rt.addPopstate(cb))((s) => { const sid = putStr(s); try { a0(sid); } finally { dropStr(sid); } })) | 0;
    },
    window_on_storage(inst, a0) {
      if (!ok(inst)) return 0;
      return (((cb) => rt.addStorage(cb))((k, v) => { const ks = putStr(k), vs = putStr(v); try { a0(ks, vs); } finally { dropStr(ks); dropStr(vs); } })) | 0;
    },
    window_remove_listener(inst, a0) {
      if (!ok(inst)) return undefined;
      ((id) => rt.rmListener(id))(a0);
    },
    media_query_matches(inst, a0) {
      if (!ok(inst)) return false;
      const s0 = takeStr(a0);
      return !!((q) => (typeof window !== "undefined" && typeof window.matchMedia === "function") ? !!window.matchMedia(q).matches : false)(s0 ?? "");
    },
    media_query_subscribe(inst, a0, a1) {
      if (!ok(inst)) return 0;
      const s0 = takeStr(a0);
      return (((q, cb) => rt.addMedia(q, cb))(s0 ?? "", a1)) | 0;
    },
    media_query_unsubscribe(inst, a0) {
      if (!ok(inst)) return undefined;
      ((id) => rt.rmListener(id))(a0);
    },
    audio_unlock_supported(inst) {
      if (!ok(inst)) return false;
      return !!(() => typeof window !== "undefined" && (typeof window.AudioContext === "function" || typeof window.webkitAudioContext === "function"))();
    },
    audio_context_create(inst) {
      if (!ok(inst)) return 0;
      return ((() => { try { const C = typeof window !== "undefined" ? (window.AudioContext || window.webkitAudioContext) : null; return typeof C === "function" ? rt.allocTemp(new C()) : 0; } catch (_) { return 0; } })()) | 0;
    },
    audio_context_state(inst, a0) {
      if (!ok(inst)) return 0;
      const res = ((h) => { const c = rt.get(h); return c && typeof c.state === "string" ? c.state : ""; })(a0);
      return putStr(res == null ? "" : String(res));
    },
    audio_context_current_time(inst, a0) {
      if (!ok(inst)) return 0;
      return Number(((h) => { const c = rt.get(h); return c && typeof c.currentTime === "number" ? c.currentTime : 0; })(a0)) || 0;
    },
    audio_context_destination(inst, a0) {
      if (!ok(inst)) return 0;
      return (((h) => { const c = rt.get(h); return c && c.destination ? rt.allocTemp(c.destination) : 0; })(a0)) | 0;
    },
    audio_context_resume(inst, a0, onOk, onErr) {
      if (!ok(inst)) return 0;
      const cancel = ((h, on_ok, on_err) => rt.resumeAudio(h, on_ok, on_err))(a0, () => onOk(), (c, m) => { const sid = putStr(String(m ?? "")); try { onErr(c | 0, sid); } finally { dropStr(sid); } });
      return rt.regAsync(cancel);
    },
    audio_context_create_oscillator(inst, a0) {
      if (!ok(inst)) return 0;
      return (((h) => { try { const c = rt.get(h); return c && typeof c.createOscillator === "function" ? rt.allocTemp(c.createOscillator()) : 0; } catch (_) { return 0; } })(a0)) | 0;
    },
    audio_context_create_gain(inst, a0) {
      if (!ok(inst)) return 0;
      return (((h) => { try { const c = rt.get(h); return c && typeof c.createGain === "function" ? rt.allocTemp(c.createGain()) : 0; } catch (_) { return 0; } })(a0)) | 0;
    },
    audio_context_create_stereo_panner(inst, a0) {
      if (!ok(inst)) return 0;
      return (((h) => { try { const c = rt.get(h); return c && typeof c.createStereoPanner === "function" ? rt.allocTemp(c.createStereoPanner()) : 0; } catch (_) { return 0; } })(a0)) | 0;
    },
    oscillator_set_frequency(inst, a0, a1) {
      if (!ok(inst)) return false;
      return !!((h, f) => { try { const o = rt.get(h); if (!o || !o.frequency) return false; o.frequency.value = f; return true; } catch (_) { return false; } })(a0, a1);
    },
    gain_set_value(inst, a0, a1) {
      if (!ok(inst)) return false;
      return !!((h, v) => { try { const g = rt.get(h); if (!g || !g.gain) return false; g.gain.value = v; return true; } catch (_) { return false; } })(a0, a1);
    },
    stereo_panner_set_pan(inst, a0, a1) {
      if (!ok(inst)) return false;
      return !!((h, p) => { try { const n = rt.get(h); if (!n || !n.pan) return false; n.pan.value = p; return true; } catch (_) { return false; } })(a0, a1);
    },
    oscillator_connect_gain(inst, a0, a1) {
      if (!ok(inst)) return false;
      return !!((a, b) => { try { const oa = rt.get(a); const db = rt.get(b); if (!oa || !db || typeof oa.connect !== "function") return false; oa.connect(db); return true; } catch (_) { return false; } })(a0, a1);
    },
    gain_connect_panner(inst, a0, a1) {
      if (!ok(inst)) return false;
      return !!((a, b) => { try { const ga = rt.get(a); const db = rt.get(b); if (!ga || !db || typeof ga.connect !== "function") return false; ga.connect(db); return true; } catch (_) { return false; } })(a0, a1);
    },
    gain_connect_destination(inst, a0, a1) {
      if (!ok(inst)) return false;
      return !!((a, b) => { try { const ga = rt.get(a); const db = rt.get(b); if (!ga || !db || typeof ga.connect !== "function") return false; ga.connect(db); return true; } catch (_) { return false; } })(a0, a1);
    },
    panner_connect_destination(inst, a0, a1) {
      if (!ok(inst)) return false;
      return !!((a, b) => { try { const pa = rt.get(a); const db = rt.get(b); if (!pa || !db || typeof pa.connect !== "function") return false; pa.connect(db); return true; } catch (_) { return false; } })(a0, a1);
    },
    oscillator_start(inst, a0) {
      if (!ok(inst)) return false;
      return !!((h) => { try { const o = rt.get(h); if (!o || typeof o.start !== "function") return false; o.start(); return true; } catch (_) { return false; } })(a0);
    },
    oscillator_stop_at(inst, a0, a1) {
      if (!ok(inst)) return false;
      return !!((h, w) => { try { const o = rt.get(h); if (!o || typeof o.stop !== "function") return false; o.stop(w); return true; } catch (_) { return false; } })(a0, a1);
    },
    audio_context_release(inst, a0) {
      if (!ok(inst)) return undefined;
      ((h) => rt.release(h))(a0);
    },
    oscillator_release(inst, a0) {
      if (!ok(inst)) return undefined;
      ((h) => rt.release(h))(a0);
    },
    gain_release(inst, a0) {
      if (!ok(inst)) return undefined;
      ((h) => rt.release(h))(a0);
    },
    stereo_panner_release(inst, a0) {
      if (!ok(inst)) return undefined;
      ((h) => rt.release(h))(a0);
    },
    audio_destination_release(inst, a0) {
      if (!ok(inst)) return undefined;
      ((h) => rt.release(h))(a0);
    },
    blob_create_url(inst, a0, a1) {
      if (!ok(inst)) return 0;
      const s0 = takeStr(a0);
      const s1 = takeStr(a1);
      const res = ((content, mime) => { try { if (typeof Blob !== "function" || typeof URL === "undefined" || typeof URL.createObjectURL !== "function") return ""; return URL.createObjectURL(new Blob([content], { type: mime })); } catch (_) { return ""; } })(s0 ?? "", s1 ?? "");
      return putStr(res == null ? "" : String(res));
    },
    blob_revoke_url(inst, a0) {
      if (!ok(inst)) return undefined;
      const s0 = takeStr(a0);
      ((url) => { try { if (url && typeof URL !== "undefined" && typeof URL.revokeObjectURL === "function") URL.revokeObjectURL(url); } catch (_) {} })(s0 ?? "");
    },
    file_read_text_async(inst, a0, onOk, onErr) {
      if (!ok(inst)) return 0;
      const s0 = takeStr(a0);
      const cancel = ((name, on_ok, on_err) => rt.readFileText(name, on_ok, on_err))(s0 ?? "", (v) => { const sid = putStr(String(v)); try { onOk(sid); } finally { dropStr(sid); } }, (c, m) => { const sid = putStr(String(m ?? "")); try { onErr(c | 0, sid); } finally { dropStr(sid); } });
      return rt.regAsync(cancel);
    },
  });

  const importObject = Object.assign(Object.create(null), {
    [BRIDGE_MODULE]: bridgeImports,
    "moonbit:ffi": Object.assign(Object.create(null), { make_closure: (fn, env) => fn.bind(null, env) }),
  });

  return {
    id,
    abiVersion: state.abiVersion,
    abiDigest: state.abiDigest,
    importObject,
    dispose,
    putStr,
    takeStr,
    get abiError() { return state.abiError; },
    get disposed() { return state.disposed; },
    get liveHandles() { return state.liveHandles; },
    get retiredSlots() { return state.retiredSlots; },
    get liveListeners() { return state.listeners.size; },
    get liveAsyncOps() { return state.asyncOps.size; },
    get liveTimers() { return state.timers.size; },
    get liveRafs() { return state.rafs.size; },
    get liveStrings() { return state.strs.size; },
    get liveTransfers() { return state.strTx.size; },
  };
}

function isWasmMime(ct) {
  return typeof ct === "string" && ct.split(";")[0].trim().toLowerCase() === "application/wasm";
}

export async function loadSeluneWasmGc(options = {}) {
  if (!probeWasmGc()) throw new SeluneBridgeError("WasmGcUnsupported", "Host does not support Wasm-GC");
  let stringMode;
  if (options.forceStringMode === STRING_MODES.FAST || options.forceStringMode === STRING_MODES.BASELINE) {
    stringMode = options.forceStringMode;
  } else {
    const probe = probeJsStringBuiltins();
    stringMode = probe.supported ? STRING_MODES.FAST : STRING_MODES.BASELINE;
  }
  const url = stringMode === STRING_MODES.FAST ? options.fastUrl : options.baselineUrl;
  if (!url) throw new SeluneBridgeError("StartupFailure", "Missing artifact URL for " + stringMode);
  const compileOptions = stringMode === STRING_MODES.FAST ? { builtins: ["js-string"], importedStringConstants: IMPORTED_STRING_CONSTANTS } : undefined;
  const bridge = createWasmBridgeInstance(options);
  const fetchFn = options.fetchFn ?? fetch;
  let res;
  try { res = await fetchFn(url); } catch (err) {
    bridge.dispose();
    throw new SeluneBridgeError("HttpError", "Fetch failed: " + String(err && err.message ? err.message : err));
  }
  if (!res || !res.ok) {
    bridge.dispose();
    throw new SeluneBridgeError("HttpError", "HTTP " + (res ? res.status : 0), { status: res ? res.status : 0 });
  }
  const ct = res.headers && typeof res.headers.get === "function" ? res.headers.get("content-type") : "";
  const canStream = !options.forceBuffered && typeof WebAssembly.instantiateStreaming === "function" && isWasmMime(ct) && !res.bodyUsed && res.body != null;
  const fallbackReason = canStream ? null : (options.forceBuffered ? "forced_buffered" : (typeof WebAssembly.instantiateStreaming !== "function" ? "no_instantiate_streaming" : (!isWasmMime(ct) ? "non_wasm_mime" : "unreadable_body")));
  let instantiated;
  try {
    if (canStream) {
      instantiated = compileOptions ? await WebAssembly.instantiateStreaming(Promise.resolve(res), bridge.importObject, compileOptions) : await WebAssembly.instantiateStreaming(Promise.resolve(res), bridge.importObject);
    } else {
      const bytes = await res.arrayBuffer();
      instantiated = compileOptions ? await WebAssembly.instantiate(bytes, bridge.importObject, compileOptions) : await WebAssembly.instantiate(bytes, bridge.importObject);
    }
  } catch (err) {
    bridge.dispose();
    throw classifyLoadError(err);
  }
  const instance = instantiated.instance;
  if (options.abiVersion !== undefined && (typeof options.abiVersion !== "number" || !Number.isInteger(options.abiVersion) || options.abiVersion !== ABI_VERSION)) {
    bridge.dispose();
    throw new SeluneBridgeError("AbiMismatch", "Caller abiVersion " + String(options.abiVersion) + " != host " + ABI_VERSION, { expected: ABI_VERSION, actual: options.abiVersion });
  }
  if (typeof instance.exports.selune_abi_version !== "function") {
    bridge.dispose();
    throw new SeluneBridgeError("AbiMismatch", "Missing mandatory selune_abi_version export");
  }
  const modAbi = instance.exports.selune_abi_version();
  if (typeof modAbi !== "number" || !Number.isInteger(modAbi) || modAbi !== ABI_VERSION) {
    bridge.dispose();
    throw new SeluneBridgeError("AbiMismatch", "ABI version mismatch before start: module " + String(modAbi) + " != host " + ABI_VERSION, { expected: ABI_VERSION, actual: modAbi });
  }
  const hostDigest = ABI_MANIFEST_DIGEST.toLowerCase();
  if (options.abiDigest != null && String(options.abiDigest).toLowerCase() !== hostDigest) {
    bridge.dispose();
    throw new SeluneBridgeError("AbiMismatch", "Caller abiDigest != host " + hostDigest, { expected: hostDigest, actual: String(options.abiDigest).toLowerCase() });
  }
  if (typeof instance.exports.selune_abi_digest_word !== "function") {
    bridge.dispose();
    throw new SeluneBridgeError("AbiMismatch", "Missing mandatory selune_abi_digest_word export");
  }
  let modDigest = "";
  for (let wi = 0; wi < 8; wi++) {
    modDigest += (instance.exports.selune_abi_digest_word(wi) >>> 0).toString(16).padStart(8, "0");
  }
  if (modDigest !== hostDigest) {
    bridge.dispose();
    throw new SeluneBridgeError("AbiMismatch", "ABI digest mismatch before start: module " + modDigest + " != host " + hostDigest, { expected: hostDigest, actual: modDigest });
  }
  const startFn = typeof instance.exports._start === "function" ? instance.exports._start : (typeof instance.exports.selune_start === "function" ? instance.exports.selune_start : null);
  if (startFn) {
    try { startFn(); } catch (err) {
      const abiErr = bridge.abiError;
      bridge.dispose();
      throw abiErr || classifyLoadError(err);
    }
  }
  if (bridge.abiError) {
    const abiErr = bridge.abiError;
    bridge.dispose();
    throw abiErr;
  }
  return {
    instance,
    exports: instance.exports,
    bridge,
    stringMode,
    loadPath: canStream ? "streaming" : "buffered",
    fallbackReason,
    dispose: () => bridge.dispose(),
  };
}
