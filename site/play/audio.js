/**
 * SelûneCraft v2 — Thin Web Audio & 10-Track OST Shim (`web/audio.js`)
 * Keeps only Web Audio API graph wiring, MP3 fetch/decode, zero-silence bed bridge,
 * and `__selunecraftAudioDebug`; delegates mixing/crossfade/footsteps/OST & cues to MoonBit.
 */

import {
  mc_audio_init, mc_audio_register_cue, mc_audio_set_volumes, mc_audio_toggle_mute,
  mc_audio_listener_pose, mc_audio_update_ambient, mc_audio_plan_cue,
  mc_audio_footstep, mc_audio_ost_cmd, mc_audio_rms_db,
} from "./selunecraft_mbt.mjs";

const INIT = JSON.parse(mc_audio_init());
const setP = (p, v, t) => { if (!p) return; try { p.setValueAtTime(v, t); } catch { try { p.value = v; } catch {} } };

export class SoundMixer {
  constructor(baseUrl = "./audio") {
    this.baseUrl = baseUrl.replace(/\/$/, "");
    this.ctx = this.underwaterFilter = this.compressor = this.masterGain = this._meterBuf = null;
    this.buses = { music: null, ambience: null, sfx: null };
    this.analysers = { master: null, music: null, ambience: null, sfx: null };
    this.manifestSchema = this.manifestPromise = this.decodePromise = this.ostPromise = this.ostActiveNode = null;
    this.manifestLoaded = this.proceduralAmbStarted = false;
    this.cueMeta = new Map(); this.cueGains = new Map(); this.buffers = new Map(); this.failedDecodeIds = new Set();
    for (const c of INIT.cues) { this.cueMeta.set(c.id, c); this.cueGains.set(c.id, c.trim); }
    this.musicNodes = { day: null, night: null };
    this.ambienceNodes = { wind: null, cave: null, shrine: null };
    this.longNoiseBuffer = this.procWindGain = this.procShrineGain = null;
    this.ostAlbum = { title: INIT.ost.title, subtitle: INIT.ost.subtitle, tracks: [] };
    this.ostTrackMap = new Map(); this.ostManifestCues = new Map();
    this.ostBuffers = new Map(); this.ostLoadPromises = new Map();
    this.ostRequestSeq = 0; this.ostPendingTrackId = null; this.ostPendingParams = null; this.ostBufferLruMax = 4;
    if (typeof window !== "undefined") window.__selunecraftAudioDebug = () => this.getDebugInfo();
    this.preloadManifest();
    this.preloadOstAlbum();
  }

  _info() { return JSON.parse(mc_audio_ost_cmd("info", "", 0, false, 0)); }
  get muted() { return this._info().muted; }

  preloadManifest() {
    if (this.manifestPromise || typeof fetch !== "function") return this.manifestPromise || Promise.resolve(this.cueMeta.size);
    this.manifestPromise = fetch(`${this.baseUrl}/manifest.json`)
      .then((r) => { if (!r.ok) throw new Error(`HTTP ${r.status}`); return r.json(); })
      .then((doc) => {
        this.manifestSchema = doc.schema || "selunecraft-audio-manifest/2";
        const entries = Array.isArray(doc.cues) ? doc.cues : Object.values(doc.cues || {});
        if (entries.length > 0) {
          this.cueMeta.clear(); this.cueGains.clear();
          for (const c of entries) {
            if (!c?.id) continue;
            const trim = mc_audio_register_cue(c.id, c.filename || `${c.id}.mp3`, c.category || "sfx", c.kind || "sfx", Boolean(c.loop), Boolean(c.spatial), c.target_lufs ?? -16.0);
            this.cueMeta.set(c.id, c); this.cueGains.set(c.id, trim);
          }
        }
        this.manifestLoaded = true;
        if (this.ctx) this._decodeAllBuffers();
        return this.cueMeta.size;
      })
      .catch(() => { this.manifestLoaded = false; return this.cueMeta.size; });
    return this.manifestPromise;
  }

  preloadOstAlbum() {
    if (this.ostPromise || typeof fetch !== "function") return this.ostPromise || Promise.resolve(0);
    const loadAlbum = fetch(`${this.baseUrl}/ost/album.json`).then((r) => (r.ok ? r.json() : null)).then((doc) => {
      if (Array.isArray(doc?.tracks)) {
        this.ostAlbum = { title: doc.title || this.ostAlbum.title, subtitle: doc.subtitle || this.ostAlbum.subtitle, tracks: doc.tracks };
        this.ostTrackMap.clear();
        for (const tr of doc.tracks) if (tr?.id) this.ostTrackMap.set(tr.id, tr);
      }
    }).catch(() => {});
    const loadManifest = fetch(`${this.baseUrl}/ost/manifest.json`).then((r) => (r.ok ? r.json() : null)).then((doc) => {
      const entries = Array.isArray(doc?.cues) ? doc.cues : Object.values(doc?.cues || {});
      this.ostManifestCues.clear();
      for (const c of entries) {
        if (c?.id && c.filename && (c.bytes === undefined || c.bytes > 1024)) {
          this.ostManifestCues.set(c.id, c);
          mc_audio_ost_cmd("mark_rendered", c.id, 0, false, typeof c.target_lufs === "number" ? c.target_lufs : 0);
        }
      }
      return this.ostManifestCues.size;
    }).catch(() => 0);
    this.ostPromise = Promise.all([loadAlbum, loadManifest]).then(([, count]) => {
      const info = this._info();
      if (count > 0 && this.ctx && this.ctx.state === "running" && info.musicActive && info.usingAlbumAudio) {
        this._playOstTrack(info.currentTrackId, 1.8, 0.72, Boolean(info.shouldLoop), 1.8);
      }
      return count;
    });
    return this.ostPromise;
  }

  initGraph() {
    if (this.ctx || typeof window === "undefined") return Boolean(this.ctx);
    const AudioCtx = window.AudioContext || window.webkitAudioContext;
    if (!AudioCtx) return false;
    try {
      this.ctx = new AudioCtx();
      const now = this.ctx.currentTime, c = INIT.compressor;
      this.buses = { music: this.ctx.createGain(), ambience: this.ctx.createGain(), sfx: this.ctx.createGain() };
      this.underwaterFilter = this.ctx.createBiquadFilter();
      this.underwaterFilter.type = "lowpass";
      this.underwaterFilter.frequency.setValueAtTime(INIT.airCutoffHz, now);
      this.underwaterFilter.Q.setValueAtTime(INIT.filterQ, now);
      this.compressor = this.ctx.createDynamicsCompressor();
      this.compressor.threshold.setValueAtTime(c.threshold, now);
      this.compressor.knee.setValueAtTime(c.knee, now);
      this.compressor.ratio.setValueAtTime(c.ratio, now);
      this.compressor.attack.setValueAtTime(c.attack, now);
      this.compressor.release.setValueAtTime(c.release, now);
      this.masterGain = this.ctx.createGain();
      for (const b of Object.values(this.buses)) b.connect(this.underwaterFilter);
      this.underwaterFilter.connect(this.compressor);
      this.compressor.connect(this.masterGain);
      this.masterGain.connect(this.ctx.destination);
      if (typeof this.ctx.createAnalyser === "function") {
        const tap = (n) => { const an = this.ctx.createAnalyser(); an.fftSize = 512; n.connect(an); return an; };
        this.analysers = { master: tap(this.masterGain), music: tap(this.buses.music), ambience: tap(this.buses.ambience), sfx: tap(this.buses.sfx) };
        this._meterBuf = new Float32Array(512);
      }
      this._applyBusTargets(mc_audio_set_volumes(-1, -1, -1, -1, 0.01));
      const len = Math.floor(this.ctx.sampleRate * 2.5), nbuf = this.ctx.createBuffer(1, len, this.ctx.sampleRate), ch = nbuf.getChannelData(0);
      let b0 = 0, b1 = 0, b2 = 0;
      for (let i = 0; i < len; i++) { const w = Math.random() * 2 - 1; b0 = 0.997 * b0 + w * 0.029; b1 = 0.985 * b1 + w * 0.032; b2 = 0.950 * b2 + w * 0.048; ch[i] = Math.max(-1, Math.min(1, (b0 + b1 + b2 + w * 0.02) * 0.8)); }
      this.longNoiseBuffer = nbuf;
      this._decodeAllBuffers();
      return true;
    } catch { this.ctx = null; return false; }
  }

  _applyBusTargets(t) {
    if (!this.ctx || !this.masterGain || !t) return;
    const now = this.ctx.currentTime, o = t.length === 6 ? 1 : 0, tau = t[o + 4];
    this.masterGain.gain.setTargetAtTime(t[o], now, tau);
    this.buses.music?.gain.setTargetAtTime(t[o + 1], now, tau);
    this.buses.ambience?.gain.setTargetAtTime(t[o + 2], now, tau);
    this.buses.sfx?.gain.setTargetAtTime(t[o + 3], now, tau);
  }

  setVolumes(p = {}) { this._applyBusTargets(mc_audio_set_volumes(p.master ?? -1, p.music ?? -1, p.ambience ?? -1, p.sfx ?? -1, 0.04)); }
  getVolumes() { return this._info().volumes; }
  toggleMute() { const t = mc_audio_toggle_mute(); this._applyBusTargets(t); return t[0] > 0.5; }
  setUnderwater(sub) { if (this.ctx && this.underwaterFilter) this.underwaterFilter.frequency.setTargetAtTime(sub ? INIT.underwaterCutoffHz : INIT.airCutoffHz, this.ctx.currentTime, 0.08); }

  updateListener(x, eyeY, z, yaw, pitch) {
    if (!this.ctx?.listener) return;
    const p = mc_audio_listener_pose(x, eyeY, z, yaw, pitch), l = this.ctx.listener, now = this.ctx.currentTime;
    if (l.positionX) {
      setP(l.positionX, p[0], now); setP(l.positionY, p[1], now); setP(l.positionZ, p[2], now);
      setP(l.forwardX, p[3], now); setP(l.forwardY, p[4], now); setP(l.forwardZ, p[5], now);
      setP(l.upX, p[6], now); setP(l.upY, p[7], now); setP(l.upZ, p[8], now);
    } else if (typeof l.setPosition === "function") {
      try { l.setPosition(p[0], p[1], p[2]); l.setOrientation?.(p[3], p[4], p[5], p[6], p[7], p[8]); } catch {}
    }
  }

  _createPanner(cfg) {
    const pan = this.ctx.createPanner(), now = this.ctx.currentTime;
    pan.panningModel = "HRTF"; pan.distanceModel = "inverse";
    pan.refDistance = cfg.refDistance ?? 4.5; pan.maxDistance = cfg.maxDistance ?? 48.0;
    pan.rolloffFactor = cfg.rolloffFactor ?? 0.85; pan.coneInnerAngle = pan.coneOuterAngle = 360;
    if (pan.positionX) { setP(pan.positionX, cfg.x, now); setP(pan.positionY, cfg.y, now); setP(pan.positionZ, cfg.z, now); }
    else pan.setPosition?.(cfg.x, cfg.y, cfg.z);
    return pan;
  }

  _decodeAllBuffers() {
    if (!this.ctx || typeof fetch !== "function" || this.decodePromise) return this.decodePromise || Promise.resolve(0);
    const tasks = [];
    for (const [id, cue] of this.cueMeta.entries()) {
      if (this.buffers.has(id) || this.failedDecodeIds.has(id)) continue;
      tasks.push(
        fetch(`${this.baseUrl}/${cue.filename}`).then((r) => { if (!r.ok) throw new Error(`HTTP ${r.status}`); return r.arrayBuffer(); })
          .then((ab) => (this.ctx ? this.ctx.decodeAudioData(ab.slice(0)) : null))
          .then((buf) => { if (buf) this.buffers.set(id, buf); }).catch(() => { this.failedDecodeIds.add(id); })
      );
    }
    this.decodePromise = Promise.all(tasks).then(() => {
      this._ensureLoopingBeds();
      this._applyMusicCmd(JSON.parse(mc_audio_ost_cmd("sync_music", "", Math.round((this.ctx?.currentTime || 0) * 1000), false, 0.4)));
      return this.buffers.size;
    });
    return this.decodePromise;
  }

  _startLoop(buf, dest, initGain, panCfg = null) {
    const now = this.ctx.currentTime, src = this.ctx.createBufferSource(), gain = this.ctx.createGain();
    src.buffer = buf; src.loop = true; gain.gain.setValueAtTime(initGain, now);
    if (panCfg) { const pan = this._createPanner(panCfg); src.connect(pan); pan.connect(gain); } else src.connect(gain);
    gain.connect(dest); src.start(now);
    return { src, gain };
  }

  _ensureLoopingBeds() {
    if (!this.ctx || !this.buses.music || !this.buses.ambience) return;
    const info = this._info();
    if (!info.musicStarted) {
      for (const [k, id, isN] of [["day", "music_day_meadow", false], ["night", "music_astral_midnight", true]]) {
        const buf = this.buffers.get(id);
        if (!buf) continue;
        const trim = this.cueGains.get(id) ?? 1.0;
        this.musicNodes[k] = { ...this._startLoop(buf, this.buses.music, info.musicActive && (info.activeMusicBed === "night") === isN ? trim : 0.0), trim };
      }
      if (this.musicNodes.day || this.musicNodes.night) mc_audio_ost_cmd("mark_music_started", "", 0, true, 0);
    }
    if (!info.ambienceStarted) {
      const sp = INIT.shrinePos;
      for (const [k, id, pan] of [["wind", "amb_wind_meadow", null], ["cave", "amb_cave_depths", null], ["shrine", "amb_shrine_hum", { x: sp[0], y: sp[1], z: sp[2], refDistance: 3.5, maxDistance: 28.0 }]]) {
        const buf = this.buffers.get(id);
        if (buf) this.ambienceNodes[k] = this._startLoop(buf, this.buses.ambience, 0.0, pan);
      }
      if (this.ambienceNodes.wind || this.ambienceNodes.cave || this.ambienceNodes.shrine) {
        mc_audio_ost_cmd("mark_ambience_started", "", 0, true, 0);
      } else if (!this.proceduralAmbStarted && this.longNoiseBuffer) {
        this.proceduralAmbStarted = true;
        const now = this.ctx.currentTime, ws = this.ctx.createBufferSource(), wf = this.ctx.createBiquadFilter(), osc = this.ctx.createOscillator();
        ws.buffer = this.longNoiseBuffer; ws.loop = true; wf.type = "bandpass"; wf.frequency.setValueAtTime(320, now);
        this.procWindGain = this.ctx.createGain(); this.procWindGain.gain.setValueAtTime(0, now);
        ws.connect(wf); wf.connect(this.procWindGain); this.procWindGain.connect(this.buses.ambience); ws.start(now);
        osc.type = "sine"; osc.frequency.setValueAtTime(196, now);
        this.procShrineGain = this.ctx.createGain(); this.procShrineGain.gain.setValueAtTime(0, now);
        osc.connect(this.procShrineGain); this.procShrineGain.connect(this.buses.ambience); osc.start(now);
      }
    }
  }

  _applyMusicCmd(cmd) {
    if (!this.ctx || !cmd?.changed || cmd.ramp === "hold") return;
    const now = this.ctx.currentTime;
    for (const [node, target] of [[this.musicNodes.day, cmd.dayTarget], [this.musicNodes.night, cmd.nightTarget]]) {
      if (!node) continue;
      const g = node.gain.gain;
      g.cancelScheduledValues(now);
      if (cmd.ramp === "linear") { g.setValueAtTime(g.value, now); g.linearRampToValueAtTime(target, now + Math.max(0.05, cmd.rampParam)); }
      else g.setTargetAtTime(target, now, Math.max(0.05, cmd.rampParam));
    }
  }

  _fadeLegacyBeds(fadeSec = 1.8) {
    if (!this.ctx) return;
    const now = this.ctx.currentTime, tau = Math.max(0.08, fadeSec * 0.35);
    for (const n of [this.musicNodes.day, this.musicNodes.night]) {
      if (n) { n.gain.gain.cancelScheduledValues(now); n.gain.gain.setTargetAtTime(0, now, tau); }
    }
  }

  _disconnectOstNode(node) {
    if (!node) return;
    try { node.src?.disconnect(); } catch {}
    try { node.gain?.disconnect(); } catch {}
  }

  _getCachedOstBuffer(trackId) {
    if (!this.ostBuffers.has(trackId)) return null;
    const buf = this.ostBuffers.get(trackId);
    this.ostBuffers.delete(trackId);
    this.ostBuffers.set(trackId, buf);
    return buf;
  }

  _cacheOstBuffer(trackId, buf) {
    if (!buf) return;
    this.ostBuffers.delete(trackId);
    this.ostBuffers.set(trackId, buf);
    while (this.ostBuffers.size > this.ostBufferLruMax) {
      let evicted = false;
      for (const k of this.ostBuffers.keys()) {
        if (k !== trackId && k !== this.ostActiveNode?.id && k !== this.ostPendingTrackId) {
          this.ostBuffers.delete(k);
          evicted = true;
          break;
        }
      }
      if (!evicted) break;
    }
  }

  _playOstTrack(trackId, crossfadeSec, trimGain, looping, fadeLegacySec) {
    if (!this.ctx || !this.buses.music || !this.ostManifestCues.has(trackId)) return;
    const initInfo = this._info();
    const effectiveLoop = initInfo.mode === "album" ? false : Boolean(looping);
    if (this.ostActiveNode?.id === trackId) {
      this.ostRequestSeq++;
      this.ostPendingTrackId = null;
      this.ostPendingParams = null;
      this.ostActiveNode.src.loop = effectiveLoop;
      const now = this.ctx.currentTime;
      this.ostActiveNode.gain.gain.cancelScheduledValues(now);
      this.ostActiveNode.gain.gain.setTargetAtTime(this.ostActiveNode.trim, now, 0.25);
      return;
    }
    if (this.ostPendingTrackId === trackId) {
      this.ostPendingParams = { crossfadeSec, trimGain, looping: effectiveLoop, fadeLegacySec };
      return;
    }
    const seq = ++this.ostRequestSeq;
    this.ostPendingTrackId = trackId;
    this.ostPendingParams = { crossfadeSec, trimGain, looping: effectiveLoop, fadeLegacySec };
    const start = (buf) => {
      if (seq !== this.ostRequestSeq) return;
      const params = this.ostPendingParams || { crossfadeSec, trimGain, looping: effectiveLoop, fadeLegacySec };
      this.ostPendingTrackId = null;
      this.ostPendingParams = null;
      if (!buf || !this.ctx || this.ctx.state !== "running" || !this.buses.music) return;
      const live = this._info();
      if (live.currentTrackId !== trackId) return;
      if (!live.musicActive && live.mode !== "album") return;
      const finalLoop = Boolean(live.shouldLoop);
      if (this.ostActiveNode?.id === trackId) {
        this.ostActiveNode.src.loop = finalLoop;
        return;
      }
      const now = this.ctx.currentTime;
      if (this.ostActiveNode) {
        const p = this.ostActiveNode, dur = Math.max(0.08, params.crossfadeSec);
        this.ostActiveNode = null;
        p.src.onended = () => this._disconnectOstNode(p);
        try { p.gain.gain.cancelScheduledValues(now); p.gain.gain.setValueAtTime(p.gain.gain.value, now); p.gain.gain.linearRampToValueAtTime(0.0001, now + dur); p.src.stop(now + dur + 0.08); } catch { this._disconnectOstNode(p); }
      }
      this._fadeLegacyBeds(params.fadeLegacySec);
      const src = this.ctx.createBufferSource(), gain = this.ctx.createGain();
      src.buffer = buf; src.loop = finalLoop;
      gain.gain.setValueAtTime(0.0001, now);
      gain.gain.linearRampToValueAtTime(params.trimGain, now + Math.max(0.35, params.crossfadeSec));
      src.connect(gain); gain.connect(this.buses.music);
      src.onended = () => {
        this._disconnectOstNode({ src, gain });
        if (this.ostActiveNode?.src === src) {
          this.ostActiveNode = null;
          mc_audio_ost_cmd("mark_stopped", "", 0, false, 0);
          this._applyOstAction(JSON.parse(mc_audio_ost_cmd("on_ended", "", 0, false, 0)).action);
        }
      };
      src.start(now);
      this.ostActiveNode = { id: trackId, src, gain, trim: params.trimGain };
      mc_audio_ost_cmd("mark_started", trackId, 0, false, 0);
    };
    const cached = this._getCachedOstBuffer(trackId);
    if (cached) { start(cached); return; }
    if (!this.ostLoadPromises.has(trackId)) {
      const meta = this.ostManifestCues.get(trackId);
      this.ostLoadPromises.set(trackId, fetch(`${this.baseUrl}/ost/${meta.filename}`)
        .then((r) => { if (!r.ok) throw new Error(`HTTP ${r.status}`); return r.arrayBuffer(); })
        .then((ab) => (this.ctx ? this.ctx.decodeAudioData(ab.slice(0)) : null))
        .then((b) => { this.ostLoadPromises.delete(trackId); if (b) this._cacheOstBuffer(trackId, b); return b; })
        .catch(() => { this.ostLoadPromises.delete(trackId); return null; }));
    }
    this.ostLoadPromises.get(trackId).then(start);
  }

  _applyOstAction(act) {
    if (!act || act.kind === "none") return;
    if (act.kind === "play") this._playOstTrack(act.trackId, act.crossfadeSec, act.trimGain, act.looping, act.fadeLegacySec);
    else if (act.kind === "fade_out") {
      this.ostRequestSeq++;
      this.ostPendingTrackId = null;
      this.ostPendingParams = null;
      this._fadeLegacyBeds(act.fadeLegacySec);
      if (this.ctx && this.ostActiveNode) {
        this.ostActiveNode.gain.gain.cancelScheduledValues(this.ctx.currentTime);
        this.ostActiveNode.gain.gain.setTargetAtTime(0, this.ctx.currentTime, act.tauSec);
      }
    } else if (act.kind === "fallback_bed") {
      this.ostRequestSeq++;
      this.ostPendingTrackId = null;
      this.ostPendingParams = null;
      this._ensureLoopingBeds();
      this._applyMusicCmd(JSON.parse(mc_audio_ost_cmd("update_music", "", Math.round((this.ctx?.currentTime || 0) * 1000), true, act.bed === "night" ? 0.75 : 0.25)));
    }
  }

  startPlaying(tod = 0.25) {
    this.unlock();
    const res = JSON.parse(mc_audio_ost_cmd("start_playing", "", Math.round((this.ctx?.currentTime || 0) * 1000), true, tod));
    if (this.ctx?.state === "running") {
      this._ensureLoopingBeds();
      this._applyOstAction(res.action);
      if (!this.ostActiveNode) this._applyMusicCmd(res.music);
    }
  }

  unlock() {
    if (typeof window === "undefined") return;
    if (!this.ctx) this.initGraph();
    if (!this.ctx) return;
    const onRun = () => {
      this._applyBusTargets(mc_audio_set_volumes(-1, -1, -1, -1, 0.02));
      if (this.buffers.size > 0) {
        this._ensureLoopingBeds();
        if (!this.ostActiveNode) this._applyMusicCmd(JSON.parse(mc_audio_ost_cmd("sync_music", "", Math.round(this.ctx.currentTime * 1000), false, 0.35)));
      } else if (!this.decodePromise) this._decodeAllBuffers();
      const info = this._info();
      if (info.usingAlbumAudio && (info.musicActive || info.mode === "album")) {
        this._playOstTrack(info.currentTrackId, 1.2, 0.72, Boolean(info.shouldLoop), 1.2);
      }
    };
    if (this.ctx.state === "suspended") this.ctx.resume().then(onRun).catch(() => {});
    else if (this.ctx.state === "running") onRun();
  }

  updateMusic(tod, active = true) {
    this._applyMusicCmd(JSON.parse(mc_audio_ost_cmd("update_music", "", Math.round((this.ctx?.currentTime || 0) * 1000), Boolean(active), typeof tod === "number" ? tod : 0.25)));
  }

  updateAmbient(o = {}) {
    const nowSec = this.ctx ? this.ctx.currentTime : 0;
    const nowMs = typeof performance !== "undefined" ? performance.now() : Date.now();
    const cmds = JSON.parse(mc_audio_update_ambient(
      o.distToShrine ?? 30, Boolean(o.isNight), typeof o.tod === "number" ? o.tod : -1, Boolean(o.eyeInWater),
      o.playerY ?? 20, (o.skyLight ?? 15) | 0, o.biome || "Moonmeadow", o.openScreen || "",
      Boolean(o.nearbyHostile), Boolean(o.nearWorldEdge), o.moonbitOstTrack || "", o.active ?? true,
      nowSec, nowMs, this.musicNodes.day ? this.musicNodes.day.gain.gain.value : 1, this.musicNodes.night ? this.musicNodes.night.gain.gain.value : 1
    ));
    if (this.ctx && this.underwaterFilter && cmds.filter.changed) this.underwaterFilter.frequency.setTargetAtTime(cmds.filter.cutoffHz, nowSec, cmds.filter.tauSec);
    this._applyOstAction(cmds.ostAction);
    this._applyMusicCmd(cmds.music);
    if (!this.ctx) return;
    const a = cmds.ambience;
    this.ambienceNodes.wind?.gain.gain.setTargetAtTime(a.windGain, nowSec, a.windTau);
    this.ambienceNodes.cave?.gain.gain.setTargetAtTime(a.caveGain, nowSec, a.caveTau);
    this.ambienceNodes.shrine?.gain.gain.setTargetAtTime(a.shrineGain, nowSec, a.shrineTau);
    if (this.proceduralAmbStarted && this.procWindGain && this.procShrineGain) {
      this.procWindGain.gain.setTargetAtTime(a.procWindGain, nowSec, a.procTau);
      this.procShrineGain.gain.setTargetAtTime(a.procShrineGain, nowSec, a.procTau);
    }
  }

  _execCue(raw) {
    if (!raw || (!this.ctx && !this.initGraph()) || !this.ctx) return false;
    if (this.ctx.state === "suspended") this.ctx.resume().catch(() => {});
    const cmd = JSON.parse(raw), bus = this.buses[cmd.bus] || this.buses.sfx;
    if (!bus) return false;
    const now = this.ctx.currentTime, buf = this.buffers.get(cmd.cueId);
    if (!buf) {
      mc_audio_ost_cmd("record_fallback", "", 0, false, 0);
      const t = cmd.fallbackTone, osc = this.ctx.createOscillator(), g = this.ctx.createGain();
      osc.type = t.waveform || "triangle"; osc.frequency.setValueAtTime(t.startHz, now);
      osc.frequency.exponentialRampToValueAtTime(Math.max(24, t.endHz), now + t.durationSec);
      g.gain.setValueAtTime(0.001, now); g.gain.linearRampToValueAtTime(t.amplitude, now + 0.01);
      g.gain.exponentialRampToValueAtTime(0.0008, now + t.durationSec);
      osc.connect(g); g.connect(this.buses.sfx);
      osc.onended = () => { try { osc.disconnect(); g.disconnect(); } catch {} };
      osc.start(now); osc.stop(now + t.durationSec + 0.015);
      return true;
    }
    const src = this.ctx.createBufferSource(), cg = this.ctx.createGain();
    src.buffer = buf;
    if (cmd.playbackRate !== 1) src.playbackRate.setValueAtTime(cmd.playbackRate, now);
    cg.gain.setValueAtTime(cmd.gain, now);
    let pan = null;
    if (cmd.spatial && cmd.panner) { pan = this._createPanner(cmd.panner); src.connect(pan); pan.connect(cg); }
    else src.connect(cg);
    cg.connect(bus);
    src.onended = () => { try { src.disconnect(); pan?.disconnect(); cg.disconnect(); } catch {} };
    src.start(now);
    return true;
  }

  _plan(kind, argStr = "", argInt = 0, opts = {}) {
    const hp = typeof opts?.x === "number" && typeof opts?.y === "number" && typeof opts?.z === "number";
    return this._execCue(mc_audio_plan_cue(kind, argStr, argInt | 0, opts?.gain ?? -1, opts?.playbackRate ?? -1, hp, hp ? opts.x : 0, hp ? opts.y : 0, hp ? opts.z : 0));
  }

  playCue(id, opts = {}) { return this._plan("cue", id, 0, opts); }
  playBreak(bid, pos = null, opts = null) { this.unlock(); return this._plan("break", "", bid, { ...(pos || {}), ...(opts || {}) }); }
  playPlace(bid, pos = null) { this.unlock(); return this._plan("place", "", bid, pos || {}); }
  playSplash(entering = true, pos = null) { return this._plan("splash", "", entering ? 1 : 0, pos || {}); }
  playLand(spd = 5) { return this._plan("land", "", 0, { gain: spd }); }
  playSlot() { this.unlock(); return this._plan("slot"); }
  playUiClick() { this.unlock(); return this._plan("ui_click"); }
  playCraft() { this.unlock(); return this._plan("craft"); }
  playChestOpen(pos = null) { this.unlock(); return this._plan("chest_open", "", 0, pos || {}); }
  playSmelt(pos = null) { this.unlock(); return this._plan("smelt", "", 0, pos || {}); }
  playEat() { this.unlock(); return this._plan("eat"); }
  playHurt() { this.unlock(); return this._plan("hurt"); }
  playShrineChime(pos = null) { this.unlock(); return this._plan("shrine_chime", "", 0, pos || {}); }

  playToggleTime(isMid) {
    this.unlock();
    const res = JSON.parse(mc_audio_plan_cue("toggle_time", "", isMid ? 1 : 0, 1, 1, false, this.ctx?.currentTime || 0, 0, 0));
    this._applyMusicCmd(res.music);
    return res.cue ? this._execCue(JSON.stringify(res.cue)) : false;
  }

  consumeEvents(raw) {
    if (!raw) return 0;
    let list = raw;
    if (typeof raw === "string") { if (raw.length < 3) return 0; try { list = JSON.parse(raw); } catch { return 0; } }
    let n = 0;
    if (Array.isArray(list)) for (const ev of list) if (ev?.cue && this._plan("frame_event", ev.cue, 0, ev)) n++;
    return n;
  }

  updateFootsteps(d, o = {}) { return this._execCue(mc_audio_footstep(d, Boolean(o.inWater), o.onGround ?? true, Boolean(o.flying), (o.groundBlockId ?? 1) | 0, o.active ?? true, 0, false, false)); }
  playStep(inW = false, spr = false, bid = 1) { return this._execCue(mc_audio_footstep(0, inW, true, false, bid | 0, true, typeof performance !== "undefined" ? performance.now() : Date.now(), true, spr)); }
  setOstMode(mode) {
    const info = JSON.parse(mc_audio_ost_cmd("set_mode", mode === "album" ? "album" : "adaptive", 0, false, 0));
    if (this.ostActiveNode?.src) this.ostActiveNode.src.loop = Boolean(info.shouldLoop);
    if (this.ostPendingParams) this.ostPendingParams.looping = Boolean(info.shouldLoop);
    return info.mode;
  }

  selectOstTrack(idOrIdx, { preview = false } = {}) {
    this.unlock();
    const res = JSON.parse(typeof idOrIdx === "number"
      ? mc_audio_ost_cmd("select_index", "", idOrIdx | 0, Boolean(preview), 0)
      : mc_audio_ost_cmd("select_id", String(idOrIdx || ""), 0, Boolean(preview), 0));
    this._applyOstAction(res.action);
    return this.ostTrackMap.get(res.info.currentTrackId) || { id: res.info.currentTrackId, title: res.info.currentTrackTitle };
  }

  stepOstTrack(delta = 1, { preview = false } = {}) {
    this.unlock();
    const res = JSON.parse(mc_audio_ost_cmd("step", "", delta | 0, Boolean(preview), 0));
    this._applyOstAction(res.action);
    return this.ostTrackMap.get(res.info.currentTrackId) || { id: res.info.currentTrackId, title: res.info.currentTrackTitle };
  }

  getOstInfo() {
    const i = this._info(), cur = this.ostTrackMap.get(i.currentTrackId) || null;
    return {
      title: this.ostAlbum.title || i.title, subtitle: this.ostAlbum.subtitle || i.subtitle,
      trackCount: this.ostAlbum.tracks.length || i.trackCount, renderedCount: i.renderedCount,
      mode: i.mode, usingAlbumAudio: i.usingAlbumAudio, currentTrackId: i.currentTrackId,
      currentTrackNumber: i.currentTrackNumber, currentTrackTitle: cur?.title || i.currentTrackTitle,
      currentTrackSubtitle: cur?.subtitle || "", currentKeyMode: cur?.key_mode || i.currentKeyMode,
      currentChapter: cur?.chapter || "", tracks: this.ostAlbum.tracks,
    };
  }

  _rms(an) {
    if (!an || !this._meterBuf) return 0;
    try { an.getFloatTimeDomainData(this._meterBuf); let s = 0; for (let i = 0; i < this._meterBuf.length; i++) s += this._meterBuf[i] ** 2; return Math.sqrt(s / this._meterBuf.length); }
    catch { return 0; }
  }

  getDebugInfo() {
    const i = this._info(), all = Array.from(this.cueMeta.keys()).sort();
    const mR = this._rms(this.analysers.master), muR = this._rms(this.analysers.music), aR = this._rms(this.analysers.ambience), sR = this._rms(this.analysers.sfx);
    return {
      schema: this.manifestSchema || "selunecraft-audio-manifest/2", manifestLoaded: this.manifestLoaded,
      totalCues: this.cueMeta.size, loadedCues: this.buffers.size,
      decodedCueIds: Array.from(this.buffers.keys()).sort(), missingCueIds: all.filter((id) => !this.buffers.has(id)),
      failedDecodeIds: Array.from(this.failedDecodeIds).sort(), fallbackCount: i.fallbackCount,
      contextState: this.ctx ? this.ctx.state : "uninitialized", eyeUnderwater: i.eyeUnderwater,
      underwaterCutoffHz: this.underwaterFilter ? Math.round(this.underwaterFilter.frequency.value) : i.eyeUnderwater ? INIT.underwaterCutoffHz : INIT.airCutoffHz,
      underwaterTargetHz: INIT.underwaterCutoffHz, airCutoffHz: INIT.airCutoffHz,
      activeMusicBed: i.activeMusicBed, musicActive: i.musicActive, musicStarted: i.musicStarted,
      musicDayGain: this.musicNodes.day ? Number(this.musicNodes.day.gain.gain.value.toFixed(3)) : 0,
      musicNightGain: this.musicNodes.night ? Number(this.musicNodes.night.gain.gain.value.toFixed(3)) : 0,
      ambienceStarted: i.ambienceStarted, crossfadeDurationSec: INIT.crossfadeSec,
      footstepStrideBlocks: INIT.footstepStrideBlocks, shrinePannerPos: [...INIT.shrinePos],
      volumes: i.volumes, muted: i.muted, buses: ["music", "ambience", "sfx"],
      graph: { hasContext: Boolean(this.ctx), hasMusicBus: Boolean(this.buses.music), hasAmbienceBus: Boolean(this.buses.ambience), hasSfxBus: Boolean(this.buses.sfx), hasUnderwaterLowpass: Boolean(this.underwaterFilter), hasDynamicsCompressor: Boolean(this.compressor), hasMasterGain: Boolean(this.masterGain), spatialPanningModel: "HRTF" },
      lastCue: i.lastCue, eventsPlayed: i.eventsPlayed, ost: this.getOstInfo(),
      meters: { masterRms: +mR.toFixed(5), masterDb: +mc_audio_rms_db(mR).toFixed(1), musicRms: +muR.toFixed(5), musicDb: +mc_audio_rms_db(muR).toFixed(1), ambienceRms: +aR.toFixed(5), ambienceDb: +mc_audio_rms_db(aR).toFixed(1), sfxRms: +sR.toFixed(5), sfxDb: +mc_audio_rms_db(sR).toFixed(1), audible: mR > 0.001 },
    };
  }
}

export { SoundMixer as SoundSynth };
