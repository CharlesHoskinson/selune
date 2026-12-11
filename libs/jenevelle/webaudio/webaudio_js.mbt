///|
/// JS target thin ABI v3 host adapters for `BrowserWebAudioPort` & `BrowserMediaDeckPort`.
/// Delegates strictly to allowlisted Web Audio / HTMLMediaElement APIs and ABI v3
/// bridge handles (zero game/mixer/crossfade logic here; byte-identical `.mbti`).

///|
extern "js" fn js_audio_supported() -> Bool =
  #| () => typeof window !== "undefined" && (typeof window.AudioContext === "function" || typeof window.webkitAudioContext === "function")

///|
extern "js" fn js_media_supported() -> Bool =
  #| () => typeof Audio === "function"

///|
extern "js" fn js_audio_ctx_create_raw() -> Int =
  #| () => {
  #|   const g = globalThis.__selune_webaudio_reg || (globalThis.__selune_webaudio_reg = { next: 1, map: new Map() });
  #|   const C = typeof window !== "undefined" ? (window.AudioContext || window.webkitAudioContext) : null;
  #|   if (typeof C !== "function") return 0;
  #|   try {
  #|     const ctx = new C({ latencyHint: "balanced" });
  #|     const master = ctx.createGain();
  #|     master.gain.value = 1.0;
  #|     let dest = ctx.destination;
  #|     if (typeof ctx.createDynamicsCompressor === "function") {
  #|       const comp = ctx.createDynamicsCompressor();
  #|       comp.threshold.value = -1.5;
  #|       comp.knee.value = 2.0;
  #|       comp.ratio.value = 12.0;
  #|       comp.attack.value = 0.002;
  #|       comp.release.value = 0.08;
  #|       master.connect(comp);
  #|       comp.connect(ctx.destination);
  #|       dest = master;
  #|     } else {
  #|       master.connect(ctx.destination);
  #|       dest = master;
  #|     }
  #|     ctx.__seluneMasterIn = dest;
  #|     const id = g.next++;
  #|     g.map.set(id, ctx);
  #|     return id;
  #|   } catch (_) { return 0; }
  #| }

///|
extern "js" fn js_audio_ctx_state_raw(ctx_id : Int) -> String =
  #| (ctx_id) => {
  #|   const c = globalThis.__selune_webaudio_reg?.map?.get(ctx_id);
  #|   return c && typeof c.state === "string" ? c.state : "uninitialized";
  #| }

///|
extern "js" fn js_audio_fetch_text_raw(
  url : String,
  timeout_ms : Int,
  on_ok : (String) -> Unit,
  on_err : (String) -> Unit,
) -> Int =
  #| (url, timeout_ms, on_ok, on_err) => {
  #|   if (typeof fetch !== "function") { on_err("fetch unavailable"); return 0; }
  #|   const g = globalThis.__selune_webaudio_reg || (globalThis.__selune_webaudio_reg = { next: 1, map: new Map() });
  #|   const ctrl = typeof AbortController === "function" ? new AbortController() : null;
  #|   const aid = g.next++;
  #|   let settled = false;
  #|   let tid = 0;
  #|   const finish = () => { if (tid) { clearTimeout(tid); tid = 0; } g.map.delete(aid); };
  #|   if (ctrl) g.map.set(aid, ctrl);
  #|   if (timeout_ms > 0 && typeof setTimeout === "function") {
  #|     tid = setTimeout(() => {
  #|       if (settled) return;
  #|       settled = true;
  #|       try { ctrl?.abort(); } catch (_) {}
  #|       finish();
  #|       on_err("timeout");
  #|     }, timeout_ms);
  #|   }
  #|   try {
  #|     const opts = ctrl ? { signal: ctrl.signal, cache: "no-store" } : { cache: "no-store" };
  #|     fetch(url, opts)
  #|       .then((r) => {
  #|         if (!r || !r.ok) throw new Error("HTTP " + (r ? r.status : 0));
  #|         return r.text();
  #|       })
  #|       .then((txt) => {
  #|         if (settled) return;
  #|         settled = true;
  #|         finish();
  #|         on_ok(String(txt || ""));
  #|       })
  #|       .catch((e) => {
  #|         if (settled) return;
  #|         settled = true;
  #|         finish();
  #|         const msg = e?.name ? `${e.name}: ${e.message || ""}` : String(e?.message || e);
  #|         on_err(msg);
  #|       });
  #|   } catch (e) {
  #|     if (!settled) { settled = true; finish(); on_err(String(e?.message || e)); }
  #|   }
  #|   return aid;
  #| }

///|
extern "js" fn js_audio_ctx_resume_raw(
  ctx_id : Int,
  on_ok : (Int) -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #| (ctx_id, on_ok, on_err) => {
  #|   const c = globalThis.__selune_webaudio_reg?.map?.get(ctx_id);
  #|   if (!c) { on_err("invalid_context"); return; }
  #|   try {
  #|     Promise.resolve(c.resume()).then(() => on_ok(c.state === "running" ? 1 : 2), (e) => on_err(String(e?.message || e)));
  #|   } catch (e) { on_err(String(e?.message || e)); }
  #| }

///|
extern "js" fn js_audio_ctx_suspend_raw(
  ctx_id : Int,
  on_ok : () -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #| (ctx_id, on_ok, on_err) => {
  #|   const c = globalThis.__selune_webaudio_reg?.map?.get(ctx_id);
  #|   if (!c) { on_err("invalid_context"); return; }
  #|   try {
  #|     Promise.resolve(c.suspend()).then(() => on_ok(), (e) => on_err(String(e?.message || e)));
  #|   } catch (e) { on_err(String(e?.message || e)); }
  #| }

///|
extern "js" fn js_audio_ctx_close_raw(ctx_id : Int) -> Unit =
  #| (ctx_id) => {
  #|   const reg = globalThis.__selune_webaudio_reg?.map;
  #|   const c = reg?.get(ctx_id);
  #|   if (c) { try { c.close(); } catch (_) {} reg.delete(ctx_id); }
  #| }

///|
extern "js" fn js_audio_ctx_time_raw(ctx_id : Int) -> Double =
  #| (ctx_id) => {
  #|   const c = globalThis.__selune_webaudio_reg?.map?.get(ctx_id);
  #|   return c && typeof c.currentTime === "number" ? c.currentTime : 0.0;
  #| }

///|
extern "js" fn js_audio_listener_orient_raw(
  ctx_id : Int,
  fx : Double,
  fy : Double,
  fz : Double,
  ux : Double,
  uy : Double,
  uz : Double,
) -> Unit =
  #| (ctx_id, fx, fy, fz, ux, uy, uz) => {
  #|   const c = globalThis.__selune_webaudio_reg?.map?.get(ctx_id);
  #|   if (!c || !c.listener) return;
  #|   let f0 = Number.isFinite(fx) ? fx : 0, f1 = Number.isFinite(fy) ? fy : 0, f2 = Number.isFinite(fz) ? fz : -1;
  #|   let fl = Math.hypot(f0, f1, f2);
  #|   if (fl < 1e-6) { f0 = 0; f1 = 0; f2 = -1; fl = 1; }
  #|   f0 /= fl; f1 /= fl; f2 /= fl;
  #|   let u0 = Number.isFinite(ux) ? ux : 0, u1 = Number.isFinite(uy) ? uy : 1, u2 = Number.isFinite(uz) ? uz : 0;
  #|   let ul = Math.hypot(u0, u1, u2);
  #|   if (ul < 1e-6) { u0 = 0; u1 = 1; u2 = 0; ul = 1; }
  #|   u0 /= ul; u1 /= ul; u2 /= ul;
  #|   const cx = f1 * u2 - f2 * u1, cy = f2 * u0 - f0 * u2, cz = f0 * u1 - f1 * u0;
  #|   if (Math.hypot(cx, cy, cz) <= 1e-3) {
  #|     const rx = Math.abs(f1) < 0.9 ? 0 : 1, ry = Math.abs(f1) < 0.9 ? 1 : 0, rz = 0;
  #|     const dot = rx * f0 + ry * f1 + rz * f2;
  #|     u0 = rx - dot * f0; u1 = ry - dot * f1; u2 = rz - dot * f2;
  #|     const nl = Math.hypot(u0, u1, u2) || 1;
  #|     u0 /= nl; u1 /= nl; u2 /= nl;
  #|   }
  #|   const l = c.listener, now = c.currentTime;
  #|   try {
  #|     l.positionX?.setValueAtTime(0, now); l.positionY?.setValueAtTime(0, now); l.positionZ?.setValueAtTime(0, now);
  #|     l.forwardX?.setValueAtTime(f0, now); l.forwardY?.setValueAtTime(f1, now); l.forwardZ?.setValueAtTime(f2, now);
  #|     l.upX?.setValueAtTime(u0, now); l.upY?.setValueAtTime(u1, now); l.upZ?.setValueAtTime(u2, now);
  #|   } catch (_) {}
  #| }

///|
extern "js" fn js_audio_release_raw(handle_id : Int) -> Unit =
  #| (id) => {
  #|   const reg = globalThis.__selune_webaudio_reg?.map;
  #|   const obj = reg?.get(id);
  #|   if (obj) {
  #|     try { obj.src?.stop?.(); } catch (_) {}
  #|     try { obj.src?.disconnect?.(); obj.pan?.disconnect?.(); obj.gain?.disconnect?.(); } catch (_) {}
  #|     try { obj.pause?.(); } catch (_) {}
  #|     reg.delete(id);
  #|   }
  #| }

///|
extern "js" fn js_audio_decode_raw(
  ctx_id : Int,
  bytes : Bytes,
  on_ok : (Int, Int) -> Unit,
  on_err : (String) -> Unit,
) -> Unit =
  #| (ctx_id, bytes, on_ok, on_err) => {
  #|   const g = globalThis.__selune_webaudio_reg;
  #|   const c = g?.map?.get(ctx_id);
  #|   if (!c) { on_err("invalid_context"); return; }
  #|   try {
  #|     const ab = bytes.slice().buffer;
  #|     Promise.resolve(c.decodeAudioData(ab)).then((buf) => {
  #|       const id = g.next++;
  #|       g.map.set(id, buf);
  #|       const pcmBytes = (buf.length || 0) * (buf.numberOfChannels || 1) * 4;
  #|       on_ok(id, pcmBytes);
  #|     }, (e) => on_err(String(e?.message || e)));
  #|   } catch (e) { on_err(String(e?.message || e)); }
  #| }

///|
extern "js" fn js_audio_fetch_decode_raw(
  ctx_id : Int,
  url : String,
  on_ok : (Int, Int) -> Unit,
  on_err : (String) -> Unit,
) -> Int =
  #| (ctx_id, url, on_ok, on_err) => {
  #|   const g = globalThis.__selune_webaudio_reg;
  #|   const c = g?.map?.get(ctx_id);
  #|   if (!c || typeof fetch !== "function") { on_err("fetch_unavailable"); return 0; }
  #|   const ac = typeof AbortController === "function" ? new AbortController() : null;
  #|   const aid = g.next++;
  #|   if (ac) g.map.set(aid, ac);
  #|   Promise.resolve(fetch(url, ac ? { signal: ac.signal } : undefined))
  #|     .then((r) => { if (!r || !r.ok) throw new Error("http_" + (r ? r.status : 0)); return r.arrayBuffer(); })
  #|     .then((ab) => c.decodeAudioData(ab))
  #|     .then((buf) => {
  #|       g.map.delete(aid);
  #|       const id = g.next++;
  #|       g.map.set(id, buf);
  #|       const pcmBytes = (buf.length || 0) * (buf.numberOfChannels || 1) * 4;
  #|       on_ok(id, pcmBytes);
  #|     }, (e) => {
  #|       g.map.delete(aid);
  #|       on_err(String(e?.message || e));
  #|     });
  #|   return aid;
  #| }

///|
extern "js" fn js_audio_abort_fetch_raw(aid : Int) -> Unit =
  #| (aid) => {
  #|   const reg = globalThis.__selune_webaudio_reg?.map;
  #|   const ac = reg?.get(aid);
  #|   if (ac && typeof ac.abort === "function") { try { ac.abort(); } catch (_) {} reg.delete(aid); }
  #| }

///|
extern "js" fn js_audio_start_source_raw(
  ctx_id : Int,
  buf_id : Int,
  gain : Double,
  rate : Double,
  looping : Bool,
  has_pos : Bool,
  rx : Double,
  ry : Double,
  rz : Double,
  ref_dist : Double,
  max_dist : Double,
  rolloff : Double,
  on_ended : (Int) -> Unit,
) -> Int =
  #| (ctx_id, buf_id, gain, rate, looping, has_pos, rx, ry, rz, ref_dist, max_dist, rolloff, on_ended) => {
  #|   const g = globalThis.__selune_webaudio_reg;
  #|   const c = g?.map?.get(ctx_id), buf = g?.map?.get(buf_id);
  #|   if (!c || !buf) return 0;
  #|   try {
  #|     const now = c.currentTime;
  #|     const src = c.createBufferSource();
  #|     const gn = c.createGain();
  #|     src.buffer = buf;
  #|     src.loop = !!looping;
  #|     src.playbackRate.setValueAtTime(rate, now);
  #|     gn.gain.setValueAtTime(gain, now);
  #|     let pan = null;
  #|     if (has_pos) {
  #|       pan = c.createPanner();
  #|       pan.panningModel = "equalpower";
  #|       pan.distanceModel = "inverse";
  #|       pan.refDistance = ref_dist;
  #|       pan.maxDistance = max_dist;
  #|       pan.rolloffFactor = rolloff;
  #|       pan.positionX?.setValueAtTime(rx, now);
  #|       pan.positionY?.setValueAtTime(ry, now);
  #|       pan.positionZ?.setValueAtTime(rz, now);
  #|       src.connect(pan); pan.connect(gn);
  #|     } else {
  #|       src.connect(gn);
  #|     }
  #|     gn.connect(c.__seluneMasterIn || c.destination);
  #|     const id = g.next++;
  #|     g.map.set(id, { src, gain: gn, pan });
  #|     src.onended = () => {
  #|       if (g.map.has(id)) {
  #|         try { src.disconnect(); pan?.disconnect(); gn.disconnect(); } catch (_) {}
  #|         g.map.delete(id);
  #|         on_ended(id);
  #|       }
  #|     };
  #|     src.start(now);
  #|     return id;
  #|   } catch (_) { return 0; }
  #| }

///|
extern "js" fn js_audio_fade_stop_raw(
  ctx_id : Int,
  voice_id : Int,
  target_gain : Double,
  end_time_sec : Double,
) -> Bool =
  #| (ctx_id, voice_id, target_gain, end_time_sec) => {
  #|   const g = globalThis.__selune_webaudio_reg?.map;
  #|   const c = g?.get(ctx_id), v = g?.get(voice_id);
  #|   if (!c || !v || !v.gain || !v.src) return false;
  #|   try {
  #|     const now = c.currentTime;
  #|     v.gain.gain.cancelScheduledValues(now);
  #|     v.gain.gain.setValueAtTime(v.gain.gain.value, now);
  #|     v.gain.gain.linearRampToValueAtTime(target_gain, end_time_sec);
  #|     v.src.stop(end_time_sec);
  #|     return true;
  #|   } catch (_) { return false; }
  #| }

///|
extern "js" fn js_audio_set_gain_raw(
  voice_id : Int,
  gain : Double,
  at_time_sec : Double,
) -> Bool =
  #| (voice_id, gain, at_time_sec) => {
  #|   const v = globalThis.__selune_webaudio_reg?.map?.get(voice_id);
  #|   if (!v || !v.gain) return false;
  #|   try { v.gain.gain.setValueAtTime(gain, at_time_sec); return true; } catch (_) { return false; }
  #| }

///|
extern "js" fn js_media_create_raw() -> Int =
  #| () => {
  #|   const g = globalThis.__selune_webaudio_reg || (globalThis.__selune_webaudio_reg = { next: 1, map: new Map() });
  #|   if (typeof Audio !== "function") return 0;
  #|   try { const el = new Audio(); el.preload = "auto"; const id = g.next++; g.map.set(id, el); return id; } catch (_) { return 0; }
  #| }

///|
extern "js" fn js_media_play_raw(
  deck_id : Int,
  url : String,
  looping : Bool,
  initial_gain : Double,
  on_ok : () -> Unit,
  on_err : (String) -> Unit,
) -> Int =
  #| (deck_id, url, looping, initial_gain, on_ok, on_err) => {
  #|   const el = globalThis.__selune_webaudio_reg?.map?.get(deck_id);
  #|   if (!el) { on_err("invalid_deck"); return 0; }
  #|   const seq = (el.__selunePlaySeq = (el.__selunePlaySeq || 0) + 1);
  #|   try {
  #|     el.src = url;
  #|     el.loop = !!looping;
  #|     el.volume = Math.max(0, Math.min(1, initial_gain));
  #|     Promise.resolve(el.play()).then(
  #|       () => {
  #|         if (el.__selunePlaySeq !== seq) return;
  #|         on_ok();
  #|       },
  #|       (e) => {
  #|         if (el.__selunePlaySeq !== seq) return;
  #|         const msg = e?.name ? `${e.name}: ${e.message || ""}` : String(e?.message || e);
  #|         on_err(msg);
  #|       },
  #|     );
  #|   } catch (e) {
  #|     const msg = e?.name ? `${e.name}: ${e.message || ""}` : String(e?.message || e);
  #|     on_err(msg);
  #|   }
  #|   return seq;
  #| }

///|
extern "js" fn js_media_pause_if_seq_raw(deck_id : Int, seq : Int) -> Unit =
  #| (deck_id, seq) => {
  #|   const el = globalThis.__selune_webaudio_reg?.map?.get(deck_id);
  #|   if (el && el.__selunePlaySeq === seq) { try { el.pause(); } catch (_) {} }
  #| }

///|
extern "js" fn js_media_is_playing_raw(deck_id : Int) -> Bool =
  #| (deck_id) => {
  #|   const el = globalThis.__selune_webaudio_reg?.map?.get(deck_id);
  #|   return Boolean(el && !el.paused && !el.ended && (el.readyState >= 2 || el.currentTime > 0));
  #| }

///|
extern "js" fn js_media_current_time_raw(deck_id : Int) -> Double =
  #| (deck_id) => {
  #|   const el = globalThis.__selune_webaudio_reg?.map?.get(deck_id);
  #|   return el && Number.isFinite(el.currentTime) ? el.currentTime : 0.0;
  #| }

///|
extern "js" fn js_media_live_voices_raw() -> Int =
  #| () => {
  #|   const m = globalThis.__selune_webaudio_reg?.map;
  #|   if (!m) return 0;
  #|   let n = 0;
  #|   for (const v of m.values()) {
  #|     if (v && typeof v.play === "function" && typeof v.pause === "function" && !v.paused && !v.ended) {
  #|       n++;
  #|     }
  #|   }
  #|   return n;
  #| }

///|
extern "js" fn js_media_set_gain_raw(deck_id : Int, gain : Double) -> Bool =
  #| (deck_id, gain) => {
  #|   const el = globalThis.__selune_webaudio_reg?.map?.get(deck_id);
  #|   if (!el) return false;
  #|   try { el.volume = Math.max(0, Math.min(1, gain)); return true; } catch (_) { return false; }
  #| }

///|
extern "js" fn js_media_pause_raw(deck_id : Int) -> Unit =
  #| (deck_id) => {
  #|   const el = globalThis.__selune_webaudio_reg?.map?.get(deck_id);
  #|   if (el) { try { el.pause(); } catch (_) {} }
  #| }

///|
pub struct BrowserWebAudioPort {
  priv v3 : V3AudioBridgeState
  priv mut bootstrapped : Bool
  priv mut disposed : Bool
  priv mut ctx_id : Int
  priv mut ctx_gen : Int
  priv mut next_abort_id : Int
  priv mut live_nodes : Int
}

///|
pub fn BrowserWebAudioPort::new_headless() -> BrowserWebAudioPort {
  {
    v3: V3AudioBridgeState::new(),
    bootstrapped: false,
    disposed: false,
    ctx_id: 0,
    ctx_gen: 0,
    next_abort_id: 0,
    live_nodes: 0,
  }
}

///|
pub fn BrowserWebAudioPort::bootstrap(
  self : BrowserWebAudioPort,
  inst_id : Int,
  arena : @arena.StagingArena,
) -> Unit {
  self.v3.bootstrap(inst_id, arena)
  if !self.disposed {
    self.bootstrapped = true
  }
}

///|
pub fn BrowserWebAudioPort::attach_v3_bridge(
  self : BrowserWebAudioPort,
  bridge : WasmAudioV3Bridge,
) -> Unit {
  if !self.disposed {
    self.v3.attach(bridge)
  }
}

///|
pub fn BrowserWebAudioPort::has_v3_bridge(self : BrowserWebAudioPort) -> Bool {
  self.v3.has_bridge()
}

///|
pub fn BrowserWebAudioPort::is_bootstrapped(
  self : BrowserWebAudioPort,
) -> Bool {
  self.v3.is_bootstrapped() && !self.disposed
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with ensure_and_resume(
  self,
  trusted_gesture,
  on_done,
) {
  if self.v3.has_bridge() {
    self.v3.ensure_and_resume(trusted_gesture, on_done)
    return
  }
  if self.disposed {
    on_done(Err(ContextDisposed))
    return
  }
  if !self.bootstrapped {
    on_done(Err(BackendUnavailable("NotBootstrapped")))
    return
  }
  if !trusted_gesture {
    on_done(Err(GestureRequired))
    return
  }
  if !js_audio_supported() {
    on_done(Err(BackendUnavailable("AudioContext unavailable")))
    return
  }
  if self.ctx_id == 0 {
    let cid = js_audio_ctx_create_raw()
    if cid <= 0 {
      on_done(Err(BackendUnavailable("AudioContext create failed")))
      return
    }
    self.ctx_id = cid
    self.ctx_gen = self.ctx_gen + 1
  }
  let handle : ContextHandle = { id: self.ctx_id, gen: self.ctx_gen }
  js_audio_ctx_resume_raw(
    self.ctx_id,
    fn(st) {
      let ph = if st == 1 { Running } else { Suspended }
      on_done(Ok((handle, ph)))
    },
    fn(msg) { on_done(Err(BackendUnavailable(msg))) },
  )
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with suspend(self, ctx, on_done) {
  if self.v3.has_bridge() {
    self.v3.suspend(ctx, on_done)
    return
  }
  if !self.bootstrapped || self.disposed || ctx.id != self.ctx_id {
    on_done(Err(InvalidHandle))
    return
  }
  js_audio_ctx_suspend_raw(
    ctx.id,
    fn() { on_done(Ok(Suspended)) },
    fn(msg) { on_done(Err(BackendUnavailable(msg))) },
  )
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with dispose_context(self, ctx) {
  if self.v3.has_bridge() {
    self.v3.dispose_context(ctx)
    self.disposed = true
    self.bootstrapped = false
    return
  }
  if ctx.id > 0 && ctx.id == self.ctx_id {
    js_audio_ctx_close_raw(ctx.id)
    self.ctx_id = 0
    self.live_nodes = 0
    self.disposed = true
    self.bootstrapped = false
  }
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with current_time_sec(self, ctx) {
  if self.v3.has_bridge() {
    return self.v3.current_time_sec(ctx)
  }
  if self.bootstrapped && !self.disposed && ctx.id == self.ctx_id {
    js_audio_ctx_time_raw(ctx.id)
  } else {
    0.0
  }
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with context_state_name(self, ctx) {
  if self.v3.has_bridge() {
    return self.v3.context_state_name(ctx)
  }
  if self.bootstrapped && !self.disposed && ctx.id == self.ctx_id {
    js_audio_ctx_state_raw(ctx.id)
  } else if self.disposed {
    "closed"
  } else {
    "uninitialized"
  }
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with fetch_text(
  self,
  url,
  timeout_ms,
  on_done,
) {
  if self.v3.has_bridge() {
    return self.v3.fetch_text(url, timeout_ms, on_done)
  }
  self.next_abort_id = self.next_abort_id + 1
  let aid = self.next_abort_id
  let cancelled = Ref(false)
  let host_aid = js_audio_fetch_text_raw(
    url,
    timeout_ms,
    fn(body) { if !cancelled.val { on_done(Ok(body)) } },
    fn(msg) { if !cancelled.val { on_done(Err(DecodeFailed(msg))) } },
  )
  AbortHandle::new(aid, fn() {
    cancelled.val = true
    if host_aid > 0 {
      js_audio_abort_fetch_raw(host_aid)
    }
  })
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with set_listener_orientation(
  self,
  ctx,
  forward,
  up,
) {
  if self.v3.has_bridge() {
    self.v3.set_listener_orientation(ctx, forward, up)
    return
  }
  if self.bootstrapped && !self.disposed && ctx.id == self.ctx_id {
    js_audio_listener_orient_raw(
      ctx.id,
      forward.x,
      forward.y,
      forward.z,
      up.x,
      up.y,
      up.z,
    )
  }
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with decode_audio(
  self,
  ctx,
  _take_key,
  encoded_bytes,
  on_done,
) {
  if self.v3.has_bridge() {
    return self.v3.decode_audio(ctx, encoded_bytes, on_done)
  }
  self.next_abort_id = self.next_abort_id + 1
  let aid = self.next_abort_id
  if !self.bootstrapped || self.disposed || ctx.id != self.ctx_id {
    on_done(Err(BackendUnavailable("NotBootstrapped")))
    return AbortHandle::new(aid, fn() { () })
  }
  let cancelled = Ref(false)
  js_audio_decode_raw(
    ctx.id,
    encoded_bytes,
    fn(bid, pcm_len) {
      if cancelled.val {
        js_audio_release_raw(bid)
      } else {
        on_done(Ok({ id: bid, gen: ctx.gen, byte_len: pcm_len }))
      }
    },
    fn(msg) {
      if !cancelled.val {
        on_done(Err(DecodeFailed(msg)))
      }
    },
  )
  AbortHandle::new(aid, fn() { cancelled.val = true })
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with fetch_and_decode_audio(
  self,
  ctx,
  _take_key,
  url,
  on_done,
) {
  if self.v3.has_bridge() {
    return self.v3.fetch_and_decode_audio(ctx, url, on_done)
  }
  self.next_abort_id = self.next_abort_id + 1
  let aid = self.next_abort_id
  if !self.bootstrapped || self.disposed || ctx.id != self.ctx_id {
    on_done(Err(BackendUnavailable("NotBootstrapped")))
    return AbortHandle::new(aid, fn() { () })
  }
  let cancelled = Ref(false)
  let host_aid = js_audio_fetch_decode_raw(
    ctx.id,
    url,
    fn(bid, pcm_len) {
      if cancelled.val {
        js_audio_release_raw(bid)
      } else {
        on_done(Ok({ id: bid, gen: ctx.gen, byte_len: pcm_len }))
      }
    },
    fn(msg) {
      if !cancelled.val {
        on_done(Err(DecodeFailed(msg)))
      }
    },
  )
  AbortHandle::new(aid, fn() {
    cancelled.val = true
    if host_aid > 0 {
      js_audio_abort_fetch_raw(host_aid)
    }
  })
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with release_buffer(
  self,
  _ctx,
  buf,
) {
  if self.v3.has_bridge() {
    self.v3.release_buffer(buf)
    return
  }
  if self.bootstrapped && buf.id > 0 {
    js_audio_release_raw(buf.id)
  }
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with start_buffer_source(
  self,
  ctx,
  buf,
  gain,
  playback_rate,
  looping,
  relative_pos,
  ref_distance,
  max_distance,
  rolloff_factor,
  on_ended,
) {
  if self.v3.has_bridge() {
    return self.v3.start_buffer_source(
      ctx,
      buf,
      gain,
      playback_rate,
      looping,
      relative_pos,
      on_ended,
    )
  }
  if !self.bootstrapped || self.disposed || ctx.id != self.ctx_id {
    return Err(BackendUnavailable("NotBootstrapped"))
  }
  let (has_pos, rx, ry, rz) = match relative_pos {
    Some(p) => (true, p.x, p.y, p.z)
    None => (false, 0.0, 0.0, 0.0)
  }
  let vid = js_audio_start_source_raw(
    ctx.id,
    buf.id,
    gain,
    playback_rate,
    looping,
    has_pos,
    rx,
    ry,
    rz,
    ref_distance,
    max_distance,
    rolloff_factor,
    fn(ended_id) {
      if self.live_nodes > 0 {
        self.live_nodes = self.live_nodes - 1
      }
      on_ended({ id: ended_id, gen: ctx.gen })
    },
  )
  if vid <= 0 {
    return Err(BackendUnavailable("start_buffer_source failed"))
  }
  self.live_nodes = self.live_nodes + 1
  Ok({ id: vid, gen: ctx.gen })
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with schedule_fade_and_stop(
  self,
  ctx,
  voice,
  target_gain,
  end_time_sec,
) {
  if self.v3.has_bridge() {
    return self.v3.schedule_fade_and_stop(ctx, voice, target_gain, end_time_sec)
  }
  if !self.bootstrapped || self.disposed || ctx.id != self.ctx_id {
    return Err(BackendUnavailable("NotBootstrapped"))
  }
  if js_audio_fade_stop_raw(ctx.id, voice.id, target_gain, end_time_sec) {
    Ok(())
  } else {
    Err(InvalidHandle)
  }
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with set_voice_gain(
  self,
  ctx,
  voice,
  gain,
  at_time_sec,
) {
  if self.v3.has_bridge() {
    return self.v3.set_voice_gain(ctx, voice, gain, at_time_sec)
  }
  if !self.bootstrapped || self.disposed || ctx.id != self.ctx_id {
    return Err(BackendUnavailable("NotBootstrapped"))
  }
  if js_audio_set_gain_raw(voice.id, gain, at_time_sec) {
    Ok(())
  } else {
    Err(InvalidHandle)
  }
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with stop_and_release_voice(
  self,
  ctx,
  voice,
) {
  if self.v3.has_bridge() {
    self.v3.stop_and_release_voice(ctx, voice)
    return
  }
  if self.bootstrapped && voice.id > 0 {
    js_audio_release_raw(voice.id)
    if self.live_nodes > 0 {
      self.live_nodes = self.live_nodes - 1
    }
  }
}

///|
pub impl WebAudioPort for BrowserWebAudioPort with live_node_count(self) {
  if self.v3.has_bridge() {
    return self.v3.live_node_count()
  }
  self.live_nodes
}

///|
pub struct BrowserMediaDeckPort {
  priv v3 : V3MediaBridgeState
  priv mut bootstrapped : Bool
  priv disposed : Bool
  priv mut next_abort_id : Int
}

///|
pub fn BrowserMediaDeckPort::new_headless() -> BrowserMediaDeckPort {
  {
    v3: V3MediaBridgeState::new(),
    bootstrapped: false,
    disposed: false,
    next_abort_id: 0,
  }
}

///|
pub fn BrowserMediaDeckPort::bootstrap(
  self : BrowserMediaDeckPort,
  inst_id : Int,
  arena : @arena.StagingArena,
) -> Unit {
  self.v3.bootstrap(inst_id, arena)
  if !self.disposed {
    self.bootstrapped = true
  }
}

///|
pub fn BrowserMediaDeckPort::attach_v3_bridge(
  self : BrowserMediaDeckPort,
  bridge : WasmMediaV3Bridge,
) -> Unit {
  if !self.disposed {
    self.v3.attach(bridge)
  }
}

///|
pub fn BrowserMediaDeckPort::has_v3_bridge(
  self : BrowserMediaDeckPort,
) -> Bool {
  self.v3.has_bridge()
}

///|
pub fn BrowserMediaDeckPort::is_bootstrapped(
  self : BrowserMediaDeckPort,
) -> Bool {
  self.v3.is_bootstrapped() && !self.disposed
}

///|
pub impl MediaDeckPort for BrowserMediaDeckPort with create_deck(
  self,
  ctx,
  _slot,
) {
  if self.v3.has_bridge() {
    return self.v3.create_deck(ctx)
  }
  if !self.bootstrapped || self.disposed {
    return Err(BackendUnavailable("NotBootstrapped"))
  }
  if !js_media_supported() {
    return Err(BackendUnavailable("HTMLMediaElement unavailable"))
  }
  let id = js_media_create_raw()
  if id <= 0 {
    return Err(MediaDeckError("media_audio_create failed"))
  }
  Ok({ id, gen: ctx.gen })
}

///|
pub impl MediaDeckPort for BrowserMediaDeckPort with load_and_play(
  self,
  deck,
  _track_id,
  url,
  looping,
  initial_gain,
  on_ready,
) {
  if self.v3.has_bridge() {
    return self.v3.load_and_play(deck, url, looping, initial_gain, on_ready)
  }
  self.next_abort_id = self.next_abort_id + 1
  let aid = self.next_abort_id
  if !self.bootstrapped || self.disposed {
    on_ready(Err(BackendUnavailable("NotBootstrapped")))
    return AbortHandle::new(aid, fn() { () })
  }
  let cancelled = Ref(false)
  let play_seq = Ref(0)
  play_seq.val = js_media_play_raw(
    deck.id,
    url,
    looping,
    initial_gain,
    fn() {
      if cancelled.val {
        js_media_pause_if_seq_raw(deck.id, play_seq.val)
      } else {
        on_ready(Ok(()))
      }
    },
    fn(msg) { if !cancelled.val { on_ready(Err(MediaDeckError(msg))) } },
  )
  AbortHandle::new(aid, fn() {
    cancelled.val = true
    js_media_pause_if_seq_raw(deck.id, play_seq.val)
  })
}

///|
pub impl MediaDeckPort for BrowserMediaDeckPort with set_deck_gain(
  self,
  deck,
  gain,
  _at_time_sec,
) {
  if self.v3.has_bridge() {
    return self.v3.set_deck_gain(deck, gain)
  }
  if !self.bootstrapped || self.disposed {
    return Err(BackendUnavailable("NotBootstrapped"))
  }
  if js_media_set_gain_raw(deck.id, gain) {
    Ok(())
  } else {
    Err(InvalidHandle)
  }
}

///|
pub impl MediaDeckPort for BrowserMediaDeckPort with stop_deck(self, deck) {
  if self.v3.has_bridge() {
    self.v3.stop_deck(deck)
    return
  }
  if self.bootstrapped && deck.id > 0 {
    js_media_pause_raw(deck.id)
  }
}

///|
pub impl MediaDeckPort for BrowserMediaDeckPort with dispose_deck(self, deck) {
  if self.v3.has_bridge() {
    self.v3.dispose_deck(deck)
    return
  }
  if self.bootstrapped && deck.id > 0 {
    js_audio_release_raw(deck.id)
  }
}

///|
pub impl MediaDeckPort for BrowserMediaDeckPort with deck_is_playing(self, deck) {
  if self.v3.has_bridge() {
    return self.v3.deck_is_playing(deck)
  }
  self.bootstrapped && !self.disposed && deck.id > 0 && js_media_is_playing_raw(deck.id)
}

///|
pub impl MediaDeckPort for BrowserMediaDeckPort with deck_current_time(
  self,
  deck,
) {
  if self.v3.has_bridge() {
    return self.v3.deck_current_time(deck)
  }
  if self.bootstrapped && !self.disposed && deck.id > 0 {
    js_media_current_time_raw(deck.id)
  } else {
    0.0
  }
}

///|
pub impl MediaDeckPort for BrowserMediaDeckPort with live_deck_voices(self) {
  if self.v3.has_bridge() {
    return self.v3.live_deck_voices()
  }
  if self.bootstrapped && !self.disposed {
    js_media_live_voices_raw()
  } else {
    0
  }
}
