// BachBit Zero-Eval AudioWorkletProcessor
//
// Design invariants:
// 1. ZERO eval / new Function / dynamic code loading inside AudioWorkletGlobalScope.
// 2. Dual-mode wait-free transport:
//    - Primary: SharedArrayBuffer SPSC ring (`Atomics.load/store`, matching `ffi/bachbit_spsc.h`)
//      when `crossOriginIsolated` and SAB buffers are provided by the host.
//    - Fallback: Transferable MessagePort event batches when SAB is unavailable (e.g. iframes).
// 3. Zero audio-thread allocations in `process()`:
//    - Permanently bound planar `Float32Array` views into the fixed-size linear-memory Wasm
//      ABI slab (< heap-start-address, `min == max` pages, zero `memory.grow`).
//    - Deterministic pure-JS fallback synthesizer when running standalone before Wasm attach.

const WALZER_ABI_MAJOR = 1;
const MAX_BLOCK_FRAMES = 4096;
const PAUSE_FADE_SEC = 0.01;

// Event kinds mirroring `ffi/bachbit_spsc.h`
const EV_NOTE_ON = 1;
const EV_NOTE_OFF = 2;
const EV_INTENSITY = 6;
const EV_TRACK_TRIM = 7;
const EV_SEEK = 8;

// SAB SPSC control header layout (Int32Array indices)
const SAB_CTRL_TAIL = 0; // Producer write cursor
const SAB_CTRL_HEAD = 16; // Consumer read cursor (separate 64-byte cache line)
const SAB_SLOT_STRIDE_I32 = 8; // 32 bytes per WalzerRtEvent

class SabSpscConsumer {
  constructor(ctrlSab, slotsSab, capacityPow2) {
    this.ctrl = new Int32Array(ctrlSab);
    this.slotsI32 = new Int32Array(slotsSab);
    this.slotsF32 = new Float32Array(slotsSab);
    this.mask = capacityPow2 - 1;
  }

  drain(handler) {
    let head = Atomics.load(this.ctrl, SAB_CTRL_HEAD) >>> 0;
    const tail = Atomics.load(this.ctrl, SAB_CTRL_TAIL) >>> 0;
    while (head !== tail) {
      const base = (head & this.mask) * SAB_SLOT_STRIDE_I32;
      const sampleOffset = this.slotsI32[base] >>> 0;
      const kindAndCh = this.slotsI32[base + 1] >>> 0;
      const kind = kindAndCh & 0xffff;
      const channel = (kindAndCh >>> 16) & 0xff;
      const key = (kindAndCh >>> 24) & 0xff;
      const value = this.slotsF32[base + 3];
      const aux = this.slotsI32[base + 4] >>> 0;
      handler(sampleOffset, kind, channel, key, value, aux);
      head = (head + 1) >>> 0;
    }
    Atomics.store(this.ctrl, SAB_CTRL_HEAD, head | 0);
  }
}

class WalzerWorkletProcessor extends AudioWorkletProcessor {
  constructor(options) {
    super();
    this.disposed = false;
    this.running = false;
    this.gate = 1.0;
    this.gateTarget = 1.0;
    this.intensity = 0.7;
    this.frameCursor = 0;
    this.tick = 0;
    this.transportMode = "messageport";

    // Optional MoonBit linear-memory Wasm fixed-slab instance
    this.wasm = null;
    this.wasmHandle = 0;
    this.slabOutL = null;
    this.slabOutR = null;
    this.slabEventsI32 = null;
    this.slabEventsF32 = null;
    this.pendingEventsCount = 0;

    // Wait-free SAB ring consumer (enabled when host sends SharedArrayBuffers)
    this.sabRing = null;

    // Pre-allocated fallback ring/voice table (zero allocations during process())
    this.maxVoices = 16;
    this.vActive = new Uint8Array(this.maxVoices);
    this.vPhase = new Float64Array(this.maxVoices);
    this.vFreq = new Float64Array(this.maxVoices);
    this.vAmp = new Float32Array(this.maxVoices);
    this.vEnv = new Float32Array(this.maxVoices);
    this.vDecay = new Float32Array(this.maxVoices);
    this.vNote = new Int16Array(this.maxVoices);
    this.trackTrims = new Float32Array(16);
    this.trackTrims.fill(1.0);
    this.portQueue = [];

    // Pre-compiled Wasm or SAB handles may arrive via processorOptions
    const opts = options && options.processorOptions ? options.processorOptions : {};
    if (opts.ctrlSab && opts.slotsSab && opts.ringCapacity) {
      this.attachSab(opts.ctrlSab, opts.slotsSab, opts.ringCapacity);
    }

    this.port.onmessage = ({ data }) => this.onMessage(data);
  }

  attachSab(ctrlSab, slotsSab, capacity) {
    this.sabRing = new SabSpscConsumer(ctrlSab, slotsSab, capacity);
    this.transportMode = "sab-spsc";
    this.port.postMessage({
      type: "transport",
      mode: this.transportMode,
      abiMajor: WALZER_ABI_MAJOR,
    });
  }

  async attachWasm(wasmModule, slabInfo) {
    const instance = await WebAssembly.instantiate(wasmModule, {});
    const exp = instance.exports;
    if (!exp || typeof exp.walzer_abi_version !== "function") {
      throw new Error("Wasm module missing walzer_abi_version export");
    }
    const ver = exp.walzer_abi_version() >>> 0;
    const major = ver >>> 16;
    if (major !== WALZER_ABI_MAJOR) {
      throw new Error(`ABI major mismatch: expected ${WALZER_ABI_MAJOR}, got ${major}`);
    }
    // Bind permanent views into static slab (< heap-start-address). Because
    // rt_wasm compiles with fixed min == max pages, these views NEVER detach.
    const memBuf = exp.memory.buffer;
    this.slabOutL = new Float32Array(memBuf, slabInfo.outLPtr, MAX_BLOCK_FRAMES);
    this.slabOutR = new Float32Array(memBuf, slabInfo.outRPtr, MAX_BLOCK_FRAMES);
    this.slabEventsI32 = new Int32Array(memBuf, slabInfo.eventsPtr, 2048 * SAB_SLOT_STRIDE_I32);
    this.slabEventsF32 = new Float32Array(memBuf, slabInfo.eventsPtr, 2048 * SAB_SLOT_STRIDE_I32);
    this.wasm = exp;
    this.wasmHandle = typeof exp.walzer_create === "function" ? exp.walzer_create(sampleRate) : 1;
    this.port.postMessage({ type: "ready", abiVersion: ver, mode: this.transportMode });
  }

  onMessage(data) {
    if (!data || typeof data.type !== "string") return;
    if (data.type === "attach-sab") {
      this.attachSab(data.ctrlSab, data.slotsSab, data.ringCapacity);
    } else if (data.type === "attach-wasm") {
      this.attachWasm(data.module, data.slabInfo).catch((err) => {
        this.port.postMessage({ type: "error", message: String(err) });
      });
    } else if (data.type === "play") {
      this.running = true;
      this.gateTarget = 1.0;
    } else if (data.type === "pause") {
      this.gateTarget = 0.0;
    } else if (data.type === "stop") {
      this.running = false;
      this.frameCursor = 0;
      this.vActive.fill(0);
    } else if (data.type === "intensity") {
      if (Number.isFinite(data.value)) {
        this.intensity = Math.max(0, Math.min(1, data.value));
      }
    } else if (data.type === "events" && Array.isArray(data.events)) {
      // MessagePort fallback path when crossOriginIsolated is false
      for (let i = 0; i < data.events.length; i++) {
        if (this.portQueue.length < 1024) this.portQueue.push(data.events[i]);
      }
    } else if (data.type === "dispose") {
      this.disposed = true;
      this.running = false;
      if (this.wasm && this.wasmHandle && typeof this.wasm.walzer_destroy === "function") {
        this.wasm.walzer_destroy(this.wasmHandle);
      }
      this.wasm = null;
      this.wasmHandle = 0;
    }
  }

  applyEvent(sampleOffset, kind, channel, key, value, aux) {
    if (this.wasm && this.slabEventsI32 && this.pendingEventsCount < 2048) {
      const base = this.pendingEventsCount * SAB_SLOT_STRIDE_I32;
      this.slabEventsI32[base] = sampleOffset | 0;
      this.slabEventsI32[base + 1] = (kind & 0xffff) | ((channel & 0xff) << 16) | ((key & 0xff) << 24);
      this.slabEventsI32[base + 2] = -1;
      this.slabEventsF32[base + 3] = value;
      this.slabEventsI32[base + 4] = aux | 0;
      this.pendingEventsCount++;
    }
    if (kind === EV_INTENSITY && Number.isFinite(value)) {
      this.intensity = Math.max(0, Math.min(1, value));
    } else if (kind === EV_TRACK_TRIM && channel < this.trackTrims.length && Number.isFinite(value)) {
      this.trackTrims[channel] = Math.max(0, Math.min(4, value));
    } else if (kind === EV_SEEK) {
      this.frameCursor = aux >>> 0;
    } else if (kind === EV_NOTE_ON && value > 0) {
      let slot = -1;
      for (let i = 0; i < this.maxVoices; i++) {
        if (this.vActive[i] === 0) {
          slot = i;
          break;
        }
      }
      if (slot < 0) slot = 0;
      this.vActive[slot] = 1;
      this.vNote[slot] = key;
      this.vFreq[slot] = 440.0 * Math.pow(2.0, (key - 69) / 12.0);
      this.vPhase[slot] = 0.0;
      this.vAmp[slot] = Math.min(1.0, value) * 0.28;
      this.vEnv[slot] = 1.0;
      this.vDecay[slot] = Math.exp(-3.2 / sampleRate);
    } else if (kind === EV_NOTE_OFF) {
      for (let i = 0; i < this.maxVoices; i++) {
        if (this.vActive[i] === 1 && this.vNote[i] === key) {
          this.vDecay[i] = Math.exp(-35.0 / sampleRate);
        }
      }
    }
  }

  process(_inputs, outputs) {
    const out = outputs[0];
    if (!out || out.length === 0) return !this.disposed;
    const outL = out[0];
    const outR = out.length > 1 ? out[1] : null;
    const frames = outL.length;

    outL.fill(0);
    if (outR) outR.fill(0);

    this.pendingEventsCount = 0;
    if (this.sabRing) {
      this.sabRing.drain((off, kind, ch, key, val, aux) =>
        this.applyEvent(off, kind, ch, key, val, aux),
      );
    }
    if (this.portQueue.length > 0) {
      for (let i = 0; i < this.portQueue.length; i++) {
        const e = this.portQueue[i];
        this.applyEvent(
          e.sampleOffset | 0,
          e.kind | 0,
          e.channel | 0,
          e.key | 0,
          Number(e.value) || 0,
          e.aux | 0,
        );
      }
      this.portQueue.length = 0;
    }

    if (!this.running) {
      return !this.disposed;
    }

    if (this.wasm && this.slabOutL && this.slabOutR) {
      const status = this.wasm.walzer_render_planar(
        this.wasmHandle,
        frames,
        this.pendingEventsCount,
      );
      if (status > 0) {
        for (let i = 0; i < frames; i++) {
          outL[i] = this.slabOutL[i];
          if (outR) outR[i] = this.slabOutR[i];
        }
      }
    } else {
      // Zero-alloc deterministic fallback synth for standalone preview / live MIDI
      const gainScale = 0.25 + 0.75 * this.intensity;
      const twoPi = 6.283185307179586;
      for (let v = 0; v < this.maxVoices; v++) {
        if (this.vActive[v] === 0) continue;
        let phase = this.vPhase[v];
        const inc = this.vFreq[v] / sampleRate;
        let env = this.vEnv[v];
        const dec = this.vDecay[v];
        const amp = this.vAmp[v] * gainScale;
        for (let i = 0; i < frames; i++) {
          const s = Math.sin(phase * twoPi) * amp * env;
          outL[i] += s;
          if (outR) outR[i] += s;
          phase += inc;
          if (phase >= 1.0) phase -= 1.0;
          env *= dec;
        }
        this.vPhase[v] = phase;
        this.vEnv[v] = env;
        if (env < 1e-4) this.vActive[v] = 0;
      }
      for (let i = 0; i < frames; i++) {
        const l = outL[i];
        outL[i] = l / (1.0 + Math.abs(l));
        if (outR) {
          const r = outR[i];
          outR[i] = r / (1.0 + Math.abs(r));
        }
      }
    }

    // Smooth click-free pause/resume gate
    if (this.gate !== this.gateTarget) {
      const step = (this.gateTarget > this.gate ? 1 : -1) / (PAUSE_FADE_SEC * sampleRate);
      let g = this.gate;
      for (let i = 0; i < frames; i++) {
        g = Math.max(0, Math.min(1, g + step));
        outL[i] *= g;
        if (outR) outR[i] *= g;
      }
      this.gate = g;
      if (g === 0 && this.gateTarget === 0) {
        this.running = false;
      }
    }

    this.frameCursor += frames;
    if (++this.tick % 16 === 0) {
      this.port.postMessage({
        type: "telemetry",
        frame: this.frameCursor,
        seconds: this.frameCursor / sampleRate,
        transport: this.transportMode,
      });
    }
    return !this.disposed;
  }
}

registerProcessor("walzer-mbt-processor", WalzerWorkletProcessor);
