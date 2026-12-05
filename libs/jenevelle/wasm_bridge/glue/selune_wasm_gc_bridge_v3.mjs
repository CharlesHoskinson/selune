// GENERATED FILE — DO NOT EDIT BY HAND.
// Generator: libs/jenevelle/codegen (ABI v3, SWB3-003..007, zero game logic).
export const BRIDGE_MODULE = "selune.web.v3";
export const ABI_VERSION = 3;
export const ABI_VERSION_STRING = "selune.web.v3/3";
export const ABI_DIGEST_DOMAIN = "selune.web.v3/abi-manifest";
export const ABI_MANIFEST_DIGEST = "53f9f56ef69046de266225634df7b70c90a01b874f35e39f51c3e94f87f28846";
export const MAX_GLUE_BROTLI_BYTES = 16384;
const WASM_GC_PROBE = new Uint8Array([0,97,115,109,1,0,0,0,1,3,1,95,0]);
const JS_STR_PROBE = new Uint8Array([0,97,115,109,1,0,0,0,1,6,1,96,1,111,1,127,2,25,1,14,119,97,115,109,58,106,115,45,115,116,114,105,110,103,6,108,101,110,103,116,104,0,0,7,7,1,3,108,101,110,0,0]);
const TD = new TextDecoder();
export class SeluneBridgeV3Error extends Error {
  constructor(code, msg) { super(msg); this.name = "SeluneBridgeV3Error"; this.code = code; }
}
export function probeWasmGc() {
  try { return typeof WebAssembly === "object" && WebAssembly.validate(WASM_GC_PROBE); } catch (_) { return false; }
}
export function probeJsStringBuiltins() {
  try {
    const opts = { builtins: ["js-string"] };
    const inst = new WebAssembly.Instance(new WebAssembly.Module(JS_STR_PROBE, opts), {});
    return inst.exports.len("a\u0000\uD83D\uDE00\uD800") === 5;
  } catch (_) { return false; }
}
let nextInst = 1;
export function createBridgeV3(opts = {}) {
  const id = nextInst++;
  const maxH = Math.max(1, opts.maxHandles ?? 65536);
  const s = {
    id, ok: false, dead: false, mem: null, ab: null, u8: null, f32: null, u32: null,
    aBase: 0, aLen: 0, slots: [null], free: [], listeners: new Map(), nextL: 1,
    rafs: new Map(), nextR: 1, aborts: new Map(), nextA: 1, workers: new Set(),
  };
  const live = (inst) => !s.dead && s.ok && inst === s.id;
  const alloc = (v) => {
    if (s.dead || v == null) return 0;
    let h = s.free.length ? s.free.pop() : 0;
    if (!h) { if (s.slots.length > maxH) return 0; h = s.slots.length; s.slots.push({ a: true, g: 1, v }); }
    else { const e = s.slots[h]; e.a = true; e.v = v; }
    return h;
  };
  const get = (h) => (!s.dead && h > 0 && h < s.slots.length && s.slots[h].a) ? s.slots[h].v : null;
  const rel = (h) => {
    if (h <= 0 || h >= s.slots.length) return;
    const e = s.slots[h];
    if (!e || !e.a) return;
    e.a = false; e.v = null; e.g++; s.free.push(h);
  };
  const views = () => {
    if (!s.mem) return false;
    if (s.ab !== s.mem.buffer) {
      s.ab = s.mem.buffer; s.u8 = new Uint8Array(s.ab); s.f32 = new Float32Array(s.ab); s.u32 = new Uint32Array(s.ab);
    }
    return true;
  };
  const checkSlice = (off, len, align = 1) =>
    views() && off >= s.aBase && len >= 0 && off + len <= s.aBase + s.aLen &&
    off + len <= s.u8.byteLength && (align <= 1 || ((off | len) & (align - 1)) === 0);
  const readUtf8 = (off, len) => checkSlice(off, len) ? TD.decode(new Uint8Array(s.ab, off, len)) : null;
  const sameOriginUrl = (u) => {
    try {
      const base = typeof location !== "undefined" ? location.href : "https://local.invalid/";
      const parsed = new URL(u, base);
      return parsed.origin === new URL(base).origin ? parsed.href : null;
    } catch (_) { return null; }
  };
  const dispose = () => {
    if (s.dead) return;
    s.dead = true; s.ok = false;
    for (const r of s.rafs.values()) { if (typeof cancelAnimationFrame === "function") cancelAnimationFrame(r); }
    s.rafs.clear();
    for (const [el, ev, fn] of s.listeners.values()) { try { el.removeEventListener(ev, fn); } catch (_) {} }
    s.listeners.clear();
    for (const ac of s.aborts.values()) { try { ac.abort(); } catch (_) {} }
    s.aborts.clear();
    for (const w of s.workers) { try { w.terminate(); } catch (_) {} }
    s.workers.clear();
    for (let i = 1; i < s.slots.length; i++) { s.slots[i].a = false; s.slots[i].v = null; }
    s.ab = s.u8 = s.f32 = s.u32 = s.mem = null; s.aBase = s.aLen = 0;
  };
  const wrapAsync = (p, onOk, onErr) => {
    const aid = s.nextA++; const ac = typeof AbortController === "function" ? new AbortController() : { abort() {}, signal: undefined };
    s.aborts.set(aid, ac);
    Promise.resolve(p).then((v) => { if (!s.dead && s.aborts.delete(aid) && onOk) onOk(v); }, (e) => { if (!s.dead && s.aborts.delete(aid) && onErr) onErr(String(e?.message || e)); });
    return aid;
  };
  const paramOf = (node, pid) => !node ? null : (pid === 0 ? node.gain : pid === 1 ? node.frequency : pid === 2 ? node.Q : pid === 3 ? node.playbackRate : pid === 4 ? node.positionX : pid === 5 ? node.positionY : pid === 6 ? node.positionZ : null);
  const imports = {
    bridge_handshake_v3: (inst, ver) => (!s.dead && inst === s.id && ver === ABI_VERSION) ? (s.ok = true, 1) : 0,
    bridge_dispose_v3: (inst) => { if (inst === s.id) dispose(); },
    handle_retain_v3: (inst, h) => live(inst) && get(h) ? h : 0,
    handle_release_v3: (inst, h) => { if (live(inst)) rel(h); },
    arena_register: (inst, base, len) => {
      if (!live(inst) || base < 0 || len <= 0 || len > 16777216 || !views() || base + len > s.u8.byteLength) return -1;
      s.aBase = base; s.aLen = len; return 0;
    },
    canvas_get_context_webgl2: (inst, ch, stencil) => {
      if (!live(inst)) return 0;
      const c = get(ch); if (!c || typeof c.getContext !== "function") return 0;
      return alloc(c.getContext("webgl2", { antialias: false, alpha: false, depth: true, stencil: !!stencil, preserveDrawingBuffer: false, powerPreference: "high-performance" }));
    },
    canvas_set_size: (inst, ch, w, h) => { const c = live(inst) ? get(ch) : null; if (!c || w <= 0 || h <= 0) return -1; c.width = w; c.height = h; return 0; },
    canvas_get_rect: (inst, ch, dstOff) => {
      const c = live(inst) ? get(ch) : null; if (!c || !checkSlice(dstOff, 16, 4)) return -1;
      const r = c.getBoundingClientRect(); const f = dstOff >>> 2;
      s.f32[f] = r.left; s.f32[f + 1] = r.top; s.f32[f + 2] = r.width; s.f32[f + 3] = r.height; return 0;
    },
    canvas_request_pointer_lock: (inst, ch) => { const c = live(inst) ? get(ch) : null; if (!c || !c.requestPointerLock) return -1; try { c.requestPointerLock(); return 0; } catch (_) { return -2; } },
    canvas_exit_pointer_lock: (inst) => { if (live(inst) && typeof document !== "undefined" && document.exitPointerLock) document.exitPointerLock(); },
    canvas_pointer_lock_active: (inst, ch) => (live(inst) && typeof document !== "undefined" && document.pointerLockElement === get(ch)) ? 1 : 0,
    offscreen_canvas_create: (inst, w, h) => (live(inst) && typeof OffscreenCanvas === "function") ? alloc(new OffscreenCanvas(w, h)) : 0,
    offscreen_canvas_transfer: (inst, ch) => { const c = live(inst) ? get(ch) : null; return (c && c.transferControlToOffscreen) ? alloc(c.transferControlToOffscreen()) : 0; },
    canvas_add_pointer_listener: (inst, ch, evCode, cb) => {
      const el = live(inst) ? get(ch) : null; const ev = ["pointerdown","pointerup","pointermove","pointercancel"][evCode];
      if (!el || !ev) return 0;
      const fn = (e) => { if (!s.dead) cb(e.button | 0, e.clientX || 0, e.clientY || 0, e.movementX || 0, e.movementY || 0, e.isTrusted ? 1 : 0); };
      el.addEventListener(ev, fn); const lid = s.nextL++; s.listeners.set(lid, [el, ev, fn]); return lid;
    },
    canvas_add_key_listener: (inst, _ch, evCode, cb) => {
      const ev = ["keydown","keyup","blur"][evCode];
      if (!live(inst) || !ev || typeof window === "undefined") return 0;
      const fn = (e) => { if (!s.dead) cb(e.keyCode | 0, e.repeat ? 1 : 0); };
      window.addEventListener(ev, fn); const lid = s.nextL++; s.listeners.set(lid, [window, ev, fn]); return lid;
    },
    canvas_remove_listener: (inst, lid) => { const rec = live(inst) ? s.listeners.get(lid) : null; if (!rec) return; s.listeners.delete(lid); try { rec[0].removeEventListener(rec[1], rec[2]); } catch (_) {} },
    raf_request: (inst, cb) => { if (!live(inst) || typeof requestAnimationFrame !== "function") return 0; const rid = s.nextR++; const br = requestAnimationFrame((ts) => { if (!s.dead && s.rafs.delete(rid)) cb(ts); }); s.rafs.set(rid, br); return rid; },
    raf_cancel: (inst, rid) => { const br = live(inst) ? s.rafs.get(rid) : null; if (br == null) return; s.rafs.delete(rid); if (typeof cancelAnimationFrame === "function") cancelAnimationFrame(br); },
    gl_viewport: (inst, gh, x, y, w, h) => { const g = live(inst) ? get(gh) : null; if (g) g.viewport(x, y, w, h); },
    gl_clear_color: (inst, gh, r, gr, b, a) => { const g = live(inst) ? get(gh) : null; if (g) g.clearColor(r, gr, b, a); },
    gl_clear: (inst, gh, m) => { const g = live(inst) ? get(gh) : null; if (g) g.clear(m); },
    gl_enable: (inst, gh, c) => { const g = live(inst) ? get(gh) : null; if (g) g.enable(c); },
    gl_disable: (inst, gh, c) => { const g = live(inst) ? get(gh) : null; if (g) g.disable(c); },
    gl_blend_func: (inst, gh, a, b) => { const g = live(inst) ? get(gh) : null; if (g) g.blendFunc(a, b); },
    gl_depth_func: (inst, gh, f) => { const g = live(inst) ? get(gh) : null; if (g) g.depthFunc(f); },
    gl_depth_mask: (inst, gh, m) => { const g = live(inst) ? get(gh) : null; if (g) g.depthMask(!!m); },
    gl_create_shader: (inst, gh, t) => { const g = live(inst) ? get(gh) : null; return g ? alloc(g.createShader(t)) : 0; },
    gl_shader_source_arena: (inst, gh, sh, off, len) => { const g = live(inst) ? get(gh) : null; const src = readUtf8(off, len); if (!g || src == null) return -1; g.shaderSource(get(sh), src); return 0; },
    gl_compile_shader: (inst, gh, sh) => { const g = live(inst) ? get(gh) : null; const o = get(sh); if (!g || !o) return 0; g.compileShader(o); return g.getShaderParameter(o, g.COMPILE_STATUS) ? 1 : 0; },
    gl_create_program: (inst, gh) => { const g = live(inst) ? get(gh) : null; return g ? alloc(g.createProgram()) : 0; },
    gl_attach_shader: (inst, gh, p, sh) => { const g = live(inst) ? get(gh) : null; if (g) g.attachShader(get(p), get(sh)); },
    gl_link_program: (inst, gh, p) => { const g = live(inst) ? get(gh) : null; const o = get(p); if (!g || !o) return 0; g.linkProgram(o); return g.getProgramParameter(o, g.LINK_STATUS) ? 1 : 0; },
    gl_use_program: (inst, gh, p) => { const g = live(inst) ? get(gh) : null; if (g) g.useProgram(p ? get(p) : null); },
    gl_get_uniform_location_arena: (inst, gh, p, off, len) => { const g = live(inst) ? get(gh) : null; const k = readUtf8(off, len); return (g && k != null) ? alloc(g.getUniformLocation(get(p), k)) : 0; },
    gl_create_buffer: (inst, gh) => { const g = live(inst) ? get(gh) : null; return g ? alloc(g.createBuffer()) : 0; },
    gl_bind_buffer: (inst, gh, t, bh) => { const g = live(inst) ? get(gh) : null; if (g) g.bindBuffer(t, bh ? get(bh) : null); },
    gl_buffer_data_arena: (inst, gh, t, off, len, usage) => { const g = live(inst) ? get(gh) : null; if (!g || !checkSlice(off, len)) return -1; g.bufferData(t, s.u8, usage, off, len); return 0; },
    gl_buffer_sub_data_arena: (inst, gh, t, dstOff, off, len) => { const g = live(inst) ? get(gh) : null; if (!g || !checkSlice(off, len)) return -1; g.bufferSubData(t, dstOff, s.u8, off, len); return 0; },
    gl_delete_buffer: (inst, gh, bh) => { const g = live(inst) ? get(gh) : null; if (g && bh) { g.deleteBuffer(get(bh)); rel(bh); } },
    gl_create_vertex_array: (inst, gh) => { const g = live(inst) ? get(gh) : null; return g ? alloc(g.createVertexArray()) : 0; },
    gl_bind_vertex_array: (inst, gh, vh) => { const g = live(inst) ? get(gh) : null; if (g) g.bindVertexArray(vh ? get(vh) : null); },
    gl_vertex_attrib_pointer: (inst, gh, idx, sz, t, norm, str, off) => { const g = live(inst) ? get(gh) : null; if (g) g.vertexAttribPointer(idx, sz, t, !!norm, str, off); },
    gl_vertex_attrib_i_pointer: (inst, gh, idx, sz, t, str, off) => { const g = live(inst) ? get(gh) : null; if (g) g.vertexAttribIPointer(idx, sz, t, str, off); },
    gl_vertex_attrib_divisor: (inst, gh, idx, d) => { const g = live(inst) ? get(gh) : null; if (g) g.vertexAttribDivisor(idx, d); },
    gl_enable_vertex_attrib_array: (inst, gh, idx) => { const g = live(inst) ? get(gh) : null; if (g) g.enableVertexAttribArray(idx); },
    gl_delete_vertex_array: (inst, gh, vh) => { const g = live(inst) ? get(gh) : null; if (g && vh) { g.deleteVertexArray(get(vh)); rel(vh); } },
    gl_create_texture: (inst, gh) => { const g = live(inst) ? get(gh) : null; return g ? alloc(g.createTexture()) : 0; },
    gl_active_texture: (inst, gh, u) => { const g = live(inst) ? get(gh) : null; if (g) g.activeTexture(u); },
    gl_bind_texture: (inst, gh, t, th) => { const g = live(inst) ? get(gh) : null; if (g) g.bindTexture(t, th ? get(th) : null); },
    gl_tex_image_2d_arena: (inst, gh, t, lvl, ifmt, w, h, fmt, typ, off, len) => { const g = live(inst) ? get(gh) : null; if (!g) return -1; if (len === 0) { g.texImage2D(t, lvl, ifmt, w, h, 0, fmt, typ, null); return 0; } if (!checkSlice(off, len)) return -1; g.texImage2D(t, lvl, ifmt, w, h, 0, fmt, typ, s.u8, off); return 0; },
    gl_tex_sub_image_2d_arena: (inst, gh, t, lvl, x, y, w, h, fmt, typ, off, len) => { const g = live(inst) ? get(gh) : null; if (!g || !checkSlice(off, len)) return -1; g.texSubImage2D(t, lvl, x, y, w, h, fmt, typ, s.u8, off); return 0; },
    gl_tex_parameter_i: (inst, gh, t, p, v) => { const g = live(inst) ? get(gh) : null; if (g) g.texParameteri(t, p, v); },
    gl_delete_texture: (inst, gh, th) => { const g = live(inst) ? get(gh) : null; if (g && th) { g.deleteTexture(get(th)); rel(th); } },
    gl_create_framebuffer: (inst, gh) => { const g = live(inst) ? get(gh) : null; return g ? alloc(g.createFramebuffer()) : 0; },
    gl_bind_framebuffer: (inst, gh, t, fh) => { const g = live(inst) ? get(gh) : null; if (g) g.bindFramebuffer(t, fh ? get(fh) : null); },
    gl_framebuffer_texture_2d: (inst, gh, t, att, tt, th, lvl) => { const g = live(inst) ? get(gh) : null; if (g) g.framebufferTexture2D(t, att, tt, th ? get(th) : null, lvl); },
    gl_check_framebuffer_status: (inst, gh, t) => { const g = live(inst) ? get(gh) : null; return g ? g.checkFramebufferStatus(t) : 0; },
    gl_blit_framebuffer: (inst, gh, sx0, sy0, sx1, sy1, dx0, dy0, dx1, dy1, m, flt) => { const g = live(inst) ? get(gh) : null; if (g) g.blitFramebuffer(sx0, sy0, sx1, sy1, dx0, dy0, dx1, dy1, m, flt); },
    gl_delete_framebuffer: (inst, gh, fh) => { const g = live(inst) ? get(gh) : null; if (g && fh) { g.deleteFramebuffer(get(fh)); rel(fh); } },
    gl_uniform_1i: (inst, gh, l, v) => { const g = live(inst) ? get(gh) : null; if (g) g.uniform1i(get(l), v); },
    gl_uniform_1f: (inst, gh, l, v) => { const g = live(inst) ? get(gh) : null; if (g) g.uniform1f(get(l), v); },
    gl_uniform_f32v_arena: (inst, gh, l, comps, off, cnt) => {
      const g = live(inst) ? get(gh) : null; const bytes = comps * cnt * 4;
      if (!g || !checkSlice(off, bytes, 4)) return -1;
      const fOff = off >>> 2; const loc = get(l);
      if (comps === 4) g.uniform4fv(loc, s.f32, fOff, cnt * 4);
      else if (comps === 3) g.uniform3fv(loc, s.f32, fOff, cnt * 3);
      else if (comps === 2) g.uniform2fv(loc, s.f32, fOff, cnt * 2);
      else g.uniform1fv(loc, s.f32, fOff, cnt);
      return 0;
    },
    gl_uniform_mat4_arena: (inst, gh, l, off, cnt) => { const g = live(inst) ? get(gh) : null; if (!g || !checkSlice(off, cnt * 64, 4)) return -1; g.uniformMatrix4fv(get(l), false, s.f32, off >>> 2, cnt * 16); return 0; },
    gl_draw_arrays: (inst, gh, m, first, cnt) => { const g = live(inst) ? get(gh) : null; if (g) g.drawArrays(m, first, cnt); },
    gl_draw_arrays_instanced: (inst, gh, m, first, cnt, ic) => { const g = live(inst) ? get(gh) : null; if (g) g.drawArraysInstanced(m, first, cnt, ic); },
    gl_draw_elements: (inst, gh, m, cnt, typ, off) => { const g = live(inst) ? get(gh) : null; if (g) g.drawElements(m, cnt, typ, off); },
    gl_get_error: (inst, gh) => { const g = live(inst) ? get(gh) : null; return g ? g.getError() : -1; },
    gl_is_context_lost: (inst, gh) => { const g = live(inst) ? get(gh) : null; return (!g || g.isContextLost()) ? 1 : 0; },
    gl_has_extension_arena: (inst, gh, off, len) => { const g = live(inst) ? get(gh) : null; const k = readUtf8(off, len); return (g && k != null && g.getExtension(k)) ? 1 : 0; },
    audio_ctx_create: (inst) => { const C = typeof window !== "undefined" ? (window.AudioContext || window.webkitAudioContext) : null; return (live(inst) && C) ? alloc(new C()) : 0; },
    audio_ctx_resume: (inst, ch, ok, err) => { const c = live(inst) ? get(ch) : null; return c ? wrapAsync(c.resume(), () => ok(1), err) : 0; },
    audio_ctx_suspend: (inst, ch, ok, err) => { const c = live(inst) ? get(ch) : null; return c ? wrapAsync(c.suspend(), () => ok(1), err) : 0; },
    audio_ctx_close: (inst, ch) => { const c = live(inst) ? get(ch) : null; if (c) { try { c.close(); } catch (_) {} rel(ch); } },
    audio_ctx_state: (inst, ch) => { const c = live(inst) ? get(ch) : null; return !c ? 0 : c.state === "running" ? 1 : c.state === "suspended" ? 2 : 3; },
    audio_ctx_current_time: (inst, ch) => { const c = live(inst) ? get(ch) : null; return c ? c.currentTime : 0; },
    audio_ctx_decode_arena: (inst, ch, off, len, ok, err) => { const c = live(inst) ? get(ch) : null; if (!c || !checkSlice(off, len)) return 0; const copy = s.u8.slice(off, off + len).buffer; return wrapAsync(c.decodeAudioData(copy), (buf) => ok(alloc(buf)), err); },
    audio_create_gain: (inst, ch) => { const c = live(inst) ? get(ch) : null; return c ? alloc(c.createGain()) : 0; },
    audio_create_buffer_source: (inst, ch) => { const c = live(inst) ? get(ch) : null; return c ? alloc(c.createBufferSource()) : 0; },
    audio_create_panner: (inst, ch) => { const c = live(inst) ? get(ch) : null; return c ? alloc(c.createPanner()) : 0; },
    audio_create_compressor: (inst, ch) => { const c = live(inst) ? get(ch) : null; return c ? alloc(c.createDynamicsCompressor()) : 0; },
    audio_create_biquad: (inst, ch) => { const c = live(inst) ? get(ch) : null; return c ? alloc(c.createBiquadFilter()) : 0; },
    audio_create_media_element_source: (inst, ch, mh) => { const c = live(inst) ? get(ch) : null; const m = get(mh); return (c && m) ? alloc(c.createMediaElementSource(m)) : 0; },
    audio_node_connect: (inst, a, b) => { const na = live(inst) ? get(a) : null; const nb = b === -1 ? null : get(b); if (!na || !nb) return -1; na.connect(nb); return 0; },
    audio_node_disconnect: (inst, a) => { const na = live(inst) ? get(a) : null; if (na) { try { na.disconnect(); } catch (_) {} } },
    audio_param_set_value: (inst, nh, pid, v) => { const p = live(inst) ? paramOf(get(nh), pid) : null; if (!p) return -1; p.value = v; return 0; },
    audio_param_set_value_at_time: (inst, nh, pid, v, t) => { const p = live(inst) ? paramOf(get(nh), pid) : null; if (!p) return -1; p.setValueAtTime(v, t); return 0; },
    audio_param_linear_ramp: (inst, nh, pid, v, t) => { const p = live(inst) ? paramOf(get(nh), pid) : null; if (!p) return -1; p.linearRampToValueAtTime(v, t); return 0; },
    audio_param_exp_ramp: (inst, nh, pid, v, t) => { const p = live(inst) ? paramOf(get(nh), pid) : null; if (!p) return -1; p.exponentialRampToValueAtTime(v, t); return 0; },
    audio_param_cancel_scheduled: (inst, nh, pid, t) => { const p = live(inst) ? paramOf(get(nh), pid) : null; if (!p) return -1; p.cancelScheduledValues(t); return 0; },
    audio_source_set_buffer: (inst, sh, bh) => { const src = live(inst) ? get(sh) : null; if (!src) return -1; src.buffer = get(bh); return 0; },
    audio_source_set_loop: (inst, sh, lp) => { const src = live(inst) ? get(sh) : null; if (!src) return -1; src.loop = !!lp; return 0; },
    audio_source_start: (inst, sh, t) => { const src = live(inst) ? get(sh) : null; if (!src) return -1; src.start(t); return 0; },
    audio_source_stop: (inst, sh, t) => { const src = live(inst) ? get(sh) : null; if (!src) return -1; src.stop(t); return 0; },
    audio_source_on_ended: (inst, sh, cb) => { const src = live(inst) ? get(sh) : null; if (!src) return -1; src.onended = () => { if (!s.dead) cb(); }; return 0; },
    audio_listener_set_pose_arena: (inst, ch, off) => {
      const c = live(inst) ? get(ch) : null; if (!c || !checkSlice(off, 36, 4)) return -1;
      const l = c.listener; const f = off >>> 2;
      l.positionX.value = s.f32[f]; l.positionY.value = s.f32[f+1]; l.positionZ.value = s.f32[f+2];
      l.forwardX.value = s.f32[f+3]; l.forwardY.value = s.f32[f+4]; l.forwardZ.value = s.f32[f+5];
      l.upX.value = s.f32[f+6]; l.upY.value = s.f32[f+7]; l.upZ.value = s.f32[f+8]; return 0;
    },
    media_audio_create: (inst) => (live(inst) && typeof Audio === "function") ? alloc(new Audio()) : 0,
    media_audio_set_src_arena: (inst, mh, off, len) => { const m = live(inst) ? get(mh) : null; const u = readUtf8(off, len); const safe = u ? sameOriginUrl(u) : null; if (!m || !safe) return -1; m.src = safe; return 0; },
    media_audio_set_loop: (inst, mh, lp) => { const m = live(inst) ? get(mh) : null; if (!m) return -1; m.loop = !!lp; return 0; },
    media_audio_set_volume: (inst, mh, v) => { const m = live(inst) ? get(mh) : null; if (!m) return -1; m.volume = Math.max(0, Math.min(1, v)); return 0; },
    media_audio_play: (inst, mh, ok, err) => { const m = live(inst) ? get(mh) : null; return m ? wrapAsync(m.play(), () => ok(1), err) : 0; },
    media_audio_pause: (inst, mh) => { const m = live(inst) ? get(mh) : null; if (m) m.pause(); },
    media_audio_current_time: (inst, mh) => { const m = live(inst) ? get(mh) : null; return m ? m.currentTime : 0; },
    opfs_get_root: (inst, ok, err) => (live(inst) && navigator?.storage?.getDirectory) ? wrapAsync(navigator.storage.getDirectory(), (d) => ok(alloc(d)), err) : 0,
    opfs_get_dir_arena: (inst, dh, off, len, cr, ok, err) => { const d = live(inst) ? get(dh) : null; const k = readUtf8(off, len); return (d && k) ? wrapAsync(d.getDirectoryHandle(k, { create: !!cr }), (h) => ok(alloc(h)), err) : 0; },
    opfs_get_file_arena: (inst, dh, off, len, cr, ok, err) => { const d = live(inst) ? get(dh) : null; const k = readUtf8(off, len); return (d && k) ? wrapAsync(d.getFileHandle(k, { create: !!cr }), (h) => ok(alloc(h)), err) : 0; },
    opfs_remove_entry_arena: (inst, dh, off, len, ok, err) => { const d = live(inst) ? get(dh) : null; const k = readUtf8(off, len); return (d && k) ? wrapAsync(d.removeEntry(k), () => ok(1), err) : 0; },
    opfs_file_read_into_arena: (inst, fh, off, maxLen, ok, err) => {
      const f = live(inst) ? get(fh) : null; if (!f || !checkSlice(off, maxLen)) return 0;
      return wrapAsync(f.getFile().then((fl) => fl.arrayBuffer()), (ab) => {
        if (!checkSlice(off, ab.byteLength)) { err("arena_overflow"); return; }
        s.u8.set(new Uint8Array(ab), off); ok(ab.byteLength);
      }, err);
    },
    opfs_create_writable: (inst, fh, ok, err) => { const f = live(inst) ? get(fh) : null; return f ? wrapAsync(f.createWritable(), (w) => ok(alloc(w)), err) : 0; },
    opfs_writable_write_arena: (inst, wh, off, len, ok, err) => { const w = live(inst) ? get(wh) : null; if (!w || !checkSlice(off, len)) return 0; return wrapAsync(w.write(s.u8.slice(off, off + len)), () => ok(len), err); },
    opfs_writable_close: (inst, wh, ok, err) => { const w = live(inst) ? get(wh) : null; return w ? wrapAsync(w.close(), () => { rel(wh); ok(1); }, err) : 0; },
    opfs_writable_abort: (inst, wh, ok, err) => { const w = live(inst) ? get(wh) : null; return w ? wrapAsync(w.abort(), () => { rel(wh); ok(1); }, err) : 0; },
    web_lock_request_v3_arena: (inst, off, len, _ms, ok, err) => {
      const k = live(inst) ? readUtf8(off, len) : null; if (!k || !navigator?.locks?.request) return 0;
      const aid = s.nextA++; const ac = new AbortController(); s.aborts.set(aid, ac);
      navigator.locks.request(k, { signal: ac.signal }, () => new Promise((relLock) => { if (!s.dead) ok(alloc(relLock)); else relLock(); })).catch((e) => { if (!s.dead && err) err(String(e?.message || e)); });
      return aid;
    },
    web_lock_abort_v3: (inst, aid) => { const ac = live(inst) ? s.aborts.get(aid) : null; if (ac) { s.aborts.delete(aid); ac.abort(); } },
    idb_open_plan_arena: (inst, off, len, ok, err) => {
      const spec = live(inst) ? readUtf8(off, len) : null; if (!spec || typeof indexedDB === "undefined") return 0;
      const p = JSON.parse(spec);
      return wrapAsync(new Promise((res, rej) => { const r = indexedDB.open(p.name, p.version); r.onupgradeneeded = () => { for (const st of p.stores || []) { if (!r.result.objectStoreNames.contains(st)) r.result.createObjectStore(st); } }; r.onsuccess = () => res(r.result); r.onerror = () => rej(r.error); }), (db) => ok(alloc(db)), err);
    },
    idb_run_tx_plan_arena: (inst, dh, off, len, ok, err) => {
      const db = live(inst) ? get(dh) : null; const spec = readUtf8(off, len); if (!db || !spec) return 0;
      const p = JSON.parse(spec);
      return wrapAsync(new Promise((res, rej) => { const tx = db.transaction(p.stores, p.mode); tx.oncomplete = () => res(1); tx.onerror = () => rej(tx.error); tx.onabort = () => rej(tx.error || new Error("aborted")); }), () => ok(1), err);
    },
    idb_close_v3: (inst, dh) => { const db = live(inst) ? get(dh) : null; if (db) { db.close(); rel(dh); } },
    worker_spawn_arena: (inst, off, len) => {
      const u = live(inst) ? readUtf8(off, len) : null; const safe = u ? sameOriginUrl(u) : null;
      if (!safe || typeof Worker !== "function") return 0;
      const w = new Worker(safe, { type: "module" }); s.workers.add(w); return alloc(w);
    },
    worker_post_arena: (inst, wh, off, len) => { const w = live(inst) ? get(wh) : null; if (!w || !checkSlice(off, len)) return -1; const buf = s.u8.slice(off, off + len).buffer; w.postMessage(buf, [buf]); return 0; },
    worker_on_message: (inst, wh, cb) => { const w = live(inst) ? get(wh) : null; if (!w) return -1; w.onmessage = (e) => { if (!s.dead) cb(alloc(e.data)); }; return 0; },
    worker_on_error: (inst, wh, cb) => { const w = live(inst) ? get(wh) : null; if (!w) return -1; w.onerror = () => { if (!s.dead) cb(); }; return 0; },
    worker_terminate: (inst, wh) => { const w = live(inst) ? get(wh) : null; if (w) { s.workers.delete(w); w.terminate(); rel(wh); } },
    worker_self_post_arena: (inst, off, len) => { if (!live(inst) || typeof self === "undefined" || !checkSlice(off, len)) return -1; const buf = s.u8.slice(off, off + len).buffer; self.postMessage(buf, [buf]); return 0; },
    worker_self_on_message: (inst, cb) => { if (!live(inst) || typeof self === "undefined") return -1; self.onmessage = (e) => { if (!s.dead) cb(alloc(e.data)); }; return 0; },
  };
  return {
    id, imports: { [BRIDGE_MODULE]: imports }, dispose,
    attachMemory(mem) { s.mem = mem; views(); },
    verifyExports(exp) {
      if (!exp || typeof exp.selune_abi_version !== "function" || exp.selune_abi_version() !== ABI_VERSION)
        throw new SeluneBridgeV3Error("AbiMismatch", "ABI version mismatch (expected 3)");
      if (typeof exp.selune_abi_digest_word !== "function")
        throw new SeluneBridgeV3Error("AbiMismatch", "Missing selune_abi_digest_word");
      let got = "";
      for (let i = 0; i < 8; i++) got += (exp.selune_abi_digest_word(i) >>> 0).toString(16).padStart(8, "0");
      if (got !== ABI_MANIFEST_DIGEST.toLowerCase())
        throw new SeluneBridgeV3Error("AbiMismatch", `ABI digest mismatch: ${got}`);
      if (exp.memory instanceof WebAssembly.Memory) { s.mem = exp.memory; views(); }
      s.ok = true;
      return true;
    },
  };
}
export async function loadWasmV3(url, opts = {}) {
  const bridge = createBridgeV3(opts);
  const compileOpts = opts.jsStringBuiltins ? { builtins: ["js-string"], importedStringConstants: "_" } : undefined;
  const res = await fetch(url);
  if (!res.ok) throw new SeluneBridgeV3Error("WasmFetchFailed", `HTTP ${res.status}`);
  const instObj = (typeof WebAssembly.instantiateStreaming === "function" && res.headers?.get("content-type")?.includes("wasm"))
    ? await WebAssembly.instantiateStreaming(res, bridge.imports, compileOpts)
    : await WebAssembly.instantiate(await res.arrayBuffer(), bridge.imports, compileOpts);
  bridge.verifyExports(instObj.instance.exports);
  return { bridge, instance: instObj.instance, exports: instObj.instance.exports };
}
