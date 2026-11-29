/**
 * SelûneCraft v2 — Streaming Dual-Deck OST + 3-Bus Web Audio SFX/Ambience Driver (`web/audio.js`)
 * - Streams all 10 OST chapters through reusable HTMLAudioElement decks routed into the Web Audio
 *   music bus (instant ~50 ms start, zero 3.5 MB decodeAudioData stall, real post-master metering,
 *   automatic direct-output fallback if MediaElementAudioSourceNode is unavailable).
 * - Decodes all 23 SFX/ambience cues independently with bounded concurrency and per-bed procedural
 *   fallback so one stalled cue never silences startup.
 * - Coalesces gesture-driven resume(), recovers from suspended/interrupted/closed AudioContext states,
 *   guards stale onended events with track ID + request sequence, and dirty-checks listener poses.
 */

import {
  mc_audio_init, mc_audio_register_cue, mc_audio_set_volumes, mc_audio_toggle_mute,
  mc_audio_listener_pose, mc_audio_update_ambient, mc_audio_plan_cue,
  mc_audio_footstep, mc_audio_ost_cmd, mc_audio_rms_db,
} from "./selunecraft_mbt.mjs";

const INIT = JSON.parse(mc_audio_init());
const setP = (p, v, t) => { if (!p) return; try { p.setValueAtTime(v, t); } catch { try { p.value = v; } catch {} } };
const clamp = (v, lo, hi) => (Number.isFinite(v) ? Math.max(lo, Math.min(hi, v)) : lo);
const MASTER_BOOST = 1.35;
const OST_LOUDNESS_BOOST = 1.15;
const MAX_DECODE_CONCURRENCY = 6;
const MAX_OST_RETRIES = 2;

function isCrossOriginUrl(url) {
  try {
    if (typeof window === "undefined" || !window.location?.href) return false;
    return new URL(url, window.location.href).origin !== window.location.origin;
  } catch {
    return false;
  }
}

export class SoundMixer {
  constructor(baseUrl = "./audio") {
    this.baseUrl = baseUrl.replace(/\/$/, "");
    this.ctx = this.underwaterFilter = this.compressor = this.masterGain = this._meterBuf = null;
    this.buses = { music: null, ambience: null, sfx: null };
    this.analysers = { master: null, music: null, ambience: null, sfx: null };
    this.manifestSchema = this.manifestPromise = this.decodePromise = this.ostPromise = this.ostActiveNode = null;
    this.manifestLoaded = false;
    this.procWindStarted = false;
    this.procShrineStarted = false;
    this.cueMeta = new Map(); this.cueGains = new Map();
    this.buffers = new Map(); this.bufferUrlKey = new Map();
    this.inFlightDecodes = new Set(); this.failedDecodeIds = new Set();
    this._decodeWorkersActive = 0; this._decodeQueue = []; this._decodeQueuedIds = new Set();
    for (const c of INIT.cues) { this.cueMeta.set(c.id, c); this.cueGains.set(c.id, c.trim); }
    this.musicNodes = { day: null, night: null };
    this.ambienceNodes = { wind: null, cave: null, shrine: null };
    this.longNoiseBuffer = this.procWindGain = this.procShrineGain = null;
    this.ostAlbum = { title: INIT.ost.title, subtitle: INIT.ost.subtitle, tracks: [] };
    this.ostTrackMap = new Map(); this.ostManifestCues = new Map();
    this.ostBuffers = new Map(); this.ostLoadPromises = new Map();
    this.ostRequestSeq = 0; this.ostPendingTrackId = null; this.ostPendingParams = null; this.ostBufferLruMax = 4;
    this.ostRetryCounts = new Map(); this.ostRetryNotBefore = new Map();

    // Streaming dual-deck HTMLAudioElement pool (routed into buses.music when AudioContext is active)
    this.ostDecks = [];
    if (typeof Audio === "function") {
      for (let i = 0; i < 2; i++) {
        const el = new Audio();
        el.preload = "auto";
        el.volume = 1.0;
        this.ostDecks.push({ el, mediaSrc: null, gainNode: null, routed: false, fadeTimer: null, fading: false });
      }
    }
    this.ostDeckIdx = 0;
    this.ostActiveDeck = null; // { slot, id, trim, looping, seq, started, fadeLegacySec, crossfadeSec }
    this.ostLoadingDeck = null; // { slot, id, trim, looping, seq }
    this.ostDesiredTrack = null; // { trackId, crossfadeSec, trimGain, looping, fadeLegacySec }
    this.pendingOstPlay = false;
    this.hasPlayedUnlockChime = false;
    this._resumeInFlight = null;
    this._resumeAttempts = 0;
    this._lastListenerPose = null;
    this._listenerWrites = 0;
    this.lastError = "";
    this._lastVol = { master: 1.0, music: 0.75, ambience: 0.80, sfx: 0.90 };

    if (typeof window !== "undefined") window.__selunecraftAudioDebug = () => this.getDebugInfo();
    this.preloadManifest();
    this.preloadOstAlbum();
  }

  _info() { return JSON.parse(mc_audio_ost_cmd("info", "", 0, false, 0)); }
  get muted() { return this._info().muted; }

  _recordError(tag, err) {
    const msg = err?.name ? `${err.name}: ${err.message || ""}` : String(err || "unknown");
    this.lastError = `${tag}: ${msg}`.trim();
  }

  _computeOstDeckDirectVolume(trimGain = 0.85) {
    const info = this._info();
    if (info.muted) return 0;
    const v = info.volumes || this._lastVol;
    const m = typeof v.master === "number" ? v.master : 1.0;
    const mu = typeof v.music === "number" ? v.music : 0.75;
    return clamp(m * mu * clamp(trimGain, 0.45, 1.15) * OST_LOUDNESS_BOOST, 0, 1);
  }

  _isOstDeckActivelyPlaying() {
    const d = this.ostActiveDeck?.slot?.el;
    return Boolean(d && !d.paused && !d.ended && (this.ostActiveDeck.started || d.readyState >= 2));
  }

  _ostOwnsMusicBus() {
    return this._isOstDeckActivelyPlaying() || Boolean(this.ostActiveNode);
  }

  isAudioRunning() {
    if (this.ctx) return this.ctx.state === "running";
    const slot = this.ostActiveDeck?.slot;
    const unroutedDeckPlaying = Boolean(slot && !slot.routed && slot.el && !slot.el.paused && !slot.el.ended);
    return unroutedDeckPlaying;
  }

  _ensureDeckRouted(slot) {
    if (!slot?.el || slot.routed || !this.ctx || !this.buses.music) return slot?.routed || false;
    if (typeof this.ctx.createMediaElementSource !== "function") return false;
    try {
      const mediaSrc = this.ctx.createMediaElementSource(slot.el);
      const gainNode = this.ctx.createGain();
      gainNode.gain.setValueAtTime(0.0, this.ctx.currentTime);
      mediaSrc.connect(gainNode);
      gainNode.connect(this.buses.music);
      slot.mediaSrc = mediaSrc;
      slot.gainNode = gainNode;
      slot.routed = true;
      slot.el.volume = 1.0;
      slot.el.muted = false;
      return true;
    } catch (err) {
      this._recordError("media_element_source", err);
      return false;
    }
  }

  _syncOstDeckVolumes() {
    const info = this._info();
    if (this.ostActiveDeck?.slot) {
      const { slot, trim } = this.ostActiveDeck;
      if (slot.routed && slot.gainNode && this.ctx) {
        slot.el.muted = false;
        slot.el.volume = 1.0;
        if (!slot.fading && this.ostActiveDeck.started) {
          const targetGain = clamp(trim * OST_LOUDNESS_BOOST, 0.4, 1.35);
          slot.gainNode.gain.setTargetAtTime(targetGain, this.ctx.currentTime, 0.08);
        }
      } else {
        slot.el.muted = Boolean(info.muted);
        const target = this._computeOstDeckDirectVolume(trim);
        if (!slot.fading) slot.el.volume = info.muted ? 0 : target;
      }
    }
    for (const s of this.ostDecks) {
      if (s !== this.ostActiveDeck?.slot && !s.routed) {
        s.el.muted = Boolean(info.muted);
      }
    }
  }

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
            const fname = c.filename || `${c.id}.mp3`;
            const trim = mc_audio_register_cue(c.id, fname, c.category || "sfx", c.kind || "sfx", Boolean(c.loop), Boolean(c.spatial), c.target_lufs ?? -16.0);
            this.cueMeta.set(c.id, { ...c, filename: fname });
            this.cueGains.set(c.id, trim);
            if (this.bufferUrlKey.get(c.id) && this.bufferUrlKey.get(c.id) !== fname) {
              this.buffers.delete(c.id);
              this.failedDecodeIds.delete(c.id);
            }
          }
        }
        this.manifestLoaded = true;
        if (this.ctx && this.ctx.state !== "closed") this._decodePendingCues();
        return this.cueMeta.size;
      })
      .catch((err) => { this._recordError("manifest", err); this.manifestLoaded = false; return this.cueMeta.size; });
    return this.manifestPromise;
  }

  preloadOstAlbum() {
    if (this.ostPromise || typeof fetch !== "function") return this.ostPromise || Promise.resolve(0);
    // Load playable manifest independently of album metadata so slow/failed album.json never blocks audio!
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
          const lufs = typeof c.integrated_lufs === "number" ? c.integrated_lufs : (typeof c.target_lufs === "number" ? c.target_lufs : 0);
          mc_audio_ost_cmd("mark_rendered", c.id, 0, false, lufs);
        }
      }
      if (this.ostManifestCues.size > 0 && this.ctx?.state === "running") {
        this._reconcileOnRunning();
      }
      return this.ostManifestCues.size;
    }).catch((err) => { this._recordError("ost_manifest", err); return 0; });
    this.ostPromise = Promise.all([loadAlbum, loadManifest]).then(([, count]) => count);
    return this.ostPromise;
  }

  _resetGraph() {
    if (this.ctx) {
      try { this.ctx.onstatechange = null; } catch {}
      try { if (this.ctx.state !== "closed") this.ctx.close?.(); } catch {}
    }
    this.ctx = this.underwaterFilter = this.compressor = this.masterGain = this._meterBuf = null;
    this.buses = { music: null, ambience: null, sfx: null };
    this.analysers = { master: null, music: null, ambience: null, sfx: null };
    this.musicNodes = { day: null, night: null };
    this.ambienceNodes = { wind: null, cave: null, shrine: null };
    this.longNoiseBuffer = this.procWindGain = this.procShrineGain = null;
    this.procWindStarted = this.procShrineStarted = false;
    this.ostActiveNode = null;
    this._resumeInFlight = null;
    this._lastListenerPose = null;
    mc_audio_ost_cmd("mark_music_started", "", 0, false, 0);
    mc_audio_ost_cmd("mark_ambience_started", "", 0, false, 0);
    // Recreate deck elements because MediaElementAudioSourceNode binds permanently to one AudioContext
    if (typeof Audio === "function") {
      for (const s of this.ostDecks) {
        if (s.fadeTimer) { clearInterval(s.fadeTimer); s.fadeTimer = null; }
        try { s.el.pause(); } catch {}
      }
      this.ostDecks = [];
      for (let i = 0; i < 2; i++) {
        const el = new Audio();
        el.preload = "auto";
        el.volume = 1.0;
        this.ostDecks.push({ el, mediaSrc: null, gainNode: null, routed: false, fadeTimer: null, fading: false });
      }
      this.ostActiveDeck = null;
      this.ostLoadingDeck = null;
    }
  }

  initGraph() {
    if (this.ctx && this.ctx.state === "closed") this._resetGraph();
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
      this.compressor.threshold.setValueAtTime(Math.max(-2.5, c.threshold), now);
      this.compressor.knee.setValueAtTime(Math.min(8, c.knee), now);
      this.compressor.ratio.setValueAtTime(Math.min(3.0, c.ratio), now);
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
      this.ctx.onstatechange = () => {
        if (this.ctx?.state === "running") this._reconcileOnRunning();
      };
      this._decodePendingCues();
      if (this.ctx.state === "running") this._reconcileOnRunning();
      return true;
    } catch (err) {
      this._recordError("init_graph", err);
      this._resetGraph();
      return false;
    }
  }

  _applyBusTargets(t) {
    if (this.ctx && this.ctx.state !== "closed" && this.masterGain && t) {
      const now = this.ctx.currentTime, o = t.length === 6 ? 1 : 0, tau = t[o + 4];
      this.masterGain.gain.setTargetAtTime(clamp(t[o] * MASTER_BOOST, 0, 2.0), now, tau);
      this.buses.music?.gain.setTargetAtTime(t[o + 1], now, tau);
      this.buses.ambience?.gain.setTargetAtTime(t[o + 2], now, tau);
      this.buses.sfx?.gain.setTargetAtTime(clamp(t[o + 3] * 1.15, 0, 2.5), now, tau);
    }
    this._syncOstDeckVolumes();
  }

  setVolumes(p = {}) {
    this._lastVol = {
      master: p.master ?? this._lastVol.master,
      music: p.music ?? this._lastVol.music,
      ambience: p.ambience ?? this._lastVol.ambience,
      sfx: p.sfx ?? this._lastVol.sfx,
    };
    this._applyBusTargets(mc_audio_set_volumes(p.master ?? -1, p.music ?? -1, p.ambience ?? -1, p.sfx ?? -1, 0.04));
  }
  getVolumes() { return this._info().volumes; }
  toggleMute() { const t = mc_audio_toggle_mute(); this._applyBusTargets(t); return t[0] > 0.5; }
  setUnderwater(sub) { if (this.ctx && this.ctx.state !== "closed" && this.underwaterFilter) this.underwaterFilter.frequency.setTargetAtTime(sub ? INIT.underwaterCutoffHz : INIT.airCutoffHz, this.ctx.currentTime, 0.08); }

  updateListener(x, eyeY, z, yaw, pitch) {
    if (!this.ctx?.listener || this.ctx.state !== "running") return;
    const prev = this._lastListenerPose;
    if (prev &&
      Math.abs(prev[0] - x) < 1e-4 &&
      Math.abs(prev[1] - eyeY) < 1e-4 &&
      Math.abs(prev[2] - z) < 1e-4 &&
      Math.abs(prev[3] - yaw) < 1e-4 &&
      Math.abs(prev[4] - pitch) < 1e-4) {
      return;
    }
    this._lastListenerPose = [x, eyeY, z, yaw, pitch];
    this._listenerWrites++;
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

  _decodePendingCues() {
    if (!this.ctx || this.ctx.state === "closed" || typeof fetch !== "function") return Promise.resolve(this.buffers.size);
    const priorityOrder = [
      "music_day_meadow", "music_astral_midnight", "shrine_chime",
      "amb_wind_meadow", "amb_cave_depths", "amb_shrine_hum",
      "ui_click", "hotbar_slot",
    ];
    const prioIdx = new Map(priorityOrder.map((id, i) => [id, i]));
    let added = false;
    for (const [id, cue] of this.cueMeta.entries()) {
      if (this.buffers.has(id) || this.inFlightDecodes.has(id) || this.failedDecodeIds.has(id) || this._decodeQueuedIds.has(id)) continue;
      this._decodeQueuedIds.add(id);
      this._decodeQueue.push([id, cue]);
      added = true;
    }
    if (added) {
      this._decodeQueue.sort((a, b) => (prioIdx.get(a[0]) ?? 99) - (prioIdx.get(b[0]) ?? 99));
    }
    if (this._decodeQueue.length === 0) return this.decodePromise || Promise.resolve(this.buffers.size);

    const runOne = ([id, cue]) => {
      this.inFlightDecodes.add(id);
      const url = `${this.baseUrl}/${cue.filename}`;
      return fetch(url)
        .then((r) => { if (!r.ok) throw new Error(`HTTP ${r.status}`); return r.arrayBuffer(); })
        .then((ab) => (this.ctx && this.ctx.state !== "closed" ? this.ctx.decodeAudioData(ab) : null))
        .then((buf) => {
          this.inFlightDecodes.delete(id);
          if (buf) {
            this.buffers.set(id, buf);
            this.bufferUrlKey.set(id, cue.filename);
            this._startDecodedBedIfEligible(id);
          }
        })
        .catch((err) => {
          this.inFlightDecodes.delete(id);
          this.failedDecodeIds.add(id);
          this._recordError(`decode:${id}`, err);
        });
    };

    const workers = [];
    while (this._decodeWorkersActive < MAX_DECODE_CONCURRENCY && this._decodeQueue.length > 0) {
      this._decodeWorkersActive++;
      workers.push((async () => {
        try {
          while (this._decodeQueue.length > 0) {
            const item = this._decodeQueue.shift();
            if (!item) break;
            this._decodeQueuedIds.delete(item[0]);
            if (this.buffers.has(item[0]) || this.inFlightDecodes.has(item[0]) || this.failedDecodeIds.has(item[0])) continue;
            await runOne(item);
          }
        } finally {
          this._decodeWorkersActive--;
        }
      })());
    }
    if (workers.length > 0) {
      const prev = this.decodePromise || Promise.resolve(0);
      this.decodePromise = Promise.all([prev, ...workers]).then(() => this.buffers.size);
    }
    return this.decodePromise || Promise.resolve(this.buffers.size);
  }

  _startLoop(buf, dest, initGain, panCfg = null) {
    const now = this.ctx.currentTime, src = this.ctx.createBufferSource(), gain = this.ctx.createGain();
    src.buffer = buf; src.loop = true; gain.gain.setValueAtTime(initGain, now);
    if (panCfg) { const pan = this._createPanner(panCfg); src.connect(pan); pan.connect(gain); } else src.connect(gain);
    gain.connect(dest); src.start(now);
    return { src, gain };
  }

  _ensureProceduralAmbience() {
    if (!this.ctx || this.ctx.state !== "running" || !this.buses.ambience || !this.longNoiseBuffer) return;
    const now = this.ctx.currentTime;
    if (!this.ambienceNodes.wind && !this.procWindStarted) {
      this.procWindStarted = true;
      const ws = this.ctx.createBufferSource(), wf = this.ctx.createBiquadFilter();
      ws.buffer = this.longNoiseBuffer; ws.loop = true; wf.type = "bandpass"; wf.frequency.setValueAtTime(320, now);
      this.procWindGain = this.ctx.createGain(); this.procWindGain.gain.setValueAtTime(0.06, now);
      ws.connect(wf); wf.connect(this.procWindGain); this.procWindGain.connect(this.buses.ambience); ws.start(now);
    }
    if (!this.ambienceNodes.shrine && !this.procShrineStarted) {
      this.procShrineStarted = true;
      const osc = this.ctx.createOscillator();
      osc.type = "sine"; osc.frequency.setValueAtTime(196, now);
      this.procShrineGain = this.ctx.createGain(); this.procShrineGain.gain.setValueAtTime(0.0, now);
      osc.connect(this.procShrineGain); this.procShrineGain.connect(this.buses.ambience); osc.start(now);
    }
  }

  _startDecodedBedIfEligible(id) {
    if (!this.ctx || this.ctx.state === "closed" || !this.buses.music || !this.buses.ambience) return;
    const info = this._info();
    const ostOwnsOrLoading = this._ostOwnsMusicBus() || Boolean(this.ostLoadingDeck && info.usingAlbumAudio);
    if (id === "music_day_meadow" && !this.musicNodes.day) {
      const buf = this.buffers.get(id);
      if (buf) {
        const trim = this.cueGains.get(id) ?? 1.0;
        const initG = !ostOwnsOrLoading && info.musicActive && info.activeMusicBed !== "night" ? trim : 0.0;
        this.musicNodes.day = { ...this._startLoop(buf, this.buses.music, initG), trim };
        mc_audio_ost_cmd("mark_music_started", "", 0, true, 0);
        if (!ostOwnsOrLoading && info.musicActive && this.ctx.state === "running") {
          this._applyMusicCmd(JSON.parse(mc_audio_ost_cmd("sync_music", "", Math.round(this.ctx.currentTime * 1000), false, 0.4)));
        }
      }
    } else if (id === "music_astral_midnight" && !this.musicNodes.night) {
      const buf = this.buffers.get(id);
      if (buf) {
        const trim = this.cueGains.get(id) ?? 1.0;
        const initG = !ostOwnsOrLoading && info.musicActive && info.activeMusicBed === "night" ? trim : 0.0;
        this.musicNodes.night = { ...this._startLoop(buf, this.buses.music, initG), trim };
        mc_audio_ost_cmd("mark_music_started", "", 0, true, 0);
        if (!ostOwnsOrLoading && info.musicActive && this.ctx.state === "running") {
          this._applyMusicCmd(JSON.parse(mc_audio_ost_cmd("sync_music", "", Math.round(this.ctx.currentTime * 1000), false, 0.4)));
        }
      }
    } else if (id === "amb_wind_meadow" && !this.ambienceNodes.wind) {
      const buf = this.buffers.get(id);
      if (buf) {
        this.ambienceNodes.wind = this._startLoop(buf, this.buses.ambience, 0.0);
        mc_audio_ost_cmd("mark_ambience_started", "", 0, true, 0);
        if (this.procWindGain) this.procWindGain.gain.setTargetAtTime(0.0, this.ctx.currentTime, 0.25);
      }
    } else if (id === "amb_cave_depths" && !this.ambienceNodes.cave) {
      const buf = this.buffers.get(id);
      if (buf) {
        this.ambienceNodes.cave = this._startLoop(buf, this.buses.ambience, 0.0);
        mc_audio_ost_cmd("mark_ambience_started", "", 0, true, 0);
      }
    } else if (id === "amb_shrine_hum" && !this.ambienceNodes.shrine) {
      const buf = this.buffers.get(id);
      if (buf) {
        const sp = INIT.shrinePos;
        this.ambienceNodes.shrine = this._startLoop(buf, this.buses.ambience, 0.0, { x: sp[0], y: sp[1], z: sp[2], refDistance: 3.5, maxDistance: 28.0 });
        mc_audio_ost_cmd("mark_ambience_started", "", 0, true, 0);
        if (this.procShrineGain) this.procShrineGain.gain.setTargetAtTime(0.0, this.ctx.currentTime, 0.25);
      }
    }
  }

  _ensureLoopingBeds() {
    if (!this.ctx || this.ctx.state === "closed" || !this.buses.music || !this.buses.ambience) return;
    for (const id of ["music_day_meadow", "music_astral_midnight", "amb_wind_meadow", "amb_cave_depths", "amb_shrine_hum"]) {
      if (this.buffers.has(id)) this._startDecodedBedIfEligible(id);
    }
    this._ensureProceduralAmbience();
  }

  _applyMusicCmd(cmd) {
    if (!this.ctx || this.ctx.state === "closed" || !cmd?.changed || cmd.ramp === "hold") return;
    if (this._ostOwnsMusicBus()) return;
    const now = this.ctx.currentTime;
    // Never fade the ONLY available legacy bed to zero if the destination bed failed/isn't decoded yet!
    let dayTarget = cmd.dayTarget;
    let nightTarget = cmd.nightTarget;
    if (nightTarget > 0.01 && !this.musicNodes.night && this.musicNodes.day && cmd.musicActive !== false) {
      dayTarget = this.musicNodes.day.trim ?? 1.0;
    } else if (dayTarget > 0.01 && !this.musicNodes.day && this.musicNodes.night && cmd.musicActive !== false) {
      nightTarget = this.musicNodes.night.trim ?? 1.0;
    }
    for (const [node, target] of [[this.musicNodes.day, dayTarget], [this.musicNodes.night, nightTarget]]) {
      if (!node) continue;
      const g = node.gain.gain;
      g.cancelScheduledValues(now);
      if (cmd.ramp === "linear") { g.setValueAtTime(g.value, now); g.linearRampToValueAtTime(target, now + Math.max(0.05, cmd.rampParam)); }
      else g.setTargetAtTime(target, now, Math.max(0.05, cmd.rampParam));
    }
  }

  _fadeLegacyBeds(fadeSec = 0.25) {
    if (!this.ctx || this.ctx.state === "closed") return;
    const now = this.ctx.currentTime, dur = Math.max(0.08, Math.min(0.35, fadeSec));
    for (const n of [this.musicNodes.day, this.musicNodes.night]) {
      if (n) {
        const g = n.gain.gain;
        g.cancelScheduledValues(now);
        g.setValueAtTime(g.value, now);
        g.linearRampToValueAtTime(0.0, now + dur);
      }
    }
  }

  _fadeDeckSlot(slot, fromGain, toGain, durationSec, trim, onDone = null) {
    if (!slot?.el) return;
    if (slot.fadeTimer) { clearInterval(slot.fadeTimer); slot.fadeTimer = null; }
    if (slot.routed && slot.gainNode && this.ctx && this.ctx.state !== "closed") {
      const now = this.ctx.currentTime;
      const dur = Math.max(0.08, durationSec);
      const g = slot.gainNode.gain;
      slot.fading = true;
      g.cancelScheduledValues(now);
      g.setValueAtTime(Math.max(0.0001, fromGain), now);
      g.linearRampToValueAtTime(Math.max(0.0, toGain), now + dur);
      slot.fadeTimer = setTimeout(() => {
        slot.fadeTimer = null;
        slot.fading = false;
        if (onDone) onDone();
      }, Math.round(dur * 1000) + 40);
      return;
    }
    const durMs = Math.max(80, durationSec * 1000);
    const startMs = typeof performance !== "undefined" ? performance.now() : Date.now();
    slot.fading = true;
    slot.el.volume = clamp(fromGain, 0, 1);
    slot.fadeTimer = setInterval(() => {
      const nowMs = typeof performance !== "undefined" ? performance.now() : Date.now();
      const t = Math.min(1, (nowMs - startMs) / durMs);
      const liveTarget = toGain > 0 ? this._computeOstDeckDirectVolume(trim) : 0;
      const cur = fromGain + (liveTarget - fromGain) * t;
      try { slot.el.volume = clamp(this.muted ? 0 : cur, 0, 1); } catch {}
      if (t >= 1) {
        clearInterval(slot.fadeTimer);
        slot.fadeTimer = null;
        slot.fading = false;
        if (onDone) onDone();
      }
    }, 30);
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
    if (!this.ostManifestCues.has(trackId)) return;
    const initInfo = this._info();
    const effectiveLoop = initInfo.mode === "album" ? false : Boolean(looping);
    this.ostDesiredTrack = { trackId, crossfadeSec, trimGain, looping: effectiveLoop, fadeLegacySec };

    // Bounded retry backoff on previously failed track URLs
    const notBefore = this.ostRetryNotBefore.get(trackId) || 0;
    const nowMs = typeof performance !== "undefined" ? performance.now() : Date.now();
    if (nowMs < notBefore) return;

    // Preferred path: Instant native HTMLAudioElement streaming (routed into Web Audio music bus)
    if (this.ostDecks.length >= 2) {
      if (this.ostLoadingDeck?.id === trackId) {
        this.ostLoadingDeck.slot.el.loop = effectiveLoop;
        this.ostLoadingDeck.trim = trimGain;
        this.ostLoadingDeck.looping = effectiveLoop;
        return;
      }
      if (this.ostActiveDeck?.id === trackId) {
        // Cancel any superseded in-flight deck load (e.g. A -> B -> A while B is still loading!)
        const seq = ++this.ostRequestSeq;
        if (this.ostLoadingDeck && this.ostLoadingDeck !== this.ostActiveDeck) {
          const stale = this.ostLoadingDeck;
          this.ostLoadingDeck = null;
          stale.slot.el.onplaying = null;
          stale.slot.el.onended = null;
          stale.slot.el.onerror = null;
          try { stale.slot.el.pause(); } catch {}
        }
        const entry = this.ostActiveDeck;
        entry.seq = seq;
        entry.slot.el.loop = effectiveLoop;
        entry.trim = trimGain;
        entry.looping = effectiveLoop;
        if (entry.slot.el.paused) {
          this._ensureDeckRouted(entry.slot);
          const p = entry.slot.el.play();
          if (p && typeof p.then === "function") {
            p.then(() => {
              if (seq !== this.ostRequestSeq) return;
              this.pendingOstPlay = false;
              entry.started = true;
              this._fadeLegacyBeds(fadeLegacySec);
              const target = entry.slot.routed ? clamp(trimGain * OST_LOUDNESS_BOOST, 0.4, 1.35) : this._computeOstDeckDirectVolume(trimGain);
              this._fadeDeckSlot(entry.slot, 0.05, target, Math.min(0.6, crossfadeSec), trimGain);
            }).catch((err) => {
              if (seq !== this.ostRequestSeq) return;
              this._recordError("ost_resume", err);
              this.pendingOstPlay = true;
            });
          }
        } else {
          this.pendingOstPlay = false;
          this._syncOstDeckVolumes();
        }
        return;
      }

      const seq = ++this.ostRequestSeq;
      const meta = this.ostManifestCues.get(trackId);
      const url = `${this.baseUrl}/ost/${meta.filename}`;
      const prev = this.ostActiveDeck;
      // Pick the deck that is NOT currently playing `prev` so `prev` keeps playing cleanly until incoming fires `playing`!
      let nextIdx = (this.ostDeckIdx + 1) % this.ostDecks.length;
      if (prev && this.ostDecks[nextIdx] === prev.slot) nextIdx = (nextIdx + 1) % this.ostDecks.length;
      this.ostDeckIdx = nextIdx;
      const slot = this.ostDecks[nextIdx];
      const el = slot.el;
      if (slot.fadeTimer) { clearInterval(slot.fadeTimer); slot.fadeTimer = null; }
      el.onended = null;
      el.onplaying = null;
      el.onerror = null;
      try { el.pause(); } catch {}
      if (isCrossOriginUrl(url)) el.crossOrigin = "anonymous";
      else el.removeAttribute?.("crossorigin");
      el.src = url;
      el.currentTime = 0;
      el.loop = effectiveLoop;
      this._ensureDeckRouted(slot);
      if (slot.routed && slot.gainNode && this.ctx) {
        el.muted = false;
        el.volume = 1.0;
        slot.gainNode.gain.setValueAtTime(0.0001, this.ctx.currentTime);
      } else {
        el.muted = Boolean(initInfo.muted);
        el.volume = 0.0;
      }

      const entry = { slot, id: trackId, trim: trimGain, looping: effectiveLoop, seq, started: false, fadeLegacySec, crossfadeSec };
      this.ostLoadingDeck = entry;
      let committed = false;
      const commitStart = () => {
        if (committed) return;
        if (this.ostLoadingDeck === entry) this.ostLoadingDeck = null;
        if (seq !== this.ostRequestSeq) {
          try { el.pause(); } catch {}
          return;
        }
        committed = true;
        entry.started = true;
        this.pendingOstPlay = false;
        this.ostRetryCounts.delete(trackId);
        this.ostRetryNotBefore.delete(trackId);
        this.ostActiveDeck = entry;
        mc_audio_ost_cmd("mark_started", trackId, 0, false, 0);
        this._fadeLegacyBeds(fadeLegacySec);
        if (prev && prev.slot !== slot) {
          prev.slot.el.onended = null;
          prev.slot.el.onplaying = null;
          const prevFrom = prev.slot.routed && prev.slot.gainNode ? prev.slot.gainNode.gain.value : prev.slot.el.volume;
          this._fadeDeckSlot(prev.slot, prevFrom, 0.0, Math.max(0.25, Math.min(1.5, crossfadeSec)), prev.trim, () => {
            try { prev.slot.el.pause(); } catch {}
          });
        }
        const target = slot.routed ? clamp(trimGain * OST_LOUDNESS_BOOST, 0.4, 1.35) : this._computeOstDeckDirectVolume(trimGain);
        this._fadeDeckSlot(slot, 0.05, target, Math.max(0.25, Math.min(1.2, crossfadeSec)), trimGain);
      };

      el.onplaying = commitStart;
      el.onended = () => {
        if (this.ostActiveDeck !== entry) return;
        this.ostActiveDeck = null;
        mc_audio_ost_cmd("mark_stopped", entry.id, 0, false, 0);
        if (entry.seq !== this.ostRequestSeq) {
          // A newer replacement track is already loading: preserve it and bridge the wait
          // with the decoded legacy bed until the replacement fires onplaying!
          this._ensureLoopingBeds();
          if (this.ctx?.state === "running") {
            this._applyMusicCmd(JSON.parse(mc_audio_ost_cmd("sync_music", "", Math.round(this.ctx.currentTime * 1000), false, 0.4)));
          }
          return;
        }
        this._applyOstAction(JSON.parse(mc_audio_ost_cmd("on_ended", entry.id, 0, false, 0)).action);
      };
      el.onerror = () => {
        if (this.ostLoadingDeck === entry) this.ostLoadingDeck = null;
        if (seq !== this.ostRequestSeq) return;
        const retries = (this.ostRetryCounts.get(trackId) || 0) + 1;
        this.ostRetryCounts.set(trackId, retries);
        const backoffMs = retries <= MAX_OST_RETRIES ? retries * 3000 : 30000;
        this.ostRetryNotBefore.set(trackId, (typeof performance !== "undefined" ? performance.now() : Date.now()) + backoffMs);
        this._recordError(`ost_media:${trackId}`, el.error?.message || `code ${el.error?.code || "?"}`);
        // Keep previous OST audible if it is still playing, otherwise bring up legacy bed cleanly!
        if (!prev || prev.slot.el.paused) {
          this._ensureLoopingBeds();
          if (this.ctx?.state === "running") {
            this._applyMusicCmd(JSON.parse(mc_audio_ost_cmd("sync_music", "", Math.round(this.ctx.currentTime * 1000), false, 0.5)));
          }
        }
      };

      const playPromise = el.play();
      if (playPromise && typeof playPromise.then === "function") {
        playPromise.then(commitStart).catch((err) => {
          if (this.ostLoadingDeck === entry) this.ostLoadingDeck = null;
          if (err?.name === "AbortError" && seq !== this.ostRequestSeq) return;
          this._recordError(`ost_play:${trackId}`, err);
          if (err?.name === "NotAllowedError") {
            this.pendingOstPlay = true;
          }
        });
      } else {
        commitStart();
      }
      return;
    }

    // Fallback for non-DOM Node unit-test environments without `Audio`
    if (!this.ctx || !this.buses.music) return;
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
      if (!buf || !this.ctx || this.ctx.state !== "running" || !this.buses.music) {
        // Keep ostDesiredTrack intact so resume() starts it when context runs!
        this.ostPendingTrackId = null;
        this.ostPendingParams = null;
        return;
      }
      this.ostPendingTrackId = null;
      this.ostPendingParams = null;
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
        if (this.ostActiveNode?.src === src && seq === this.ostRequestSeq) {
          const endedId = this.ostActiveNode.id;
          this.ostActiveNode = null;
          mc_audio_ost_cmd("mark_stopped", endedId, 0, false, 0);
          this._applyOstAction(JSON.parse(mc_audio_ost_cmd("on_ended", endedId, 0, false, 0)).action);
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
        .then((ab) => (this.ctx ? this.ctx.decodeAudioData(ab) : null))
        .then((b) => { this.ostLoadPromises.delete(trackId); if (b) this._cacheOstBuffer(trackId, b); return b; })
        .catch((err) => { this.ostLoadPromises.delete(trackId); this._recordError(`ost_decode:${trackId}`, err); return null; }));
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
      this.ostLoadingDeck = null;
      this._fadeLegacyBeds(act.fadeLegacySec);
      if (this.ostActiveDeck?.slot) {
        const prev = this.ostActiveDeck;
        this.ostActiveDeck = null;
        prev.slot.el.onended = null;
        mc_audio_ost_cmd("mark_stopped", prev.id, 0, false, 0);
        const from = prev.slot.routed && prev.slot.gainNode ? prev.slot.gainNode.gain.value : prev.slot.el.volume;
        this._fadeDeckSlot(prev.slot, from, 0.0, Math.max(0.25, (act.tauSec || 0.3) * 2), prev.trim, () => {
          try { prev.slot.el.pause(); } catch {}
        });
      }
      if (this.ctx && this.ostActiveNode) {
        const prevNode = this.ostActiveNode;
        this.ostActiveNode = null;
        mc_audio_ost_cmd("mark_stopped", prevNode.id, 0, false, 0);
        const now = this.ctx.currentTime, dur = Math.max(0.15, (act.tauSec || 0.25) * 3);
        prevNode.src.onended = () => this._disconnectOstNode(prevNode);
        try {
          prevNode.gain.gain.cancelScheduledValues(now);
          prevNode.gain.gain.setValueAtTime(prevNode.gain.gain.value, now);
          prevNode.gain.gain.linearRampToValueAtTime(0.0001, now + dur);
          prevNode.src.stop(now + dur + 0.05);
        } catch { this._disconnectOstNode(prevNode); }
      }
    } else if (act.kind === "fallback_bed") {
      this.ostRequestSeq++;
      this.ostPendingTrackId = null;
      this.ostPendingParams = null;
      this._ensureLoopingBeds();
      const prevDeck = this.ostActiveDeck;
      this.ostActiveDeck = null;
      const prevNode = this.ostActiveNode;
      this.ostActiveNode = null;
      if (this.ctx?.state === "running") {
        this._applyMusicCmd(JSON.parse(mc_audio_ost_cmd("update_music", "", Math.round(this.ctx.currentTime * 1000), true, act.bed === "night" ? 0.75 : 0.25)));
      }
      if (prevDeck?.slot) {
        prevDeck.slot.el.onended = null;
        mc_audio_ost_cmd("mark_stopped", prevDeck.id, 0, false, 0);
        try { prevDeck.slot.el.pause(); } catch {}
      }
      if (prevNode) {
        mc_audio_ost_cmd("mark_stopped", prevNode.id, 0, false, 0);
        this._disconnectOstNode(prevNode);
      }
    }
  }

  _reconcileOnRunning() {
    if (!this.ctx || this.ctx.state !== "running") return;
    this._applyBusTargets(mc_audio_set_volumes(-1, -1, -1, -1, 0.02));
    this._ensureLoopingBeds();
    this._decodePendingCues();
    const info = this._info();
    if (info.usingAlbumAudio && (info.musicActive || info.mode === "album")) {
      if (this.ostDesiredTrack) {
        const d = this.ostDesiredTrack;
        if (!this._ostOwnsMusicBus() || this.ostActiveDeck?.id !== d.trackId || this.pendingOstPlay) {
          this._playOstTrack(d.trackId, d.crossfadeSec, d.trimGain, d.looping, d.fadeLegacySec);
        }
      } else if (!this._ostOwnsMusicBus()) {
        // Use the kernel's start_playing action rather than hardcoding trim!
        const res = JSON.parse(mc_audio_ost_cmd("start_playing", "", Math.round(this.ctx.currentTime * 1000), true, info.activeMusicBed === "night" ? 0.75 : 0.25));
        if (res.action && res.action.kind !== "none") this._applyOstAction(res.action);
      }
    } else if (!this._ostOwnsMusicBus() && info.musicActive) {
      this._applyMusicCmd(JSON.parse(mc_audio_ost_cmd("sync_music", "", Math.round(this.ctx.currentTime * 1000), false, 0.35)));
    }
    if (!this.hasPlayedUnlockChime && !this.muted && this.ctx.state === "running") {
      this.hasPlayedUnlockChime = true;
      this._plan("cue", "shrine_chime", 0, { gain: 0.65 }, true, true);
    }
  }

  startPlaying(tod = 0.25, fromUserGesture = false, initialOstTrack = "") {
    if (initialOstTrack) {
      mc_audio_ost_cmd("seed_track", initialOstTrack, 0, false, 0);
    }
    const res = JSON.parse(mc_audio_ost_cmd("start_playing", "", Math.round((this.ctx?.currentTime || 0) * 1000), true, tod));
    if (res.action?.kind === "play") {
      this.ostDesiredTrack = {
        trackId: res.action.trackId,
        crossfadeSec: res.action.crossfadeSec,
        trimGain: res.action.trimGain,
        looping: res.action.looping,
        fadeLegacySec: res.action.fadeLegacySec,
      };
    }
    if (fromUserGesture) {
      this.unlock(true);
    } else if (this.ctx?.state === "running") {
      this._reconcileOnRunning();
    }
    if ((fromUserGesture || this.ctx?.state === "running") && !this._ostOwnsMusicBus() && !this.ostLoadingDeck) {
      if (res.action && res.action.kind !== "none") this._applyOstAction(res.action);
      if (!this._ostOwnsMusicBus() && !this.ostLoadingDeck && this.ctx?.state === "running") this._applyMusicCmd(res.music);
    }
  }

  unlock(fromUserGesture = true) {
    if (typeof window === "undefined") return;
    if (this.ctx && this.ctx.state === "closed") this._resetGraph();
    if (!this.ctx) {
      if (!fromUserGesture) return;
      if (!this.initGraph()) return;
    }
    if (!this.ctx) return;
    if (this.ctx.state === "running") {
      this._reconcileOnRunning();
    } else if (this.ctx.state === "suspended" || this.ctx.state === "interrupted") {
      if (!this._resumeInFlight) {
        this._resumeAttempts++;
        this._resumeInFlight = Promise.resolve()
          .then(() => this.ctx?.resume())
          .then(() => {
            this._resumeInFlight = null;
            if (this.ctx?.state === "running") this._reconcileOnRunning();
          })
          .catch((err) => {
            this._resumeInFlight = null;
            this._recordError("ctx_resume", err);
          });
      }
    }
    // Synchronously initiate/retry streaming OST play inside the same trusted user gesture
    const info = this._info();
    if (fromUserGesture && this.ostDecks.length >= 2 && (info.musicActive || info.mode === "album")) {
      if (this.ostActiveDeck?.slot?.el?.paused) {
        this._ensureDeckRouted(this.ostActiveDeck.slot);
        const p = this.ostActiveDeck.slot.el.play();
        if (p && typeof p.then === "function") {
          p.then(() => {
            this.pendingOstPlay = false;
            this.ostActiveDeck.started = true;
            this._fadeLegacyBeds(0.8);
            this._syncOstDeckVolumes();
          }).catch((err) => { this._recordError("ost_gesture_resume", err); this.pendingOstPlay = true; });
        }
      } else if (!this.ostActiveDeck && this.ostDesiredTrack && this.ostManifestCues.has(this.ostDesiredTrack.trackId)) {
        const d = this.ostDesiredTrack;
        this._playOstTrack(d.trackId, d.crossfadeSec, d.trimGain, d.looping, d.fadeLegacySec);
      } else if (!this.ostActiveDeck && info.usingAlbumAudio) {
        const res = JSON.parse(mc_audio_ost_cmd("start_playing", "", Math.round((this.ctx?.currentTime || 0) * 1000), true, info.activeMusicBed === "night" ? 0.75 : 0.25));
        if (res.action && res.action.kind !== "none") this._applyOstAction(res.action);
      }
    }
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
    if (this.ctx && this.ctx.state !== "closed" && this.underwaterFilter && cmds.filter.changed) {
      this.underwaterFilter.frequency.setTargetAtTime(cmds.filter.cutoffHz, nowSec, cmds.filter.tauSec);
    }
    if (cmds.ostAction?.kind === "play") {
      this.ostDesiredTrack = {
        trackId: cmds.ostAction.trackId,
        crossfadeSec: cmds.ostAction.crossfadeSec,
        trimGain: cmds.ostAction.trimGain,
        looping: cmds.ostAction.looping,
        fadeLegacySec: cmds.ostAction.fadeLegacySec,
      };
    }
    if (this.ctx?.state === "running" || cmds.ostAction?.kind === "fade_out") {
      this._applyOstAction(cmds.ostAction);
    }
    if (!this.ctx || this.ctx.state !== "running") return;
    this._applyMusicCmd(cmds.music);
    const a = cmds.ambience;
    this.ambienceNodes.wind?.gain.gain.setTargetAtTime(a.windGain, nowSec, a.windTau);
    this.ambienceNodes.cave?.gain.gain.setTargetAtTime(a.caveGain, nowSec, a.caveTau);
    this.ambienceNodes.shrine?.gain.gain.setTargetAtTime(a.shrineGain, nowSec, a.shrineTau);
    // Per-bed procedural fallback: keep each procedural source active ONLY while its decoded bed is absent!
    if (this.procWindGain) {
      this.procWindGain.gain.setTargetAtTime(this.ambienceNodes.wind ? 0.0 : Math.max(0.03, a.procWindGain), nowSec, a.procTau);
    }
    if (this.procShrineGain) {
      this.procShrineGain.gain.setTargetAtTime(this.ambienceNodes.shrine ? 0.0 : a.procShrineGain, nowSec, a.procTau);
    }
  }

  _execCue(raw, fromGesture = false, forceNonSpatial = false) {
    if (!raw) return false;
    if (!this.ctx || this.ctx.state === "closed") {
      if (!fromGesture) return false;
      if (!this.initGraph()) return false;
    }
    if (!this.ctx) return false;
    if (this.ctx.state !== "running") {
      if (fromGesture) {
        this.unlock(true);
        // Queue this deliberate one-shot confirmation cue until resume completes
        if (this._resumeInFlight) {
          this._resumeInFlight.then(() => {
            if (this.ctx?.state === "running") this._execCue(raw, false, forceNonSpatial);
          });
        }
      }
      return false;
    }
    const cmd = JSON.parse(raw), bus = this.buses[cmd.bus] || this.buses.sfx;
    if (!bus) return false;
    const now = this.ctx.currentTime, buf = this.buffers.get(cmd.cueId);
    const useSpatial = !forceNonSpatial && Boolean(cmd.spatial && cmd.panner);
    if (!buf) {
      mc_audio_ost_cmd("record_fallback", "", 0, false, 0);
      const t = cmd.fallbackTone, osc = this.ctx.createOscillator(), g = this.ctx.createGain();
      const rate = clamp(cmd.playbackRate || 1.0, 0.5, 2.0);
      osc.type = t.waveform || "triangle";
      osc.frequency.setValueAtTime(Math.max(24, t.startHz * rate), now);
      osc.frequency.exponentialRampToValueAtTime(Math.max(24, t.endHz * rate), now + t.durationSec);
      const amp = clamp(t.amplitude * clamp(cmd.gain || 1.0, 0.2, 2.0) * 1.8, 0.01, 0.45);
      g.gain.setValueAtTime(0.001, now);
      g.gain.linearRampToValueAtTime(amp, now + 0.01);
      g.gain.exponentialRampToValueAtTime(0.0008, now + t.durationSec);
      let pan = null;
      if (useSpatial) { pan = this._createPanner(cmd.panner); osc.connect(pan); pan.connect(g); }
      else osc.connect(g);
      g.connect(bus);
      osc.onended = () => { try { osc.disconnect(); pan?.disconnect(); g.disconnect(); } catch {} };
      osc.start(now); osc.stop(now + t.durationSec + 0.015);
      return true;
    }
    const src = this.ctx.createBufferSource(), cg = this.ctx.createGain();
    src.buffer = buf;
    if (cmd.playbackRate !== 1) src.playbackRate.setValueAtTime(cmd.playbackRate, now);
    cg.gain.setValueAtTime(clamp(cmd.gain * 1.15, 0.02, 2.5), now);
    let pan = null;
    if (useSpatial) { pan = this._createPanner(cmd.panner); src.connect(pan); pan.connect(cg); }
    else src.connect(cg);
    cg.connect(bus);
    src.onended = () => { try { src.disconnect(); pan?.disconnect(); cg.disconnect(); } catch {} };
    src.start(now);
    return true;
  }

  _plan(kind, argStr = "", argInt = 0, opts = {}, fromGesture = false, forceNonSpatial = false) {
    const hp = typeof opts?.x === "number" && typeof opts?.y === "number" && typeof opts?.z === "number";
    return this._execCue(mc_audio_plan_cue(kind, argStr, argInt | 0, opts?.gain ?? -1, opts?.playbackRate ?? -1, hp, hp ? opts.x : 0, hp ? opts.y : 0, hp ? opts.z : 0), fromGesture, forceNonSpatial);
  }

  playCue(id, opts = {}) { return this._plan("cue", id, 0, opts, false); }
  playBreak(bid, pos = null, opts = null) { this.unlock(true); return this._plan("break", "", bid, { ...(pos || {}), ...(opts || {}) }, true); }
  playPlace(bid, pos = null) { this.unlock(true); return this._plan("place", "", bid, pos || {}, true); }
  playSplash(entering = true, pos = null) { return this._plan("splash", "", entering ? 1 : 0, pos || {}, false); }
  playLand(spd = 5) { return this._plan("land", "", 0, { gain: spd }, false); }
  playSlot() { this.unlock(true); return this._plan("slot", "", 0, {}, true); }
  playUiClick() { this.unlock(true); return this._plan("ui_click", "", 0, {}, true); }
  playCraft() { this.unlock(true); return this._plan("craft", "", 0, {}, true); }
  playChestOpen(pos = null) { this.unlock(true); return this._plan("chest_open", "", 0, pos || {}, true); }
  playSmelt(pos = null) { this.unlock(true); return this._plan("smelt", "", 0, pos || {}, true); }
  playEat() { this.unlock(true); return this._plan("eat", "", 0, {}, true); }
  playHurt() { return this._plan("hurt", "", 0, {}, false); }
  playShrineChime(pos = null) { this.unlock(true); return this._plan("shrine_chime", "", 0, pos || {}, true); }

  playToggleTime(isMid) {
    this.unlock(true);
    const res = JSON.parse(mc_audio_plan_cue("toggle_time", "", isMid ? 1 : 0, 1, 1, false, this.ctx?.currentTime || 0, 0, 0));
    // Only apply legacy music crossfade when OST does NOT own the music bus!
    if (!this._ostOwnsMusicBus()) this._applyMusicCmd(res.music);
    return res.cue ? this._execCue(JSON.stringify(res.cue), true, true) : false;
  }

  consumeEvents(raw) {
    if (!raw || !this.ctx || this.ctx.state !== "running") return 0;
    let list = raw;
    if (typeof raw === "string") { if (raw.length < 3) return 0; try { list = JSON.parse(raw); } catch { return 0; } }
    let n = 0;
    if (Array.isArray(list)) for (const ev of list) if (ev?.cue && this._plan("frame_event", ev.cue, 0, ev, false)) n++;
    return n;
  }

  updateFootsteps(d, o = {}) {
    if (!this.ctx || this.ctx.state !== "running") return false;
    return this._execCue(mc_audio_footstep(d, Boolean(o.inWater), o.onGround ?? true, Boolean(o.flying), (o.groundBlockId ?? 1) | 0, o.active ?? true, 0, false, false), false);
  }
  playStep(inW = false, spr = false, bid = 1) {
    if (!this.ctx || this.ctx.state !== "running") return false;
    return this._execCue(mc_audio_footstep(0, inW, true, false, bid | 0, true, typeof performance !== "undefined" ? performance.now() : Date.now(), true, spr), false);
  }

  setOstMode(mode) {
    const info = JSON.parse(mc_audio_ost_cmd("set_mode", mode === "album" ? "album" : "adaptive", 0, false, 0));
    if (this.ostActiveDeck?.slot?.el) this.ostActiveDeck.slot.el.loop = Boolean(info.shouldLoop);
    if (this.ostActiveNode?.src) this.ostActiveNode.src.loop = Boolean(info.shouldLoop);
    if (this.ostPendingParams) this.ostPendingParams.looping = Boolean(info.shouldLoop);
    return info.mode;
  }

  selectOstTrack(idOrIdx, { preview = false } = {}) {
    this.unlock(true);
    const res = JSON.parse(typeof idOrIdx === "number"
      ? mc_audio_ost_cmd("select_index", "", idOrIdx | 0, Boolean(preview), 0)
      : mc_audio_ost_cmd("select_id", String(idOrIdx || ""), 0, Boolean(preview), 0));
    this._applyOstAction(res.action);
    return this.ostTrackMap.get(res.info.currentTrackId) || { id: res.info.currentTrackId, title: res.info.currentTrackTitle };
  }

  stepOstTrack(delta = 1, { preview = false } = {}) {
    this.unlock(true);
    const res = JSON.parse(mc_audio_ost_cmd("step", "", delta | 0, Boolean(preview), 0));
    this._applyOstAction(res.action);
    return this.ostTrackMap.get(res.info.currentTrackId) || { id: res.info.currentTrackId, title: res.info.currentTrackTitle };
  }

  getOstInfo() {
    const i = this._info(), cur = this.ostTrackMap.get(i.currentTrackId) || null;
    const deckEl = this.ostActiveDeck?.slot?.el || null;
    return {
      title: this.ostAlbum.title || i.title, subtitle: this.ostAlbum.subtitle || i.subtitle,
      trackCount: this.ostAlbum.tracks.length || i.trackCount, renderedCount: i.renderedCount,
      mode: i.mode, usingAlbumAudio: i.usingAlbumAudio, currentTrackId: i.currentTrackId,
      currentTrackNumber: i.currentTrackNumber, currentTrackTitle: cur?.title || i.currentTrackTitle,
      currentTrackSubtitle: cur?.subtitle || "", currentKeyMode: cur?.key_mode || i.currentKeyMode,
      currentChapter: cur?.chapter || "", tracks: this.ostAlbum.tracks,
      deckPlaying: this._isOstDeckActivelyPlaying(),
      deckRouted: Boolean(this.ostActiveDeck?.slot?.routed),
      deckReadyState: deckEl ? deckEl.readyState : 0,
      deckPaused: deckEl ? deckEl.paused : true,
    };
  }

  _rms(an) {
    if (!an || !this._meterBuf) return 0;
    try { an.getFloatTimeDomainData(this._meterBuf); let s = 0; for (let i = 0; i < this._meterBuf.length; i++) s += this._meterBuf[i] ** 2; return Math.sqrt(s / this._meterBuf.length); }
    catch { return 0; }
  }

  getDebugInfo() {
    const i = this._info(), all = Array.from(this.cueMeta.keys()).sort();
    const mR = this._rms(this.analysers.master);
    const muR = this._rms(this.analysers.music);
    const aR = this._rms(this.analysers.ambience);
    const sR = this._rms(this.analysers.sfx);
    const deckPlaying = this._isOstDeckActivelyPlaying();
    const effMaster = this.masterGain ? Number(this.masterGain.gain.value.toFixed(3)) : 0;
    const signalPresent = mR > 0.001 || (deckPlaying && !this.ostActiveDeck?.slot?.routed && !i.muted && (this.ostActiveDeck?.slot?.el?.volume || 0) > 0.01);
    return {
      schema: this.manifestSchema || "selunecraft-audio-manifest/2", manifestLoaded: this.manifestLoaded,
      totalCues: this.cueMeta.size, loadedCues: this.buffers.size,
      decodedCueIds: Array.from(this.buffers.keys()).sort(), missingCueIds: all.filter((id) => !this.buffers.has(id)),
      failedDecodeIds: Array.from(this.failedDecodeIds).sort(), fallbackCount: i.fallbackCount,
      contextState: this.ctx ? this.ctx.state : "uninitialized",
      effectiveMasterGain: effMaster,
      lastError: this.lastError,
      resumeAttempts: this._resumeAttempts,
      listenerWrites: this._listenerWrites,
      eyeUnderwater: i.eyeUnderwater,
      underwaterCutoffHz: this.underwaterFilter ? Math.round(this.underwaterFilter.frequency.value) : i.eyeUnderwater ? INIT.underwaterCutoffHz : INIT.airCutoffHz,
      underwaterTargetHz: INIT.underwaterCutoffHz, airCutoffHz: INIT.airCutoffHz,
      activeMusicBed: i.activeMusicBed, musicActive: i.musicActive, musicStarted: i.musicStarted,
      musicDayGain: this.musicNodes.day ? Number(this.musicNodes.day.gain.gain.value.toFixed(3)) : 0,
      musicNightGain: this.musicNodes.night ? Number(this.musicNodes.night.gain.gain.value.toFixed(3)) : 0,
      ambienceStarted: i.ambienceStarted, crossfadeDurationSec: INIT.crossfadeSec,
      footstepStrideBlocks: INIT.footstepStrideBlocks, shrinePannerPos: [...INIT.shrinePos],
      volumes: i.volumes, muted: i.muted, buses: ["music", "ambience", "sfx"],
      ostTransport: this.ostDecks.length >= 2 ? "html5_streaming_webaudio_routed" : "webaudio_buffer",
      ostDesiredId: this.ostDesiredTrack?.trackId || "",
      ostActiveId: this.ostActiveDeck?.id || this.ostActiveNode?.id || "",
      ostDeckPlaying: deckPlaying,
      graph: { hasContext: Boolean(this.ctx), hasMusicBus: Boolean(this.buses.music), hasAmbienceBus: Boolean(this.buses.ambience), hasSfxBus: Boolean(this.buses.sfx), hasUnderwaterLowpass: Boolean(this.underwaterFilter), hasDynamicsCompressor: Boolean(this.compressor), hasMasterGain: Boolean(this.masterGain), spatialPanningModel: "HRTF" },
      lastCue: i.lastCue, eventsPlayed: i.eventsPlayed, ost: this.getOstInfo(),
      meters: {
        masterRms: +mR.toFixed(5), masterDb: +mc_audio_rms_db(mR).toFixed(1),
        musicRms: +muR.toFixed(5), musicDb: +mc_audio_rms_db(muR).toFixed(1),
        ambienceRms: +aR.toFixed(5), ambienceDb: +mc_audio_rms_db(aR).toFixed(1),
        sfxRms: +sR.toFixed(5), sfxDb: +mc_audio_rms_db(sR).toFixed(1),
        signalPresent, audible: signalPresent,
      },
    };
  }
}

export { SoundMixer as SoundSynth };
