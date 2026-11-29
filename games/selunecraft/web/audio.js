/**
 * SelûneCraft Pure Web Audio API Procedural Sound Synthesizer
 * Offline, zero external audio assets. Lazily unlocked on first user gesture.
 *
 * Includes:
 * - Master underwater low-pass filter (`setUnderwater(eyeInWater)`)
 * - Gentle ambient breeze + Moonstone Shrine harmonic hum (`updateAmbient`)
 * - Water entry/exit splash (`playSplash`) & landing thud (`playLand`)
 * - Per-material block break/place, footsteps, hotbar tick & day/night chime
 */

export class SoundSynth {
  constructor() {
    this.ctx = null;
    this.noiseBuffer = null;
    this.longNoiseBuffer = null;
    this.masterFilter = null;
    this.masterGain = null;
    this.ambientReady = false;
    this.windGain = null;
    this.windFilter = null;
    this.shrineGain = null;
    this.muted = false;
    this.eyeUnderwater = false;
    this.lastStepAt = 0;
  }

  unlock() {
    if (this.muted || typeof window === "undefined") return;
    const AudioCtx = window.AudioContext || window.webkitAudioContext;
    if (!AudioCtx) return;
    if (!this.ctx) {
      this.ctx = new AudioCtx();
      this._buildMasterBus();
      this._buildNoiseBuffers();
      this._startAmbientBed();
    }
    if (this.ctx.state === "suspended") {
      this.ctx.resume().catch(() => {});
    }
  }

  _buildMasterBus() {
    if (!this.ctx) return;
    this.masterFilter = this.ctx.createBiquadFilter();
    this.masterFilter.type = "lowpass";
    this.masterFilter.frequency.setValueAtTime(this.eyeUnderwater ? 480 : 18000, this.ctx.currentTime);
    this.masterFilter.Q.setValueAtTime(0.7, this.ctx.currentTime);

    this.masterGain = this.ctx.createGain();
    this.masterGain.gain.setValueAtTime(this.muted ? 0.0 : 1.0, this.ctx.currentTime);

    this.masterFilter.connect(this.masterGain);
    this.masterGain.connect(this.ctx.destination);
  }

  _buildNoiseBuffers() {
    if (!this.ctx) return;
    const sr = this.ctx.sampleRate;
    const shortLen = Math.floor(sr * 0.45);
    const shortBuf = this.ctx.createBuffer(1, shortLen, sr);
    const ch = shortBuf.getChannelData(0);
    for (let i = 0; i < shortLen; i++) {
      ch[i] = Math.random() * 2 - 1;
    }
    this.noiseBuffer = shortBuf;

    // 3-second soft pink-tinted noise loop for ambient breeze
    const longLen = Math.floor(sr * 3.0);
    const longBuf = this.ctx.createBuffer(1, longLen, sr);
    const lch = longBuf.getChannelData(0);
    let b0 = 0, b1 = 0, b2 = 0;
    for (let i = 0; i < longLen; i++) {
      const white = Math.random() * 2 - 1;
      b0 = 0.997 * b0 + white * 0.029;
      b1 = 0.985 * b1 + white * 0.032;
      b2 = 0.950 * b2 + white * 0.048;
      lch[i] = Math.max(-1, Math.min(1, (b0 + b1 + b2 + white * 0.02) * 0.8));
    }
    this.longNoiseBuffer = longBuf;
  }

  _startAmbientBed() {
    if (!this.ctx || !this.longNoiseBuffer || !this.masterFilter || this.ambientReady) return;
    this.ambientReady = true;
    const now = this.ctx.currentTime;

    // Gentle wind bed
    const windSrc = this.ctx.createBufferSource();
    windSrc.buffer = this.longNoiseBuffer;
    windSrc.loop = true;

    this.windFilter = this.ctx.createBiquadFilter();
    this.windFilter.type = "bandpass";
    this.windFilter.frequency.setValueAtTime(320, now);
    this.windFilter.Q.setValueAtTime(0.85, now);

    // Subtle LFO breathing on wind frequency
    const lfo = this.ctx.createOscillator();
    lfo.type = "sine";
    lfo.frequency.setValueAtTime(0.11, now);
    const lfoDepth = this.ctx.createGain();
    lfoDepth.gain.setValueAtTime(65, now);
    lfo.connect(lfoDepth);
    lfoDepth.connect(this.windFilter.frequency);

    this.windGain = this.ctx.createGain();
    this.windGain.gain.setValueAtTime(0.0, now);

    windSrc.connect(this.windFilter);
    this.windFilter.connect(this.windGain);
    this.windGain.connect(this.masterFilter);
    windSrc.start(now);
    lfo.start(now);

    // Soft Moonstone Shrine celestial harmonic hum (G3 + D4 fifth)
    const oscA = this.ctx.createOscillator();
    oscA.type = "sine";
    oscA.frequency.setValueAtTime(196.0, now);
    const oscB = this.ctx.createOscillator();
    oscB.type = "triangle";
    oscB.frequency.setValueAtTime(293.66, now);

    const shrineFilter = this.ctx.createBiquadFilter();
    shrineFilter.type = "lowpass";
    shrineFilter.frequency.setValueAtTime(620, now);

    this.shrineGain = this.ctx.createGain();
    this.shrineGain.gain.setValueAtTime(0.0, now);

    oscA.connect(shrineFilter);
    oscB.connect(shrineFilter);
    shrineFilter.connect(this.shrineGain);
    this.shrineGain.connect(this.masterFilter);
    oscA.start(now);
    oscB.start(now);
  }

  toggleMute() {
    this.muted = !this.muted;
    if (this.ctx && this.masterGain) {
      this.masterGain.gain.setTargetAtTime(this.muted ? 0.0 : 1.0, this.ctx.currentTime, 0.04);
    }
    return this.muted;
  }

  setUnderwater(isEyeUnderwater) {
    const next = Boolean(isEyeUnderwater);
    if (next === this.eyeUnderwater) return;
    this.eyeUnderwater = next;
    if (this.ctx && this.masterFilter) {
      this.masterFilter.frequency.setTargetAtTime(next ? 460 : 18000, this.ctx.currentTime, 0.08);
    }
  }

  updateAmbient({ distToShrine = 30, isNight = false, eyeInWater = false, active = true } = {}) {
    this.setUnderwater(eyeInWater);
    if (!this.ctx || !this.ambientReady || !this.windGain || !this.shrineGain || !this.windFilter) return;
    const now = this.ctx.currentTime;
    if (this.muted || !active) {
      this.windGain.gain.setTargetAtTime(0.0, now, 0.18);
      this.shrineGain.gain.setTargetAtTime(0.0, now, 0.18);
      return;
    }
    const targetWindGain = eyeInWater ? 0.045 : isNight ? 0.022 : 0.028;
    const targetWindFreq = eyeInWater ? 160 : isNight ? 240 : 350;
    this.windGain.gain.setTargetAtTime(targetWindGain, now, 0.25);
    this.windFilter.frequency.setTargetAtTime(targetWindFreq, now, 0.35);

    const proximity = Math.max(0, 1 - distToShrine / 26);
    const targetShrineGain = proximity * proximity * (isNight ? 0.022 : 0.012);
    this.shrineGain.gain.setTargetAtTime(targetShrineGain, now, 0.25);
  }

  _playNoiseBurst({ freq = 900, q = 1.4, duration = 0.09, gain = 0.18, filterType = "bandpass" }) {
    if (this.muted || !this.ctx || !this.noiseBuffer || !this.masterFilter) return;
    const now = this.ctx.currentTime;
    const src = this.ctx.createBufferSource();
    src.buffer = this.noiseBuffer;

    const filter = this.ctx.createBiquadFilter();
    filter.type = filterType;
    filter.frequency.setValueAtTime(freq, now);
    filter.Q.setValueAtTime(q, now);

    const g = this.ctx.createGain();
    g.gain.setValueAtTime(gain, now);
    g.gain.exponentialRampToValueAtTime(0.001, now + duration);

    src.connect(filter);
    filter.connect(g);
    g.connect(this.masterFilter);
    src.start(now);
    src.stop(now + duration + 0.01);
  }

  _playTone({ type = "sine", f0 = 440, f1 = 440, duration = 0.15, gain = 0.12, delay = 0 }) {
    if (this.muted || !this.ctx || !this.masterFilter) return;
    const now = this.ctx.currentTime + delay;
    const osc = this.ctx.createOscillator();
    osc.type = type;
    osc.frequency.setValueAtTime(f0, now);
    if (f1 !== f0) {
      osc.frequency.exponentialRampToValueAtTime(Math.max(20, f1), now + duration);
    }

    const g = this.ctx.createGain();
    g.gain.setValueAtTime(0.001, now);
    g.gain.linearRampToValueAtTime(gain, now + 0.012);
    g.gain.exponentialRampToValueAtTime(0.0008, now + duration);

    osc.connect(g);
    g.connect(this.masterFilter);
    osc.start(now);
    osc.stop(now + duration + 0.02);
  }

  playBreak(blockId) {
    this.unlock();
    if (this.muted || !this.ctx) return;
    if (blockId === 10 || blockId === 11) {
      this._playTone({ type: "triangle", f0: 880, f1: 1174.66, duration: 0.24, gain: 0.11 });
      this._playTone({ type: "sine", f0: 1318.5, f1: 1760, duration: 0.3, gain: 0.08, delay: 0.04 });
      this._playNoiseBurst({ freq: 3400, q: 2.2, duration: 0.06, gain: 0.08 });
      return;
    }
    if (blockId === 9) {
      this._playNoiseBurst({ freq: 4200, q: 1.8, duration: 0.11, gain: 0.14, filterType: "highpass" });
      this._playTone({ type: "sine", f0: 1620, f1: 980, duration: 0.09, gain: 0.06 });
      return;
    }
    if (blockId === 3 || blockId === 8) {
      this._playNoiseBurst({ freq: 1150, q: 1.1, duration: 0.1, gain: 0.2 });
      this._playTone({ type: "square", f0: 165, f1: 72, duration: 0.07, gain: 0.07 });
      return;
    }
    if (blockId === 6) {
      this._playNoiseBurst({ freq: 720, q: 2.0, duration: 0.08, gain: 0.15 });
      this._playTone({ type: "triangle", f0: 210, f1: 110, duration: 0.08, gain: 0.1 });
      return;
    }
    const f = blockId === 7 ? 1850 : blockId === 4 ? 1450 : 680;
    this._playNoiseBurst({ freq: f, q: 0.9, duration: 0.095, gain: 0.16 });
    this._playTone({ type: "sine", f0: 130, f1: 68, duration: 0.06, gain: 0.06 });
  }

  playPlace(blockId) {
    this.unlock();
    if (this.muted || !this.ctx) return;
    if (blockId === 10 || blockId === 11) {
      this._playTone({ type: "sine", f0: 659.25, f1: 987.77, duration: 0.26, gain: 0.1 });
      this._playTone({ type: "triangle", f0: 1318.5, f1: 1567.98, duration: 0.32, gain: 0.07, delay: 0.05 });
      return;
    }
    const base = blockId === 3 || blockId === 8 ? 220 : blockId === 9 ? 540 : 170;
    this._playTone({ type: "sine", f0: base, f1: base * 1.45, duration: 0.065, gain: 0.11 });
    this._playNoiseBurst({ freq: base * 4.5, q: 1.8, duration: 0.04, gain: 0.07 });
  }

  playSplash(entering = true) {
    if (this.muted || !this.ctx) return;
    this._playNoiseBurst({
      freq: entering ? 640 : 920,
      q: 0.75,
      duration: entering ? 0.26 : 0.18,
      gain: entering ? 0.16 : 0.10,
      filterType: "bandpass",
    });
    this._playTone({
      type: "sine",
      f0: entering ? 240 : 190,
      f1: entering ? 110 : 320,
      duration: 0.18,
      gain: 0.06,
    });
  }

  playLand(impactSpeed = 5.0) {
    if (this.muted || !this.ctx) return;
    const strength = Math.max(0.25, Math.min(1.0, (impactSpeed - 2.5) / 10.0));
    this._playNoiseBurst({ freq: 260, q: 0.9, duration: 0.07, gain: 0.12 * strength, filterType: "lowpass" });
    this._playTone({ type: "sine", f0: 105, f1: 48, duration: 0.09, gain: 0.08 * strength });
  }

  playStep(inWater = false, sprinting = false) {
    if (this.muted || !this.ctx) return;
    const now = performance.now();
    const interval = inWater ? 410 : sprinting ? 260 : 340;
    if (now - this.lastStepAt < interval) return;
    this.lastStepAt = now;
    if (inWater) {
      this._playNoiseBurst({ freq: 520, q: 0.8, duration: 0.11, gain: 0.06, filterType: "lowpass" });
    } else {
      this._playNoiseBurst({
        freq: 420 + Math.random() * 140,
        q: 1.2,
        duration: 0.045,
        gain: sprinting ? 0.07 : 0.055,
        filterType: "lowpass",
      });
    }
  }

  playSlot() {
    this.unlock();
    this._playTone({ type: "sine", f0: 520, f1: 640, duration: 0.035, gain: 0.045 });
  }

  playToggleTime(isMidnight) {
    this.unlock();
    if (isMidnight) {
      this._playTone({ type: "sine", f0: 783.99, f1: 523.25, duration: 0.38, gain: 0.08 });
      this._playTone({ type: "triangle", f0: 1046.5, f1: 659.25, duration: 0.45, gain: 0.05, delay: 0.06 });
    } else {
      this._playTone({ type: "sine", f0: 523.25, f1: 783.99, duration: 0.34, gain: 0.08 });
      this._playTone({ type: "triangle", f0: 659.25, f1: 1046.5, duration: 0.4, gain: 0.05, delay: 0.06 });
    }
  }
}
