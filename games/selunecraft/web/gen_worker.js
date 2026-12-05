/**
 * SelûneCraft v3 — Off-Thread Chunk Generation Worker (SC3-A-012, A-019, A-020)
 * Runs chunk generation outside the render thread, tags every reply with
 * (worldId, cx, cz, residency), discards stale replies on eviction or world
 * switch, and reports structured { ok: false, error } failures without
 * publishing incomplete chunks.
 */

let cachedMbtModulePromise = null;

async function loadDefaultGenerator() {
  if (!cachedMbtModulePromise) {
    let ver = "";
    try {
      ver = new URL(import.meta.url).search || "";
    } catch {}
    cachedMbtModulePromise = import(`./selunecraft_mbt.mjs${ver}`).catch((err) => {
      cachedMbtModulePromise = null;
      throw err;
    });
  }
  const mod = await cachedMbtModulePromise;
  if (typeof mod.mc_gen_chunk !== "function") {
    throw new Error("mc_gen_chunk export is not available in selunecraft_mbt.mjs.");
  }
  return mod.mc_gen_chunk;
}

export function chunkKeyString(cx, cz) {
  return `${cx | 0},${cz | 0}`;
}

export function normalizeChunkBytes(raw) {
  if (raw instanceof Uint8Array) return raw;
  if (raw instanceof ArrayBuffer) return new Uint8Array(raw);
  if (ArrayBuffer.isView(raw)) {
    return new Uint8Array(raw.buffer.slice(raw.byteOffset, raw.byteOffset + raw.byteLength));
  }
  if (Array.isArray(raw)) {
    return Uint8Array.from(raw);
  }
  return null;
}

/**
 * SC3-A-020: Returns true iff a generation reply matches the active world and
 * current chunk residency token.
 */
export function isReplyCurrent(reply, activeWorldId, activeResidencyByChunk) {
  if (!reply || typeof reply !== "object") return false;
  if (reply.worldId !== activeWorldId) return false;
  if (!Number.isInteger(reply.cx) || !Number.isInteger(reply.cz)) return false;
  const key = chunkKeyString(reply.cx, reply.cz);
  const expectedResidency = activeResidencyByChunk instanceof Map
    ? activeResidencyByChunk.get(key)
    : activeResidencyByChunk?.[key];
  if (expectedResidency === undefined || expectedResidency === null) return false;
  return reply.residency === expectedResidency;
}

function extractSeedParts(src, fallbackLo = 0, fallbackHi = 0) {
  if (src && (Number.isInteger(src.seedLo) || Number.isInteger(src.seedHi))) {
    return [(src.seedLo ?? 0) | 0, (src.seedHi ?? 0) | 0];
  }
  if (src && typeof src.seed === "bigint") {
    const lo = Number(BigInt.asIntN(32, src.seed & 0xffffffffn));
    const hi = Number(BigInt.asIntN(32, (src.seed >> 32n) & 0xffffffffn));
    return [lo, hi];
  }
  if (src && Number.isSafeInteger(src.seed)) {
    const big = BigInt(src.seed);
    const lo = Number(BigInt.asIntN(32, big & 0xffffffffn));
    const hi = Number(BigInt.asIntN(32, (big >> 32n) & 0xffffffffn));
    return [lo, hi];
  }
  return [fallbackLo | 0, fallbackHi | 0];
}

/**
 * Execute one chunk generation request and return a tagged reply.
 * Never throws; any validation or generator failure returns { ok: false, error }.
 */
export async function handleGenRequest(msg, generatorFn = null, opts = null) {
  const worldId = msg?.worldId ?? null;
  const cx = msg?.cx;
  const cz = msg?.cz;
  const residency = msg?.residency ?? null;
  const [seedLo, seedHi] = extractSeedParts(msg);

  if (typeof worldId !== "string" || worldId.length === 0) {
    return { type: "gen_reply", ok: false, worldId, cx, cz, residency, error: "Invalid or missing worldId." };
  }
  if (!Number.isInteger(cx) || cx < -2147483648 || cx > 2147483647) {
    return { type: "gen_reply", ok: false, worldId, cx, cz, residency, error: `Invalid chunk cx: ${cx}` };
  }
  if (!Number.isInteger(cz) || cz < -2147483648 || cz > 2147483647) {
    return { type: "gen_reply", ok: false, worldId, cx, cz, residency, error: `Invalid chunk cz: ${cz}` };
  }
  if (residency === null || residency === undefined || (typeof residency !== "number" && typeof residency !== "bigint")) {
    return { type: "gen_reply", ok: false, worldId, cx, cz, residency, error: "Invalid or missing residency token." };
  }

  try {
    const gen = typeof generatorFn === "function" ? generatorFn : await loadDefaultGenerator();
    const residencyBig = typeof residency === "bigint" ? residency : BigInt(residency);
    const useLegacy3Arg = Boolean(opts?.legacy3Arg || gen?.legacy3Arg);
    const raw = useLegacy3Arg
      ? await gen(cx | 0, cz | 0, residency)
      : await gen(seedLo, seedHi, cx | 0, cz | 0, residencyBig);
    const bytes = normalizeChunkBytes(raw);
    if (!bytes) {
      return {
        type: "gen_reply",
        ok: false,
        worldId,
        cx: cx | 0,
        cz: cz | 0,
        residency,
        error: "Generator returned incomplete or non-byte chunk payload.",
      };
    }
    return {
      type: "gen_reply",
      ok: true,
      worldId,
      cx: cx | 0,
      cz: cz | 0,
      residency,
      bytes,
    };
  } catch (err) {
    return {
      type: "gen_reply",
      ok: false,
      worldId,
      cx: cx | 0,
      cz: cz | 0,
      residency,
      error: String(err?.message || err || "Unknown chunk generation failure."),
    };
  }
}

/**
 * Main-thread client managing a dedicated chunk generation Worker with
 * startup/crash error reporting (SC3-A-019) and stale reply filtering (SC3-A-020).
 */
export class GenWorkerClient {
  constructor(opts = {}) {
    this.workerUrl = opts.workerUrl || new URL("./gen_worker.js", import.meta.url);
    this.workerFactory = opts.workerFactory || null;
    this.activeWorldId = opts.worldId ?? null;
    const [seedLo, seedHi] = extractSeedParts(opts);
    this.seedLo = seedLo;
    this.seedHi = seedHi;
    this.activeResidency = new Map();
    this._inFlight = new Map();
    this._worker = null;
    this._startupError = null;
    this._workerDead = false;
    this._workerError = null;
    this._terminated = false;
    this._consecutiveTimeouts = 0;
    this.maxConsecutiveTimeouts =
      Number.isFinite(opts.maxConsecutiveTimeouts) && opts.maxConsecutiveTimeouts > 0
        ? Math.floor(opts.maxConsecutiveTimeouts)
        : 3;
    this.genTimeoutMs =
      Number.isFinite(opts.genTimeoutMs) && opts.genTimeoutMs > 0
        ? opts.genTimeoutMs
        : 4000;
    this._initWorker();
  }

  _initWorker() {
    try {
      if (typeof this.workerFactory === "function") {
        this._worker = this.workerFactory(this.workerUrl);
      } else {
        if (typeof Worker !== "function") {
          throw new Error("Web Worker API is unavailable.");
        }
        this._worker = new Worker(this.workerUrl, { type: "module" });
      }
      if (!this._worker || typeof this._worker.postMessage !== "function") {
        throw new Error("Worker factory did not return a valid Worker instance.");
      }
      this._worker.onmessage = (event) => this._handleMessage(event?.data);
      this._worker.onerror = (event) => {
        const msg = event?.message || "Generation worker crashed.";
        this._workerDead = true;
        this._workerError = `Worker error: ${msg}`;
        this._failAllInFlight(this._workerError);
      };
      this._worker.onmessageerror = () => {
        this._failAllInFlight("Generation worker message deserialization error.");
      };
    } catch (err) {
      this._worker = null;
      this._workerDead = true;
      this._startupError = String(err?.message || err || "Failed to start generation worker.");
    }
  }

  get isAvailable() {
    return (
      !this._terminated &&
      !this._workerDead &&
      this._worker !== null &&
      this._startupError === null
    );
  }

  get startupError() {
    return this._startupError;
  }

  get pendingCount() {
    return this._inFlight.size;
  }

  setWorld(worldId, opts = null) {
    this.activeWorldId = worldId;
    if (opts) {
      const [seedLo, seedHi] = extractSeedParts(opts, this.seedLo, this.seedHi);
      this.seedLo = seedLo;
      this.seedHi = seedHi;
    }
    this.activeResidency.clear();
    for (const [key, req] of this._inFlight.entries()) {
      req.resolve({
        ok: false,
        stale: true,
        worldId: req.worldId,
        cx: req.cx,
        cz: req.cz,
        residency: req.residency,
        error: "Discarded due to world switch.",
      });
      this._inFlight.delete(key);
    }
  }

  evictChunk(cx, cz) {
    const key = chunkKeyString(cx, cz);
    this.activeResidency.delete(key);
    const req = this._inFlight.get(key);
    if (req) {
      this._inFlight.delete(key);
      req.resolve({
        ok: false,
        stale: true,
        worldId: req.worldId,
        cx: req.cx,
        cz: req.cz,
        residency: req.residency,
        error: "Discarded due to chunk eviction.",
      });
    }
  }

  requestChunk(worldId, cx, cz, residency, opts = null) {
    const x = cx | 0;
    const z = cz | 0;
    const [seedLo, seedHi] = extractSeedParts(opts, this.seedLo, this.seedHi);
    if (this._terminated) {
      return Promise.resolve({
        ok: false,
        worldId,
        cx: x,
        cz: z,
        residency,
        error: "Generation worker has been terminated.",
      });
    }
    if (!this.isAvailable) {
      return Promise.resolve({
        ok: false,
        worldId,
        cx: x,
        cz: z,
        residency,
        error: this._workerError || this._startupError || "Generation worker unavailable.",
      });
    }

    this.activeWorldId = worldId;
    const key = chunkKeyString(x, z);
    const prev = this._inFlight.get(key);
    if (prev) {
      this._inFlight.delete(key);
      prev.resolve({
        ok: false,
        stale: true,
        worldId: prev.worldId,
        cx: prev.cx,
        cz: prev.cz,
        residency: prev.residency,
        error: "Superseded by newer residency request.",
      });
    }

    this.activeResidency.set(key, residency);
    const reqTimeoutMs =
      opts && Number.isFinite(opts.timeoutMs) && opts.timeoutMs > 0
        ? opts.timeoutMs
        : this.genTimeoutMs;
    return new Promise((resolve) => {
      let timer = null;
      let settled = false;
      const finish = (result) => {
        if (settled) return;
        settled = true;
        if (timer !== null) {
          clearTimeout(timer);
          timer = null;
        }
        resolve(result);
      };
      const entry = { worldId, cx: x, cz: z, residency, resolve: finish };
      this._inFlight.set(key, entry);
      if (Number.isFinite(reqTimeoutMs) && reqTimeoutMs > 0) {
        timer = setTimeout(() => {
          timer = null;
          if (this._inFlight.get(key) === entry) {
            this._inFlight.delete(key);
          }
          finish({
            ok: false,
            worldId,
            cx: x,
            cz: z,
            residency,
            error: "timeout",
          });
          this._consecutiveTimeouts += 1;
          if (this._consecutiveTimeouts >= this.maxConsecutiveTimeouts) {
            this._workerDead = true;
            this._workerError = `Generation worker unresponsive after ${this._consecutiveTimeouts} consecutive timeouts.`;
            this._failAllInFlight(this._workerError);
          }
        }, reqTimeoutMs);
        if (timer && typeof timer.unref === "function") timer.unref();
      }
      try {
        this._worker.postMessage({
          type: "gen_request",
          worldId,
          seedLo,
          seedHi,
          cx: x,
          cz: z,
          residency,
        });
      } catch (err) {
        if (this._inFlight.get(key) === entry) {
          this._inFlight.delete(key);
        }
        finish({
          ok: false,
          worldId,
          cx: x,
          cz: z,
          residency,
          error: String(err?.message || err || "Failed to post request to generation worker."),
        });
      }
    });
  }

  _handleMessage(reply) {
    if (!reply || reply.type !== "gen_reply") return;
    if (!isReplyCurrent(reply, this.activeWorldId, this.activeResidency)) {
      return; // SC3-A-020: silently discard stale reply
    }
    const key = chunkKeyString(reply.cx, reply.cz);
    const req = this._inFlight.get(key);
    if (!req || req.worldId !== reply.worldId || req.residency !== reply.residency) {
      return;
    }
    this._inFlight.delete(key);
    if (!reply.ok) {
      req.resolve({
        ok: false,
        worldId: reply.worldId,
        cx: reply.cx,
        cz: reply.cz,
        residency: reply.residency,
        error: reply.error || "Chunk generation failed.",
      });
      return;
    }
    const bytes = normalizeChunkBytes(reply.bytes);
    if (!bytes) {
      req.resolve({
        ok: false,
        worldId: reply.worldId,
        cx: reply.cx,
        cz: reply.cz,
        residency: reply.residency,
        error: "Received malformed chunk payload from worker.",
      });
      return;
    }
    this._consecutiveTimeouts = 0;
    req.resolve({
      ok: true,
      worldId: reply.worldId,
      cx: reply.cx,
      cz: reply.cz,
      residency: reply.residency,
      bytes,
    });
  }

  _failAllInFlight(errorMsg) {
    for (const [key, req] of this._inFlight.entries()) {
      this._inFlight.delete(key);
      req.resolve({
        ok: false,
        worldId: req.worldId,
        cx: req.cx,
        cz: req.cz,
        residency: req.residency,
        error: errorMsg,
      });
    }
  }

  terminate() {
    this._terminated = true;
    this._failAllInFlight("Generation worker terminated.");
    if (this._worker && typeof this._worker.terminate === "function") {
      this._worker.terminate();
    }
    this._worker = null;
  }
}

const isWorkerGlobal =
  typeof self !== "undefined" &&
  typeof self.postMessage === "function" &&
  typeof window === "undefined" &&
  typeof process === "undefined";

if (isWorkerGlobal) {
  self.onmessage = async (event) => {
    const msg = event?.data;
    if (!msg || msg.type !== "gen_request") return;
    const reply = await handleGenRequest(msg);
    if (reply.ok && reply.bytes instanceof Uint8Array && reply.bytes.byteOffset === 0 && reply.bytes.byteLength === reply.bytes.buffer.byteLength) {
      self.postMessage(reply, [reply.bytes.buffer]);
    } else {
      self.postMessage(reply);
    }
  };
}
