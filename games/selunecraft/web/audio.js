/**
 * SelûneCraft v2 — ElevenLabs 23-Cue Spatial Web Audio Mixer (SC2-015)
 *
 * Graph (openspec/changes/selunecraft-v2/design.md §6):
 *   source -> [HRTF PannerNode if cue.spatial] -> busGain (music | ambience | sfx)
 *          -> BiquadFilter (lowpass: 800 Hz while eye_in_water, else 22000 Hz)
 *          -> DynamicsCompressor -> masterGain -> destination
 *
 * Features:
 * - Loads ./audio/manifest.json and decodes all 23 mastered ElevenLabs MP3 cues
 *   (2 Music v2.5 beds + 3 looping SFX v3 ambience beds + 18 one-shot SFX v3 cues)
 * - Per-cue target_lufs gain normalization
 * - 4-second linearRampToValueAtTime dusk/dawn crossfade between
 *   music_day_meadow.mp3 and music_astral_midnight.mp3
 * - Looping biome ambience: amb_wind_meadow, amb_cave_depths, and spatial
 *   amb_shrine_hum anchored at the Moonstone Shrine (56.5, 20.0, 56.5)
 * - HRTF 3D spatial PannerNode + camera listener tracking
 * - Material footsteps (step_grass/stone/sand/water) every 0.45 blocks walked
 *   with 0.92..1.08 pitch jitter
 * - Zero-error procedural fallback when decoding is unavailable in headless mode
 * - Exposes window.__selunecraftAudioDebug() for automated verification
 */

const SHRINE_POS = [56.5, 20.0, 56.5];
const UNDERWATER_CUTOFF_HZ = 800;
const AIR_CUTOFF_HZ = 22000;
const MUSIC_CROSSFADE_SEC = 4.0;
const FOOTSTEP_STRIDE_BLOCKS = 0.45;

// Calibrated to the mastered ElevenLabs cues (-22..-31 dBFS mean) with
// downstream soft-limiting DynamicsCompressor protecting against clipping.
const BUS_BASE_GAINS = {
  music: 1.45,
  ambience: 1.35,
  sfx: 1.65,
};

const BUS_REF_LUFS = {
  music: -22.0,
  ambience: -24.0,
  sfx: -16.0,
};

const FALLBACK_MANIFEST_CUES = [
  { id: "music_day_meadow", filename: "music_day_meadow.mp3", category: "music", kind: "music", loop: true, spatial: false, target_lufs: -22.0 },
  { id: "music_astral_midnight", filename: "music_astral_midnight.mp3", category: "music", kind: "music", loop: true, spatial: false, target_lufs: -22.0 },
  { id: "amb_wind_meadow", filename: "amb_wind_meadow.mp3", category: "ambience", kind: "sfx", loop: true, spatial: false, target_lufs: -24.0 },
  { id: "amb_cave_depths", filename: "amb_cave_depths.mp3", category: "ambience", kind: "sfx", loop: true, spatial: false, target_lufs: -24.0 },
  { id: "amb_shrine_hum", filename: "amb_shrine_hum.mp3", category: "ambience", kind: "sfx", loop: true, spatial: true, target_lufs: -24.0 },
  { id: "step_grass", filename: "step_grass.mp3", category: "footstep", kind: "sfx", loop: false, spatial: false, target_lufs: -20.0 },
  { id: "step_stone", filename: "step_stone.mp3", category: "footstep", kind: "sfx", loop: false, spatial: false, target_lufs: -20.0 },
  { id: "step_sand", filename: "step_sand.mp3", category: "footstep", kind: "sfx", loop: false, spatial: false, target_lufs: -20.0 },
  { id: "step_water", filename: "step_water.mp3", category: "footstep", kind: "sfx", loop: false, spatial: false, target_lufs: -20.0 },
  { id: "mine_stone", filename: "mine_stone.mp3", category: "mining", kind: "sfx", loop: false, spatial: true, target_lufs: -15.0 },
  { id: "mine_wood", filename: "mine_wood.mp3", category: "mining", kind: "sfx", loop: false, spatial: true, target_lufs: -15.0 },
  { id: "mine_crystal", filename: "mine_crystal.mp3", category: "mining", kind: "sfx", loop: false, spatial: true, target_lufs: -15.0 },
  { id: "place_block", filename: "place_block.mp3", category: "building", kind: "sfx", loop: false, spatial: true, target_lufs: -16.0 },
  { id: "craft_anvil", filename: "craft_anvil.mp3", category: "crafting", kind: "sfx", loop: false, spatial: false, target_lufs: -15.0 },
  { id: "smelt_fire", filename: "smelt_fire.mp3", category: "crafting", kind: "sfx", loop: false, spatial: true, target_lufs: -16.0 },
  { id: "splash_water", filename: "splash_water.mp3", category: "movement", kind: "sfx", loop: false, spatial: true, target_lufs: -15.0 },
  { id: "hurt_impact", filename: "hurt_impact.mp3", category: "combat", kind: "sfx", loop: false, spatial: false, target_lufs: -14.0 },
  { id: "eat_food", filename: "eat_food.mp3", category: "survival", kind: "sfx", loop: false, spatial: false, target_lufs: -16.0 },
  { id: "mob_slime", filename: "mob_slime.mp3", category: "mob", kind: "sfx", loop: false, spatial: true, target_lufs: -16.0 },
  { id: "mob_stalker", filename: "mob_stalker.mp3", category: "mob", kind: "sfx", loop: false, spatial: true, target_lufs: -15.0 },
  { id: "shrine_chime", filename: "shrine_chime.mp3", category: "world", kind: "sfx", loop: false, spatial: true, target_lufs: -16.0 },
  { id: "ui_click", filename: "ui_click.mp3", category: "ui", kind: "sfx", loop: false, spatial: false, target_lufs: -18.0 },
  { id: "chest_open", filename: "chest_open.mp3", category: "container", kind: "sfx", loop: false, spatial: true, target_lufs: -16.0 },
];

function cueBusName(cue) {
  if (!cue) return "sfx";
  if (cue.category === "music" || cue.kind === "music") return "music";
  if (cue.category === "ambience") return "ambience";
  return "sfx";
}

function lufsToTrimGain(targetLufs, busName) {
  const ref = BUS_REF_LUFS[busName] ?? -16.0;
  const lufs = typeof targetLufs === "number" && Number.isFinite(targetLufs) ? targetLufs : ref;
  const dbDelta = lufs - ref;
  const linear = Math.pow(10, dbDelta / 20);
  return Math.max(0.18, Math.min(1.5, linear));
}

function clamp01(v) {
  return Math.max(0, Math.min(1, Number.isFinite(v) ? v : 1));
}

function setParamSafe(param, value, time) {
  if (!param) return;
  try {
    param.setValueAtTime(value, time);
  } catch {
    try {
      param.value = value;
    } catch {}
  }
}

export class SoundMixer {
  constructor(baseUrl = "./audio") {
    this.baseUrl = baseUrl.replace(/\/$/, "");
    this.ctx = null;

    // 3 buses -> underwater low-pass -> DynamicsCompressor -> masterGain -> destination
    this.buses = {
      music: null,
      ambience: null,
      sfx: null,
    };
    this.underwaterFilter = null;
    this.compressor = null;
    this.masterGain = null;
    this.analysers = {
      master: null,
      music: null,
      ambience: null,
      sfx: null,
    };
    this._meterBuf = null;

    // User volume settings (0..1)
    this.volumes = {
      master: 1.0,
      music: 0.75,
      ambience: 0.80,
      sfx: 0.90,
    };
    this.muted = false;
    this.eyeUnderwater = false;

    // Manifest & decoded buffer registry
    this.manifestSchema = null;
    this.manifestLoaded = false;
    this.manifestPromise = null;
    this.decodePromise = null;
    this.cueMeta = new Map();
    this.cueGains = new Map();
    this.buffers = new Map();
    this.rawAudioBytes = new Map();
    this.failedDecodeIds = new Set();
    this.fallbackCount = 0;

    // Seed fallback cue table immediately so playCue() works even before fetch settles
    for (const c of FALLBACK_MANIFEST_CUES) {
      const bus = cueBusName(c);
      this.cueMeta.set(c.id, c);
      this.cueGains.set(c.id, lufsToTrimGain(c.target_lufs, bus));
    }

    // Music beds & 4s dusk/dawn crossfade state
    this.musicStarted = false;
    this.musicActive = false;
    this.musicNodes = {
      day: null, // { src, gain, trim }
      night: null, // { src, gain, trim }
    };
    this.activeMusicBed = "day";
    this.lastMusicCrossfadeAt = 0;
    this.musicCrossfadingUntil = 0;

    // 10-track Composer Council OST Album ("The Silk of Seven Stars")
    this.ostAlbum = {
      title: "The Silk of Seven Stars",
      subtitle: "Ten Luminous Chapters from Selûne's Living Dream",
      tracks: [],
    };
    this.ostTrackMap = new Map();
    this.ostManifestCues = new Map();
    this.ostBuffers = new Map();
    this.ostLoadPromises = new Map();
    this.ostMode = "adaptive"; // "adaptive" | "album"
    this.ostCurrentTrackId = "ost_02_sunlit_moonmeadow";
    this.ostDesiredTrackId = "ost_02_sunlit_moonmeadow";
    this.ostActiveNode = null; // { id, src, gain, trim }
    this.ostPreviewActive = false;
    this.ostHasSeenNight = false;
    this.ostLastSwitchAt = 0;
    this.ostSwitchPendingId = null;
    this.ostSwitchPendingSince = 0;
    this.ostPromise = null;

    // Ambience beds (wind, cave, spatial shrine hum)
    this.ambienceStarted = false;
    this.ambienceNodes = {
      wind: null, // { src, gain }
      cave: null, // { src, gain }
      shrine: null, // { src, gain, panner }
    };

    // Procedural fallback buffers
    this.noiseBuffer = null;
    this.longNoiseBuffer = null;
    this.proceduralAmbStarted = false;
    this.procWindGain = null;
    this.procShrineGain = null;

    // Footstep accumulator (0.45 blocks)
    this.walkAccum = 0;
    this.lastStepAt = 0;
    this.lastCue = null;
    this.eventsPlayed = 0;

    this._installDebugHook();
    this.preloadManifest();
    this.preloadOstAlbum();
  }

  preloadOstAlbum() {
    if (this.ostPromise) return this.ostPromise;
    if (typeof fetch !== "function") return Promise.resolve(0);
    const loadAlbum = fetch(`${this.baseUrl}/ost/album.json`)
      .then((r) => (r.ok ? r.json() : null))
      .then((doc) => {
        if (doc && Array.isArray(doc.tracks)) {
          this.ostAlbum = {
            title: doc.title || this.ostAlbum.title,
            subtitle: doc.subtitle || this.ostAlbum.subtitle,
            tracks: doc.tracks,
          };
          this.ostTrackMap.clear();
          for (const tr of doc.tracks) {
            if (tr && tr.id) this.ostTrackMap.set(tr.id, tr);
          }
          if (doc.tracks.length > 0 && !this.ostTrackMap.has(this.ostCurrentTrackId)) {
            this.ostCurrentTrackId = doc.tracks[0].id;
            this.ostDesiredTrackId = doc.tracks[0].id;
          }
        }
      })
      .catch(() => {});

    const loadManifest = fetch(`${this.baseUrl}/ost/manifest.json`)
      .then((r) => (r.ok ? r.json() : null))
      .then((doc) => {
        const cuesObj = (doc && doc.cues) || {};
        const entries = Array.isArray(cuesObj) ? cuesObj : Object.values(cuesObj);
        this.ostManifestCues.clear();
        for (const c of entries) {
          if (c && c.id && c.filename && (c.bytes === undefined || c.bytes > 1024)) {
            this.ostManifestCues.set(c.id, c);
          }
        }
        return this.ostManifestCues.size;
      })
      .catch(() => 0);

    this.ostPromise = Promise.all([loadAlbum, loadManifest]).then(([, count]) => {
      if (count > 0 && this.ctx && (this.musicActive || this.ostPreviewActive)) {
        this._playOstTrackBuffer(this.ostCurrentTrackId, 1.8);
      }
      return count;
    });
    return this.ostPromise;
  }

  _hasRenderedOst(trackId) {
    return Boolean(trackId && this.ostManifestCues.has(trackId));
  }

  _usingAlbumAudio() {
    return this.ostManifestCues.size > 0 && this._hasRenderedOst(this.ostCurrentTrackId);
  }

  _decodeOstTrack(trackId) {
    if (!this.ctx || !this._hasRenderedOst(trackId)) return Promise.resolve(null);
    if (this.ostBuffers.has(trackId)) return Promise.resolve(this.ostBuffers.get(trackId));
    if (this.ostLoadPromises.has(trackId)) return this.ostLoadPromises.get(trackId);
    const meta = this.ostManifestCues.get(trackId);
    if (!meta || !meta.filename) return Promise.resolve(null);
    const promise = fetch(`${this.baseUrl}/ost/${meta.filename}`)
      .then((resp) => {
        if (!resp.ok) throw new Error(`HTTP ${resp.status}`);
        return resp.arrayBuffer();
      })
      .then((arrBuf) => (this.ctx ? this.ctx.decodeAudioData(arrBuf.slice(0)) : null))
      .then((buf) => {
        this.ostLoadPromises.delete(trackId);
        if (buf) this.ostBuffers.set(trackId, buf);
        return buf;
      })
      .catch(() => {
        this.ostLoadPromises.delete(trackId);
        return null;
      });
    this.ostLoadPromises.set(trackId, promise);
    return promise;
  }

  _fadeOutLegacyBeds(fadeSec = 1.8) {
    if (!this.ctx || !this.musicStarted) return;
    const now = this.ctx.currentTime;
    const tau = Math.max(0.08, fadeSec * 0.35);
    if (this.musicNodes.day) {
      const g = this.musicNodes.day.gain.gain;
      g.cancelScheduledValues(now);
      g.setTargetAtTime(0.0, now, tau);
    }
    if (this.musicNodes.night) {
      const g = this.musicNodes.night.gain.gain;
      g.cancelScheduledValues(now);
      g.setTargetAtTime(0.0, now, tau);
    }
  }

  _stopOstNode(node, fadeSec = 2.0) {
    if (!node || !this.ctx) return;
    const now = this.ctx.currentTime;
    const dur = Math.max(0.08, fadeSec);
    try {
      const g = node.gain.gain;
      const cur = g.value;
      g.cancelScheduledValues(now);
      g.setValueAtTime(cur, now);
      g.linearRampToValueAtTime(0.0001, now + dur);
      node.src.stop(now + dur + 0.08);
    } catch {}
  }

  _playOstTrackBuffer(trackId, crossfadeSec = 3.5) {
    if (!this.ctx || !this.buses.music || !this._hasRenderedOst(trackId)) return;
    if (this.ostActiveNode && this.ostActiveNode.id === trackId) {
      const now = this.ctx.currentTime;
      const target = this.musicActive || this.ostPreviewActive ? this.ostActiveNode.trim : 0.0;
      const g = this.ostActiveNode.gain.gain;
      g.cancelScheduledValues(now);
      g.setTargetAtTime(target, now, 0.25);
      return;
    }

    const startWithBuf = (buf) => {
      if (!buf || !this.ctx || !this.buses.music) return;
      if (this.ostCurrentTrackId !== trackId) return;
      if (!this.musicActive && !this.ostPreviewActive) return;

      const prev = this.ostActiveNode;
      if (prev) this._stopOstNode(prev, crossfadeSec);
      this._fadeOutLegacyBeds(Math.min(2.5, crossfadeSec));

      const trackMeta = this.ostTrackMap.get(trackId);
      const manifestMeta = this.ostManifestCues.get(trackId);
      const targetLufs =
        (trackMeta && typeof trackMeta.target_lufs === "number" ? trackMeta.target_lufs : null) ??
        (manifestMeta && typeof manifestMeta.target_lufs === "number" ? manifestMeta.target_lufs : -18.5);
      // Calibrated relative to -22 LUFS music bus ref (tracks mastered at -18.5 LUFS need ~0.68 trim)
      const trim = Math.max(0.35, Math.min(1.15, Math.pow(10, (-21.0 - targetLufs) / 20) * 0.92));

      const now = this.ctx.currentTime;
      const src = this.ctx.createBufferSource();
      src.buffer = buf;
      const isLoop = trackMeta ? Boolean(trackMeta.loop) : true;
      src.loop = this.ostMode === "adaptive" ? isLoop : isLoop;

      const gain = this.ctx.createGain();
      gain.gain.setValueAtTime(0.0001, now);
      gain.gain.linearRampToValueAtTime(trim, now + Math.max(0.35, crossfadeSec));

      src.connect(gain);
      gain.connect(this.buses.music);
      src.onended = () => {
        if (this.ostActiveNode && this.ostActiveNode.src === src) {
          this.ostActiveNode = null;
          if (this.ostMode === "album" && (this.musicActive || this.ostPreviewActive)) {
            this.stepOstTrack(1, { preview: this.ostPreviewActive });
          } else if (this.ostMode === "adaptive" && this.musicActive) {
            // Unlooped Track 1 (Awakening) or Track 10 (Silver Dawn) hands off cleanly to Moonmeadow
            this.ostCurrentTrackId = "ost_02_sunlit_moonmeadow";
            this._playOstTrackBuffer(this.ostCurrentTrackId, 4.0);
          }
        }
      };
      src.start(now);
      this.ostActiveNode = { id: trackId, src, gain, trim };
    };

    const cached = this.ostBuffers.get(trackId);
    if (cached) {
      startWithBuf(cached);
    } else {
      this._decodeOstTrack(trackId).then(startWithBuf);
    }
  }

  _selectAdaptiveOstTrack({
    distToShrine = 30,
    isNight = false,
    tod = 0.25,
    playerY = 20,
    skyLight = 15,
    biome = "Moonmeadow",
    openScreen = "",
    nearbyHostile = false,
    nearWorldEdge = false,
  } = {}) {
    if (isNight || tod >= 0.56) {
      this.ostHasSeenNight = true;
    }
    if (openScreen === "crafting" || openScreen === "furnace") {
      return { id: "ost_06_hands_of_silverfire", crossfade: 3.0, urgent: false };
    }
    if (playerY < 24 && skyLight < 6) {
      return { id: "ost_05_caverns_of_liquid_starlight", crossfade: 3.5, urgent: false };
    }
    if (isNight && (nearbyHostile || nearWorldEdge)) {
      return { id: "ost_09_ripples_at_the_edge_of_sleep", crossfade: 2.4, urgent: true };
    }
    if (typeof tod === "number") {
      if (tod >= 0.44 && tod < 0.58) {
        return { id: "ost_07_turning_of_the_eight_moons", crossfade: 4.5, urgent: false };
      }
      if (tod >= 0.58) {
        return { id: "ost_08_astral_midnight", crossfade: 5.0, urgent: false };
      }
      if (tod >= 0.0 && tod < 0.12 && (this.ostHasSeenNight || distToShrine < 22)) {
        return { id: "ost_10_silver_dawn", crossfade: 4.0, urgent: false };
      }
    } else if (isNight) {
      return { id: "ost_08_astral_midnight", crossfade: 4.5, urgent: false };
    }

    if (biome === "Starlight Canyon") {
      return { id: "ost_04_starlight_canyon", crossfade: 4.0, urgent: false };
    }
    if (biome === "Silverpine Highlands") {
      return { id: "ost_03_silverpine_highlands", crossfade: 4.0, urgent: false };
    }
    return { id: "ost_02_sunlit_moonmeadow", crossfade: 4.0, urgent: false };
  }

  setOstMode(mode) {
    const next = mode === "album" ? "album" : "adaptive";
    this.ostMode = next;
    if (next === "adaptive") {
      this.ostPreviewActive = false;
    }
    return this.ostMode;
  }

  selectOstTrack(idOrIndex, { preview = false } = {}) {
    let track = null;
    if (typeof idOrIndex === "number") {
      const idx = Math.max(0, Math.min(this.ostAlbum.tracks.length - 1, idOrIndex));
      track = this.ostAlbum.tracks[idx] || null;
    } else if (typeof idOrIndex === "string") {
      track = this.ostTrackMap.get(idOrIndex) || null;
    }
    if (!track) return null;

    this.ostMode = "album";
    this.ostCurrentTrackId = track.id;
    this.ostDesiredTrackId = track.id;
    this.ostPreviewActive = Boolean(preview);
    this.unlock();

    if (this._hasRenderedOst(track.id)) {
      this._playOstTrackBuffer(track.id, 1.6);
    } else {
      // Clean fallback onto core day/night ElevenLabs bed while awaiting album render
      const wantNight = track.fallback_bed === "night";
      this.activeMusicBed = wantNight ? "night" : "day";
      if (preview && !this.musicActive) {
        this.musicActive = true;
      }
      this._ensureLoopingBeds();
      this._syncMusicGains(0.8);
    }
    return track;
  }

  stepOstTrack(delta = 1, { preview = false } = {}) {
    const list = this.ostAlbum.tracks;
    if (!list || list.length === 0) return null;
    const curIdx = Math.max(0, list.findIndex((t) => t.id === this.ostCurrentTrackId));
    const nextIdx = (curIdx + delta + list.length) % list.length;
    return this.selectOstTrack(nextIdx, { preview });
  }

  getOstInfo() {
    const cur = this.ostTrackMap.get(this.ostCurrentTrackId) || this.ostAlbum.tracks[0] || null;
    return {
      title: this.ostAlbum.title,
      subtitle: this.ostAlbum.subtitle,
      trackCount: this.ostAlbum.tracks.length || 10,
      renderedCount: this.ostManifestCues.size,
      mode: this.ostMode,
      usingAlbumAudio: this._usingAlbumAudio(),
      currentTrackId: cur ? cur.id : this.ostCurrentTrackId,
      currentTrackNumber: cur ? cur.track_number : 1,
      currentTrackTitle: cur ? cur.title : "Sunlit Moonmeadow",
      currentTrackSubtitle: cur ? cur.subtitle || "" : "",
      currentKeyMode: cur ? cur.key_mode || "" : "",
      currentChapter: cur ? cur.chapter || "" : "",
      tracks: this.ostAlbum.tracks,
    };
  }

  _installDebugHook() {
    if (typeof window !== "undefined") {
      window.__selunecraftAudioDebug = () => this.getDebugInfo();
    }
  }

  preloadManifest() {
    if (this.manifestPromise) return this.manifestPromise;
    if (typeof fetch !== "function") {
      return Promise.resolve(this.cueMeta.size);
    }
    this.manifestPromise = fetch(`${this.baseUrl}/manifest.json`)
      .then((resp) => {
        if (!resp.ok) throw new Error(`HTTP ${resp.status}`);
        return resp.json();
      })
      .then((doc) => {
        this.manifestSchema = doc.schema || "selunecraft-audio-manifest/2";
        const cuesObj = doc.cues || {};
        const entries = Array.isArray(cuesObj) ? cuesObj : Object.values(cuesObj);
        if (entries.length > 0) {
          this.cueMeta.clear();
          this.cueGains.clear();
          for (const cue of entries) {
            if (!cue || !cue.id) continue;
            const bus = cueBusName(cue);
            this.cueMeta.set(cue.id, cue);
            this.cueGains.set(cue.id, lufsToTrimGain(cue.target_lufs, bus));
          }
        }
        this.manifestLoaded = true;
        if (this.ctx) {
          this._decodeAllBuffers();
        }
        return this.cueMeta.size;
      })
      .catch(() => {
        // Keep seeded cue metadata in offline / headless environments with zero errors
        this.manifestLoaded = false;
        return this.cueMeta.size;
      });
    return this.manifestPromise;
  }

  /**
   * Lazily initializes the Web Audio graph. Safe to call both on user gesture
   * and during automated mixer inspection.
   */
  initGraph() {
    if (this.ctx || typeof window === "undefined") return Boolean(this.ctx);
    const AudioCtx = window.AudioContext || window.webkitAudioContext;
    if (!AudioCtx) return false;
    try {
      this.ctx = new AudioCtx();
      this._buildMixerGraph();
      this._buildNoiseBuffers();
      this._decodeAllBuffers();
      return true;
    } catch {
      this.ctx = null;
      return false;
    }
  }

  startPlaying(tod = 0.25) {
    this.musicActive = true;
    this.ostPreviewActive = false;
    this.activeMusicBed = typeof tod === "number" && tod >= 0.5 ? "night" : "day";
    this.unlock();
    if (this.ctx && this.ctx.state === "running") {
      this._ensureLoopingBeds();
      if (this._usingAlbumAudio()) {
        this._playOstTrackBuffer(this.ostCurrentTrackId, 1.0);
        if (!this.ostActiveNode) {
          this._syncMusicGains(0.35);
        }
      } else {
        this._syncMusicGains(0.35);
      }
    }
  }

  unlock() {
    if (typeof window === "undefined") return;
    if (!this.ctx) {
      this.initGraph();
    }
    if (!this.ctx) return;

    const onRunning = () => {
      this._applyBusVolumes(0.02);
      if (this.buffers.size > 0) {
        this._ensureLoopingBeds();
        if (!this.ostActiveNode) {
          this._syncMusicGains(0.35);
        }
      } else if (!this.decodePromise) {
        this._decodeAllBuffers();
      }
      if (this._usingAlbumAudio() && (this.musicActive || this.ostPreviewActive)) {
        this._playOstTrackBuffer(this.ostCurrentTrackId, 1.2);
      }
    };

    if (this.ctx.state === "suspended") {
      this.ctx.resume().then(onRunning).catch(() => {});
    } else if (this.ctx.state === "running") {
      onRunning();
    }
  }

  _buildMixerGraph() {
    if (!this.ctx) return;
    const now = this.ctx.currentTime;

    // 3 buses: music, ambience, sfx
    this.buses.music = this.ctx.createGain();
    this.buses.ambience = this.ctx.createGain();
    this.buses.sfx = this.ctx.createGain();

    // Underwater low-pass BiquadFilter (800 Hz when submerged, 22000 Hz in air)
    this.underwaterFilter = this.ctx.createBiquadFilter();
    this.underwaterFilter.type = "lowpass";
    this.underwaterFilter.frequency.setValueAtTime(
      this.eyeUnderwater ? UNDERWATER_CUTOFF_HZ : AIR_CUTOFF_HZ,
      now
    );
    this.underwaterFilter.Q.setValueAtTime(0.75, now);

    // Master DynamicsCompressor (transparent soft-limiter protecting boosted buses)
    this.compressor = this.ctx.createDynamicsCompressor();
    this.compressor.threshold.setValueAtTime(-6, now);
    this.compressor.knee.setValueAtTime(12, now);
    this.compressor.ratio.setValueAtTime(6, now);
    this.compressor.attack.setValueAtTime(0.003, now);
    this.compressor.release.setValueAtTime(0.15, now);

    // Master Gain -> Destination (+ passive AnalyserNode taps for live loudness telemetry)
    this.masterGain = this.ctx.createGain();

    // Wire graph: [music, ambience, sfx] -> underwaterFilter -> compressor -> masterGain -> destination
    this.buses.music.connect(this.underwaterFilter);
    this.buses.ambience.connect(this.underwaterFilter);
    this.buses.sfx.connect(this.underwaterFilter);
    this.underwaterFilter.connect(this.compressor);
    this.compressor.connect(this.masterGain);
    this.masterGain.connect(this.ctx.destination);

    // Passive side-chain AnalyserNodes (do not alter audio path)
    if (typeof this.ctx.createAnalyser === "function") {
      const makeTap = (srcNode) => {
        const an = this.ctx.createAnalyser();
        an.fftSize = 512;
        srcNode.connect(an);
        return an;
      };
      this.analysers.master = makeTap(this.masterGain);
      this.analysers.music = makeTap(this.buses.music);
      this.analysers.ambience = makeTap(this.buses.ambience);
      this.analysers.sfx = makeTap(this.buses.sfx);
      this._meterBuf = new Float32Array(512);
    }

    this._applyBusVolumes(0.01);
  }

  _readAnalyserRms(an) {
    if (!an || !this._meterBuf || typeof an.getFloatTimeDomainData !== "function") return 0;
    try {
      an.getFloatTimeDomainData(this._meterBuf);
      let sumSq = 0;
      for (let i = 0; i < this._meterBuf.length; i++) {
        const s = this._meterBuf[i];
        sumSq += s * s;
      }
      return Math.sqrt(sumSq / this._meterBuf.length);
    } catch {
      return 0;
    }
  }

  _applyBusVolumes(tau = 0.04) {
    if (!this.ctx || !this.masterGain) return;
    const now = this.ctx.currentTime;
    const masterVal = this.muted ? 0.0 : clamp01(this.volumes.master);
    this.masterGain.gain.setTargetAtTime(masterVal, now, tau);
    if (this.buses.music) {
      this.buses.music.gain.setTargetAtTime(BUS_BASE_GAINS.music * clamp01(this.volumes.music), now, tau);
    }
    if (this.buses.ambience) {
      this.buses.ambience.gain.setTargetAtTime(BUS_BASE_GAINS.ambience * clamp01(this.volumes.ambience), now, tau);
    }
    if (this.buses.sfx) {
      this.buses.sfx.gain.setTargetAtTime(BUS_BASE_GAINS.sfx * clamp01(this.volumes.sfx), now, tau);
    }
  }

  setVolumes(partial = {}) {
    if (partial.master !== undefined) this.volumes.master = clamp01(Number(partial.master));
    if (partial.music !== undefined) this.volumes.music = clamp01(Number(partial.music));
    if (partial.ambience !== undefined) this.volumes.ambience = clamp01(Number(partial.ambience));
    if (partial.sfx !== undefined) this.volumes.sfx = clamp01(Number(partial.sfx));
    this._applyBusVolumes(0.04);
  }

  getVolumes() {
    return { ...this.volumes };
  }

  toggleMute() {
    this.muted = !this.muted;
    this._applyBusVolumes(0.04);
    return this.muted;
  }

  setUnderwater(isEyeUnderwater) {
    const next = Boolean(isEyeUnderwater);
    if (next === this.eyeUnderwater) return;
    this.eyeUnderwater = next;
    if (this.ctx && this.underwaterFilter) {
      this.underwaterFilter.frequency.setTargetAtTime(
        next ? UNDERWATER_CUTOFF_HZ : AIR_CUTOFF_HZ,
        this.ctx.currentTime,
        0.08
      );
    }
  }

  updateListener(x, eyeY, z, yaw, pitch) {
    if (!this.ctx || !this.ctx.listener) return;
    const listener = this.ctx.listener;
    const now = this.ctx.currentTime;
    const cp = Math.cos(pitch);
    const fx = Math.sin(yaw) * cp;
    const fy = Math.sin(pitch);
    const fz = Math.cos(yaw) * cp;

    if (listener.positionX) {
      setParamSafe(listener.positionX, x, now);
      setParamSafe(listener.positionY, eyeY, now);
      setParamSafe(listener.positionZ, z, now);
      setParamSafe(listener.forwardX, fx, now);
      setParamSafe(listener.forwardY, fy, now);
      setParamSafe(listener.forwardZ, fz, now);
      setParamSafe(listener.upX, 0, now);
      setParamSafe(listener.upY, 1, now);
      setParamSafe(listener.upZ, 0, now);
    } else if (typeof listener.setPosition === "function") {
      try {
        listener.setPosition(x, eyeY, z);
        if (typeof listener.setOrientation === "function") {
          listener.setOrientation(fx, fy, fz, 0, 1, 0);
        }
      } catch {}
    }
  }

  _createHrtfPanner(x, y, z, refDistance = 4.5, maxDistance = 48.0) {
    if (!this.ctx) return null;
    const panner = this.ctx.createPanner();
    panner.panningModel = "HRTF";
    panner.distanceModel = "inverse";
    panner.refDistance = refDistance;
    panner.maxDistance = maxDistance;
    panner.rolloffFactor = 0.85;
    panner.coneInnerAngle = 360;
    panner.coneOuterAngle = 360;
    const now = this.ctx.currentTime;
    if (panner.positionX) {
      setParamSafe(panner.positionX, x, now);
      setParamSafe(panner.positionY, y, now);
      setParamSafe(panner.positionZ, z, now);
    } else if (typeof panner.setPosition === "function") {
      panner.setPosition(x, y, z);
    }
    return panner;
  }

  _decodeAllBuffers() {
    if (!this.ctx || typeof fetch !== "function") return Promise.resolve(0);
    if (this.decodePromise) return this.decodePromise;

    const tasks = [];
    for (const [id, cue] of this.cueMeta.entries()) {
      if (this.buffers.has(id) || this.failedDecodeIds.has(id)) continue;
      const url = `${this.baseUrl}/${cue.filename}`;
      const p = fetch(url)
        .then((resp) => {
          if (!resp.ok) throw new Error(`HTTP ${resp.status}`);
          return resp.arrayBuffer();
        })
        .then((arrBuf) => {
          this.rawAudioBytes.set(id, arrBuf.byteLength);
          if (!this.ctx) return null;
          return this.ctx.decodeAudioData(arrBuf.slice(0));
        })
        .then((audioBuf) => {
          if (audioBuf) {
            this.buffers.set(id, audioBuf);
          }
        })
        .catch(() => {
          this.failedDecodeIds.add(id);
        });
      tasks.push(p);
    }

    this.decodePromise = Promise.all(tasks).then(() => {
      this._ensureLoopingBeds();
      this._syncMusicGains(0.4);
      return this.buffers.size;
    });
    return this.decodePromise;
  }

  _syncMusicGains(fadeSec = 0.45) {
    if (!this.ctx || !this.musicStarted) return;
    const now = this.ctx.currentTime;
    // Never interrupt an active 4-second dusk/dawn crossfade while playing
    if (this.musicActive && now < this.musicCrossfadingUntil) return;
    const dayTarget = this.musicActive && this.activeMusicBed === "day" && this.musicNodes.day
      ? this.musicNodes.day.trim
      : 0.0;
    const nightTarget = this.musicActive && this.activeMusicBed === "night" && this.musicNodes.night
      ? this.musicNodes.night.trim
      : 0.0;
    const tau = Math.max(0.05, fadeSec * 0.35);
    if (this.musicNodes.day) {
      const g = this.musicNodes.day.gain.gain;
      g.cancelScheduledValues(now);
      g.setTargetAtTime(dayTarget, now, tau);
    }
    if (this.musicNodes.night) {
      const g = this.musicNodes.night.gain.gain;
      g.cancelScheduledValues(now);
      g.setTargetAtTime(nightTarget, now, tau);
    }
  }

  _ensureLoopingBeds() {
    if (!this.ctx || !this.buses.music || !this.buses.ambience) return;
    this._ensureMusicBeds();
    this._ensureAmbienceBeds();
  }

  _ensureMusicBeds() {
    if (this.musicStarted || !this.ctx || !this.buses.music) return;
    const dayBuf = this.buffers.get("music_day_meadow");
    const nightBuf = this.buffers.get("music_astral_midnight");
    if (!dayBuf && !nightBuf) return;

    const now = this.ctx.currentTime;
    const dayTrim = this.cueGains.get("music_day_meadow") ?? 1.0;
    const nightTrim = this.cueGains.get("music_astral_midnight") ?? 1.0;
    const startNight = this.activeMusicBed === "night";

    if (dayBuf) {
      const src = this.ctx.createBufferSource();
      src.buffer = dayBuf;
      src.loop = true;
      const gain = this.ctx.createGain();
      gain.gain.setValueAtTime(this.musicActive && !startNight ? dayTrim : 0.0, now);
      src.connect(gain);
      gain.connect(this.buses.music);
      src.start(now);
      this.musicNodes.day = { src, gain, trim: dayTrim };
    }

    if (nightBuf) {
      const src = this.ctx.createBufferSource();
      src.buffer = nightBuf;
      src.loop = true;
      const gain = this.ctx.createGain();
      gain.gain.setValueAtTime(this.musicActive && startNight ? nightTrim : 0.0, now);
      src.connect(gain);
      gain.connect(this.buses.music);
      src.start(now);
      this.musicNodes.night = { src, gain, trim: nightTrim };
    }

    this.musicStarted = Boolean(this.musicNodes.day || this.musicNodes.night);
  }

  _ensureAmbienceBeds() {
    if (this.ambienceStarted || !this.ctx || !this.buses.ambience) return;
    const windBuf = this.buffers.get("amb_wind_meadow");
    const caveBuf = this.buffers.get("amb_cave_depths");
    const shrineBuf = this.buffers.get("amb_shrine_hum");
    if (!windBuf && !caveBuf && !shrineBuf) {
      this._startProceduralAmbientFallback();
      return;
    }

    const now = this.ctx.currentTime;

    if (windBuf) {
      const src = this.ctx.createBufferSource();
      src.buffer = windBuf;
      src.loop = true;
      const gain = this.ctx.createGain();
      gain.gain.setValueAtTime(0.0, now);
      src.connect(gain);
      gain.connect(this.buses.ambience);
      src.start(now);
      this.ambienceNodes.wind = { src, gain, trim: this.cueGains.get("amb_wind_meadow") ?? 1.0 };
    }

    if (caveBuf) {
      const src = this.ctx.createBufferSource();
      src.buffer = caveBuf;
      src.loop = true;
      const gain = this.ctx.createGain();
      gain.gain.setValueAtTime(0.0, now);
      src.connect(gain);
      gain.connect(this.buses.ambience);
      src.start(now);
      this.ambienceNodes.cave = { src, gain, trim: this.cueGains.get("amb_cave_depths") ?? 1.0 };
    }

    if (shrineBuf) {
      const src = this.ctx.createBufferSource();
      src.buffer = shrineBuf;
      src.loop = true;
      const panner = this._createHrtfPanner(SHRINE_POS[0], SHRINE_POS[1], SHRINE_POS[2], 3.5, 28.0);
      const gain = this.ctx.createGain();
      gain.gain.setValueAtTime(0.0, now);
      src.connect(panner);
      panner.connect(gain);
      gain.connect(this.buses.ambience);
      src.start(now);
      this.ambienceNodes.shrine = { src, gain, panner, trim: this.cueGains.get("amb_shrine_hum") ?? 1.0 };
    }

    this.ambienceStarted = true;
  }

  /**
   * 4-second linearRampToValueAtTime crossfade between music_day_meadow
   * and music_astral_midnight at dusk and dawn (SC2-015).
   */
  updateMusic(tod, active = true) {
    const isNight = typeof tod === "number" ? tod >= 0.5 : false;
    const desiredBed = isNight ? "night" : "day";
    const wasActive = this.musicActive;
    this.musicActive = Boolean(active);

    if (!this.ctx || !this.musicStarted) {
      this.activeMusicBed = desiredBed;
      return;
    }

    const now = this.ctx.currentTime;
    if (!this.musicActive) {
      this.musicCrossfadingUntil = 0;
      if (this.musicNodes.day) {
        const g = this.musicNodes.day.gain.gain;
        g.cancelScheduledValues(now);
        g.setTargetAtTime(0.0, now, 0.25);
      }
      if (this.musicNodes.night) {
        const g = this.musicNodes.night.gain.gain;
        g.cancelScheduledValues(now);
        g.setTargetAtTime(0.0, now, 0.25);
      }
      return;
    }

    // Transitioning from title/pause (inactive) -> active world:
    // immediately restore the active bed instead of staying muted at 0.0!
    if (!wasActive) {
      this.activeMusicBed = desiredBed;
      this.musicCrossfadingUntil = 0;
      this._syncMusicGains(0.6);
      return;
    }

    if (desiredBed !== this.activeMusicBed) {
      this.activeMusicBed = desiredBed;
      this.lastMusicCrossfadeAt = now;
      this.musicCrossfadingUntil = now + MUSIC_CROSSFADE_SEC;
      const toDay = desiredBed === "day";
      if (this.musicNodes.day) {
        const g = this.musicNodes.day.gain.gain;
        const cur = g.value;
        g.cancelScheduledValues(now);
        g.setValueAtTime(cur, now);
        g.linearRampToValueAtTime(toDay ? this.musicNodes.day.trim : 0.0, now + MUSIC_CROSSFADE_SEC);
      }
      if (this.musicNodes.night) {
        const g = this.musicNodes.night.gain.gain;
        const cur = g.value;
        g.cancelScheduledValues(now);
        g.setValueAtTime(cur, now);
        g.linearRampToValueAtTime(toDay ? 0.0 : this.musicNodes.night.trim, now + MUSIC_CROSSFADE_SEC);
      }
    } else if (now >= this.musicCrossfadingUntil) {
      // Self-heal if audio context resumed after title screen left gain at 0
      const activeNode = desiredBed === "day" ? this.musicNodes.day : this.musicNodes.night;
      if (activeNode && activeNode.gain.gain.value < activeNode.trim * 0.5) {
        this._syncMusicGains(0.45);
      }
    }
  }

  updateAmbient({
    distToShrine = 30,
    isNight = false,
    tod = null,
    eyeInWater = false,
    playerY = 20,
    skyLight = 15,
    biome = "Moonmeadow",
    openScreen = "",
    nearbyHostile = false,
    nearWorldEdge = false,
    moonbitOstTrack = null,
    active = true,
  } = {}) {
    this.setUnderwater(eyeInWater);
    if (active) {
      this.ostPreviewActive = false;
    }

    // Determine adaptive 10-track OST chapter with hysteresis (preferring compiled MoonBit ostTrack)
    const nowWall = typeof performance !== "undefined" ? performance.now() : Date.now();
    if (this.ostMode === "adaptive") {
      const choice =
        moonbitOstTrack && this.ostTrackMap.has(moonbitOstTrack)
          ? {
              id: moonbitOstTrack,
              crossfade: moonbitOstTrack === "ost_09_ripples_at_the_edge_of_sleep" ? 2.4 : 4.0,
              urgent: moonbitOstTrack === "ost_09_ripples_at_the_edge_of_sleep",
            }
          : this._selectAdaptiveOstTrack({
              distToShrine,
              isNight,
              tod: typeof tod === "number" ? tod : isNight ? 0.75 : 0.25,
              playerY,
              skyLight,
              biome,
              openScreen,
              nearbyHostile,
              nearWorldEdge,
            });
      if (choice.id !== this.ostCurrentTrackId) {
        const cooldownMs = choice.urgent ? 1200 : 3000;
        if (this.ostSwitchPendingId !== choice.id) {
          this.ostSwitchPendingId = choice.id;
          this.ostSwitchPendingSince = nowWall;
        } else if (nowWall - this.ostSwitchPendingSince >= cooldownMs || this.ostLastSwitchAt === 0) {
          this.ostCurrentTrackId = choice.id;
          this.ostDesiredTrackId = choice.id;
          this.ostLastSwitchAt = nowWall;
          this.ostSwitchPendingId = null;
          if (this._hasRenderedOst(choice.id) && active) {
            this._playOstTrackBuffer(choice.id, choice.crossfade);
          }
        }
      } else {
        this.ostSwitchPendingId = null;
      }
    }

    const useAlbum = this._usingAlbumAudio();
    if (useAlbum) {
      this.musicActive = Boolean(active);
      if (this.ctx) {
        if (active || this.ostPreviewActive) {
          this._playOstTrackBuffer(this.ostCurrentTrackId, 2.0);
          // Zero-silence bridge: keep the decoded core bed playing until the OST track buffer finishes decoding
          if (!this.ostActiveNode) {
            const bridgeTod = typeof tod === "number" ? tod : isNight ? 0.75 : 0.25;
            this.updateMusic(bridgeTod, true);
          }
        } else {
          this._fadeOutLegacyBeds(0.6);
          if (this.ostActiveNode) {
            const g = this.ostActiveNode.gain.gain;
            g.cancelScheduledValues(this.ctx.currentTime);
            g.setTargetAtTime(0.0, this.ctx.currentTime, 0.25);
          }
        }
      }
    } else if (!active && this.ostPreviewActive) {
      // Allow manual album preview on pause/title overlay via fallback bed
      const curMeta = this.ostTrackMap.get(this.ostCurrentTrackId);
      const previewTod = curMeta && curMeta.fallback_bed === "night" ? 0.75 : 0.25;
      this.updateMusic(previewTod, true);
    } else if (typeof tod === "number") {
      this.updateMusic(tod, active);
    } else {
      this.updateMusic(isNight ? 0.75 : 0.25, active);
    }

    if (!this.ctx) return;
    const now = this.ctx.currentTime;

    if (this.ambienceStarted) {
      const inCave = playerY < 24 && skyLight < 6;
      const windTarget = !active || this.muted ? 0.0 : inCave ? 0.08 : eyeInWater ? 0.22 : isNight ? 0.55 : 0.85;
      const caveTarget = !active || this.muted ? 0.0 : inCave ? 0.90 : playerY < 16 ? 0.35 : 0.0;
      const shrineProx = Math.max(0, 1 - distToShrine / 24);
      const shrineTarget = !active || this.muted ? 0.0 : shrineProx * (isNight ? 1.0 : 0.72);

      if (this.ambienceNodes.wind) {
        this.ambienceNodes.wind.gain.gain.setTargetAtTime(windTarget * this.ambienceNodes.wind.trim, now, 0.35);
      }
      if (this.ambienceNodes.cave) {
        this.ambienceNodes.cave.gain.gain.setTargetAtTime(caveTarget * this.ambienceNodes.cave.trim, now, 0.35);
      }
      if (this.ambienceNodes.shrine) {
        this.ambienceNodes.shrine.gain.gain.setTargetAtTime(shrineTarget * this.ambienceNodes.shrine.trim, now, 0.25);
      }
    } else if (this.proceduralAmbStarted && this.procWindGain && this.procShrineGain) {
      const wGain = !active || this.muted ? 0.0 : eyeInWater ? 0.04 : 0.024;
      const sProx = Math.max(0, 1 - distToShrine / 24);
      const sGain = !active || this.muted ? 0.0 : sProx * sProx * (isNight ? 0.022 : 0.012);
      this.procWindGain.gain.setTargetAtTime(wGain, now, 0.25);
      this.procShrineGain.gain.setTargetAtTime(sGain, now, 0.25);
    }
  }

  /**
   * Play any of the 23 named cues from manifest.json through the 3-bus graph,
   * using HRTF spatial PannerNode when cue.spatial is true.
   */
  playCue(cueId, opts = {}) {
    if (this.muted) return false;
    if (!this.ctx) {
      // Do not fail silently without tracking; attempt lazy init
      if (!this.initGraph()) return false;
    }
    if (!this.ctx) return false;
    if (this.ctx.state === "suspended") {
      this.ctx.resume().catch(() => {});
    }

    const cue = this.cueMeta.get(cueId) || { id: cueId, category: "sfx", kind: "sfx", spatial: false, target_lufs: -16.0 };
    const busName = cueBusName(cue);
    const busNode = this.buses[busName] || this.buses.sfx;
    if (!busNode) return false;

    this.lastCue = cueId;
    this.eventsPlayed++;

    const buf = this.buffers.get(cueId);
    if (!buf) {
      // Clean zero-error procedural fallback while buffers decode or in headless mode
      this.fallbackCount++;
      this._playProceduralFallback(cueId);
      return true;
    }

    const now = this.ctx.currentTime;
    const src = this.ctx.createBufferSource();
    src.buffer = buf;
    if (typeof opts.playbackRate === "number" && Number.isFinite(opts.playbackRate)) {
      src.playbackRate.setValueAtTime(opts.playbackRate, now);
    }

    const trim = this.cueGains.get(cueId) ?? 1.0;
    const gainScale = typeof opts.gain === "number" ? opts.gain : 1.0;
    const cueGain = this.ctx.createGain();
    cueGain.gain.setValueAtTime(trim * gainScale, now);

    const hasPos = typeof opts.x === "number" && typeof opts.y === "number" && typeof opts.z === "number";
    if (cue.spatial && hasPos) {
      const panner = this._createHrtfPanner(opts.x, opts.y, opts.z);
      src.connect(panner);
      panner.connect(cueGain);
    } else {
      src.connect(cueGain);
    }
    cueGain.connect(busNode);
    src.start(now);
    return true;
  }

  /**
   * Consumes the frame event array from MoonBit `mc_audio_events()` (`[{cue, x, y, z}]`).
   */
  consumeEvents(rawEvents) {
    if (!rawEvents) return 0;
    let list = rawEvents;
    if (typeof rawEvents === "string") {
      if (rawEvents.length < 3) return 0;
      try {
        list = JSON.parse(rawEvents);
      } catch {
        return 0;
      }
    }
    if (!Array.isArray(list) || list.length === 0) return 0;
    let count = 0;
    for (const ev of list) {
      if (!ev || !ev.cue) continue;
      const rate = ev.cue.startsWith("step_") ? 0.92 + Math.random() * 0.16 : undefined;
      this.playCue(ev.cue, {
        x: typeof ev.x === "number" ? ev.x : undefined,
        y: typeof ev.y === "number" ? ev.y : undefined,
        z: typeof ev.z === "number" ? ev.z : undefined,
        playbackRate: rate,
      });
      count++;
    }
    return count;
  }

  /**
   * Footsteps every 0.45 blocks walked with 0.92..1.08 pitch jitter (SC2-015).
   */
  updateFootsteps(horizDist, { inWater = false, onGround = true, flying = false, groundBlockId = 1, active = true } = {}) {
    if (!active || flying || (!onGround && !inWater)) {
      this.walkAccum = 0;
      return false;
    }
    this.walkAccum += Math.max(0, horizDist);
    if (this.walkAccum < FOOTSTEP_STRIDE_BLOCKS) return false;
    this.walkAccum = Math.min(this.walkAccum - FOOTSTEP_STRIDE_BLOCKS, FOOTSTEP_STRIDE_BLOCKS * 0.5);

    const cueId = inWater
      ? "step_water"
      : groundBlockId === 4 || groundBlockId === 23 || groundBlockId === 26 || groundBlockId === 27
      ? "step_sand"
      : groundBlockId === 3 ||
        groundBlockId === 8 ||
        groundBlockId === 12 ||
        groundBlockId === 13 ||
        groundBlockId === 15 ||
        groundBlockId === 16 ||
        groundBlockId === 17 ||
        groundBlockId === 19
      ? "step_stone"
      : "step_grass";

    const rate = 0.92 + Math.random() * 0.16;
    return this.playCue(cueId, { playbackRate: rate, gain: 0.62 });
  }

  /* ---- Convenience wrappers (v1-compatible + v2 spatial) ---- */

  playBreak(blockId, pos = null, opts = null) {
    this.unlock();
    const cueId =
      blockId === 9 || blockId === 10 || blockId === 11 || blockId === 21
        ? "mine_crystal"
        : blockId === 6 || blockId === 14 || blockId === 18 || blockId === 20 || blockId === 22 || blockId === 24
        ? "mine_wood"
        : "mine_stone";
    return this.playCue(cueId, { ...(pos || {}), ...(opts || {}) });
  }

  playPlace(blockId, pos = null) {
    this.unlock();
    if (blockId === 10 || blockId === 11) {
      return this.playCue("shrine_chime", pos || {});
    }
    return this.playCue("place_block", pos || {});
  }

  playSplash(entering = true, pos = null) {
    if (!entering) return false;
    return this.playCue("splash_water", pos || {});
  }

  playLand(impactSpeed = 5.0) {
    if (impactSpeed > 7.5) {
      return this.playCue("hurt_impact", { gain: Math.min(1.0, impactSpeed / 14.0) });
    }
    return this.playCue("step_stone", { playbackRate: 0.85, gain: Math.min(1.0, impactSpeed / 9.0) });
  }

  playStep(inWater = false, sprinting = false, groundBlockId = 1) {
    const now = typeof performance !== "undefined" ? performance.now() : Date.now();
    const interval = inWater ? 390 : sprinting ? 250 : 330;
    if (now - this.lastStepAt < interval) return false;
    this.lastStepAt = now;
    return this.updateFootsteps(FOOTSTEP_STRIDE_BLOCKS, {
      inWater,
      onGround: true,
      flying: false,
      groundBlockId,
      active: true,
    });
  }

  playSlot() {
    this.unlock();
    return this.playCue("ui_click", { gain: 1.45 });
  }

  playUiClick() {
    this.unlock();
    return this.playCue("ui_click", { gain: 1.45 });
  }

  playCraft() {
    this.unlock();
    return this.playCue("craft_anvil");
  }

  playChestOpen(pos = null) {
    this.unlock();
    return this.playCue("chest_open", pos || {});
  }

  playSmelt(pos = null) {
    this.unlock();
    return this.playCue("smelt_fire", pos || {});
  }

  playEat() {
    this.unlock();
    return this.playCue("eat_food");
  }

  playHurt() {
    this.unlock();
    return this.playCue("hurt_impact");
  }

  playShrineChime(pos = null) {
    this.unlock();
    return this.playCue("shrine_chime", pos || { x: SHRINE_POS[0], y: SHRINE_POS[1], z: SHRINE_POS[2] });
  }

  playToggleTime(isMidnight) {
    this.unlock();
    this.updateMusic(isMidnight ? 0.75 : 0.25, true);
    return this.playCue("shrine_chime", { x: SHRINE_POS[0], y: SHRINE_POS[1], z: SHRINE_POS[2], gain: 0.65 });
  }

  /* ---- Procedural Web Audio Fallback (zero-error offline/headless) ---- */

  _buildNoiseBuffers() {
    if (!this.ctx) return;
    const sr = this.ctx.sampleRate;
    const shortLen = Math.floor(sr * 0.35);
    const shortBuf = this.ctx.createBuffer(1, shortLen, sr);
    const ch = shortBuf.getChannelData(0);
    for (let i = 0; i < shortLen; i++) ch[i] = Math.random() * 2 - 1;
    this.noiseBuffer = shortBuf;

    const longLen = Math.floor(sr * 2.5);
    const longBuf = this.ctx.createBuffer(1, longLen, sr);
    const lch = longBuf.getChannelData(0);
    let b0 = 0, b1 = 0, b2 = 0;
    for (let i = 0; i < longLen; i++) {
      const w = Math.random() * 2 - 1;
      b0 = 0.997 * b0 + w * 0.029;
      b1 = 0.985 * b1 + w * 0.032;
      b2 = 0.950 * b2 + w * 0.048;
      lch[i] = Math.max(-1, Math.min(1, (b0 + b1 + b2 + w * 0.02) * 0.8));
    }
    this.longNoiseBuffer = longBuf;
  }

  _startProceduralAmbientFallback() {
    if (!this.ctx || !this.longNoiseBuffer || !this.buses.ambience || this.proceduralAmbStarted) return;
    this.proceduralAmbStarted = true;
    const now = this.ctx.currentTime;
    const windSrc = this.ctx.createBufferSource();
    windSrc.buffer = this.longNoiseBuffer;
    windSrc.loop = true;
    const wf = this.ctx.createBiquadFilter();
    wf.type = "bandpass";
    wf.frequency.setValueAtTime(320, now);
    this.procWindGain = this.ctx.createGain();
    this.procWindGain.gain.setValueAtTime(0.0, now);
    windSrc.connect(wf);
    wf.connect(this.procWindGain);
    this.procWindGain.connect(this.buses.ambience);
    windSrc.start(now);

    const osc = this.ctx.createOscillator();
    osc.type = "sine";
    osc.frequency.setValueAtTime(196.0, now);
    this.procShrineGain = this.ctx.createGain();
    this.procShrineGain.gain.setValueAtTime(0.0, now);
    osc.connect(this.procShrineGain);
    this.procShrineGain.connect(this.buses.ambience);
    osc.start(now);
  }

  _playProceduralFallback(cueId) {
    if (!this.ctx || !this.buses.sfx) return;
    const now = this.ctx.currentTime;
    const osc = this.ctx.createOscillator();
    const g = this.ctx.createGain();
    const freqMap = {
      ui_click: [540, 660, 0.04, 0.05],
      craft_anvil: [740, 980, 0.14, 0.09],
      shrine_chime: [880, 1320, 0.28, 0.07],
      mine_crystal: [1200, 1760, 0.18, 0.08],
      mine_wood: [210, 120, 0.08, 0.09],
      mine_stone: [165, 80, 0.09, 0.09],
      place_block: [180, 250, 0.06, 0.08],
      hurt_impact: [120, 52, 0.12, 0.12],
      eat_food: [380, 260, 0.09, 0.07],
      chest_open: [260, 190, 0.12, 0.08],
      smelt_fire: [240, 360, 0.16, 0.07],
      splash_water: [310, 140, 0.18, 0.08],
      mob_slime: [290, 420, 0.14, 0.08],
      mob_stalker: [110, 70, 0.22, 0.09],
    };
    const [f0, f1, dur, amp] = freqMap[cueId] || [320, 220, 0.06, 0.05];
    osc.type = cueId === "shrine_chime" || cueId === "ui_click" ? "sine" : "triangle";
    osc.frequency.setValueAtTime(f0, now);
    osc.frequency.exponentialRampToValueAtTime(Math.max(24, f1), now + dur);
    g.gain.setValueAtTime(0.001, now);
    g.gain.linearRampToValueAtTime(amp, now + 0.01);
    g.gain.exponentialRampToValueAtTime(0.0008, now + dur);
    osc.connect(g);
    g.connect(this.buses.sfx);
    osc.start(now);
    osc.stop(now + dur + 0.015);
  }

  /**
   * Diagnostic summary exposed as `window.__selunecraftAudioDebug()` for
   * automated SC2-015 verification.
   */
  getDebugInfo() {
    const allIds = Array.from(this.cueMeta.keys()).sort();
    const decodedIds = Array.from(this.buffers.keys()).sort();
    const missingIds = allIds.filter((id) => !this.buffers.has(id));
    return {
      schema: this.manifestSchema || "selunecraft-audio-manifest/2",
      manifestLoaded: this.manifestLoaded,
      totalCues: this.cueMeta.size,
      loadedCues: this.buffers.size,
      decodedCueIds: decodedIds,
      missingCueIds: missingIds,
      failedDecodeIds: Array.from(this.failedDecodeIds).sort(),
      fallbackCount: this.fallbackCount,
      contextState: this.ctx ? this.ctx.state : "uninitialized",
      eyeUnderwater: this.eyeUnderwater,
      underwaterCutoffHz: this.underwaterFilter
        ? Math.round(this.underwaterFilter.frequency.value)
        : this.eyeUnderwater
        ? UNDERWATER_CUTOFF_HZ
        : AIR_CUTOFF_HZ,
      underwaterTargetHz: UNDERWATER_CUTOFF_HZ,
      airCutoffHz: AIR_CUTOFF_HZ,
      activeMusicBed: this.activeMusicBed,
      musicActive: this.musicActive,
      musicStarted: this.musicStarted,
      musicDayGain: this.musicNodes.day ? Number(this.musicNodes.day.gain.gain.value.toFixed(3)) : 0,
      musicNightGain: this.musicNodes.night ? Number(this.musicNodes.night.gain.gain.value.toFixed(3)) : 0,
      ambienceStarted: this.ambienceStarted,
      crossfadeDurationSec: MUSIC_CROSSFADE_SEC,
      footstepStrideBlocks: FOOTSTEP_STRIDE_BLOCKS,
      shrinePannerPos: [...SHRINE_POS],
      volumes: { ...this.volumes },
      muted: this.muted,
      buses: ["music", "ambience", "sfx"],
      graph: {
        hasContext: Boolean(this.ctx),
        hasMusicBus: Boolean(this.buses.music),
        hasAmbienceBus: Boolean(this.buses.ambience),
        hasSfxBus: Boolean(this.buses.sfx),
        hasUnderwaterLowpass: Boolean(this.underwaterFilter),
        hasDynamicsCompressor: Boolean(this.compressor),
        hasMasterGain: Boolean(this.masterGain),
        spatialPanningModel: "HRTF",
      },
      lastCue: this.lastCue,
      eventsPlayed: this.eventsPlayed,
      ost: this.getOstInfo(),
      meters: (() => {
        const masterRms = this._readAnalyserRms(this.analysers.master);
        const musicRms = this._readAnalyserRms(this.analysers.music);
        const ambienceRms = this._readAnalyserRms(this.analysers.ambience);
        const sfxRms = this._readAnalyserRms(this.analysers.sfx);
        const toDb = (r) => (r > 1e-6 ? Number((20 * Math.log10(r)).toFixed(1)) : -120);
        return {
          masterRms: Number(masterRms.toFixed(5)),
          masterDb: toDb(masterRms),
          musicRms: Number(musicRms.toFixed(5)),
          musicDb: toDb(musicRms),
          ambienceRms: Number(ambienceRms.toFixed(5)),
          ambienceDb: toDb(ambienceRms),
          sfxRms: Number(sfxRms.toFixed(5)),
          sfxDb: toDb(sfxRms),
          audible: masterRms > 0.001,
        };
      })(),
    };
  }
}

export { SoundMixer as SoundSynth };
