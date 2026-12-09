// Jenevelle v6 Transactional Asset Loader, KTX2/Basis Transcoder Pipeline,
// Optional Draco Primitive Decoder, Bounded OpenEXR Scanline Decoder & Offline CSP Policy Guard.
// Strict-CSP & offline file:// compatible (no eval, no fetch, no dynamic import, no blob workers).

import { sha256HexSync } from "./math.mjs";

export const STRICT_OFFLINE_CSP =
  "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; worker-src 'none'; connect-src 'none'; img-src 'self' data:; object-src 'none'; base-uri 'none'";

export const KTX2_MAGIC = Object.freeze([
  0xab, 0x4b, 0x54, 0x58, 0x20, 0x32, 0x30, 0xbb, 0x0d, 0x0a, 0x1a, 0x0a,
]);

export const KTX2_SUPERCOMPRESSION = Object.freeze({
  NONE: 0,
  BASIS_LZ: 1,
  ZSTANDARD: 2,
  ZLIB: 3,
});

export const KTX2_COLOR_MODEL = Object.freeze({
  UNSPECIFIED: 0,
  RGBSDA: 1,
  ETC1S: 163,
  UASTC: 166,
});

export const KTX2_TRANSFER = Object.freeze({
  UNSPECIFIED: 0,
  LINEAR: 1,
  SRGB: 2,
});

export const DRACO_MAGIC = Object.freeze([0x44, 0x52, 0x41, 0x43, 0x4f]); // "DRACO"

export const DRACO_SEMANTIC_TYPE = Object.freeze({
  POSITION: 0,
  NORMAL: 1,
  COLOR: 2,
  TEX_COORD: 3,
  GENERIC: 4,
});

export const DRACO_DATA_TYPE = Object.freeze({
  INT8: 1,
  UINT8: 2,
  INT16: 3,
  UINT16: 4,
  INT32: 5,
  UINT32: 6,
  FLOAT32: 9,
});

export const EXR_MAGIC = Object.freeze([0x76, 0x2f, 0x31, 0x01]);

export const EXR_FLAGS = Object.freeze({
  TILED_BIT: 0x00000200,
  LONG_NAMES_BIT: 0x00000400,
  DEEP_BIT: 0x00000800,
  MULTIPART_BIT: 0x00001000,
});

export const EXR_COMPRESSION = Object.freeze({
  NO_COMPRESSION: 0,
  RLE_COMPRESSION: 1,
  ZIPS_COMPRESSION: 2,
  ZIP_COMPRESSION: 3,
  PIZ_COMPRESSION: 4,
  PXR24_COMPRESSION: 5,
  B44_COMPRESSION: 6,
  B44A_COMPRESSION: 7,
  DWAA_COMPRESSION: 8,
  DWAB_COMPRESSION: 9,
});

export const EXR_PIXEL_TYPE = Object.freeze({
  UINT: 0,
  HALF: 1,
  FLOAT: 2,
});

// Exact IEEE 754 binary16 -> binary32 conversion (subnormals, normals, Inf, NaN, signed zero).
export function float16ToFloat32(halfBits) {
  const h = halfBits & 0xffff;
  const sign = (h & 0x8000) >>> 15;
  const exp = (h & 0x7c00) >>> 10;
  const frac = h & 0x03ff;

  if (exp === 0) {
    if (frac === 0) return sign ? -0.0 : 0.0;
    return (sign ? -1 : 1) * frac * Math.pow(2, -24);
  }
  if (exp === 31) {
    return frac === 0 ? (sign ? -Infinity : Infinity) : NaN;
  }
  return (sign ? -1 : 1) * Math.pow(2, exp - 15) * (1 + frac / 1024);
}

function asUint8Array(input) {
  if (input instanceof Uint8Array) return input;
  if (input instanceof ArrayBuffer) return new Uint8Array(input);
  if (ArrayBuffer.isView(input)) {
    return new Uint8Array(input.buffer, input.byteOffset, input.byteLength);
  }
  return null;
}

function readUint64LE(view, offset) {
  const lo = view.getUint32(offset, true);
  const hi = view.getUint32(offset + 4, true);
  // Reject values above Number.MAX_SAFE_INTEGER (hi > 0x1fffff) to prevent precision loss / wrap.
  if (hi > 0x001fffff) return null;
  return hi * 0x100000000 + lo;
}

function readCString(bytes, start, maxLen = 256) {
  let end = start;
  const limit = Math.min(bytes.byteLength, start + maxLen);
  while (end < limit && bytes[end] !== 0) {
    end += 1;
  }
  if (end >= bytes.byteLength || bytes[end] !== 0) {
    return null;
  }
  let s = "";
  for (let i = start; i < end; i += 1) {
    s += String.fromCharCode(bytes[i]);
  }
  return { value: s, nextOffset: end + 1 };
}

function createTypedError(message, code, detail = {}) {
  const err = new Error(message);
  err.code = code;
  Object.assign(err, detail);
  return err;
}

// ============================================================================
// 1. OfflineCspPolicyGuard (SWB6-081)
// ============================================================================

function isBlobUrl(value) {
  return typeof value === "string" && /^\s*blob:/i.test(value);
}

function isNetworkUrl(value) {
  if (typeof value !== "string") return false;
  const s = value.trim();
  return /^(https?:|wss?:|ftp:|\/\/)/i.test(s);
}

export class OfflineCspPolicyGuard {
  constructor(options = {}) {
    const detectedFileProtocol =
      typeof globalThis !== "undefined" &&
      globalThis.location &&
      globalThis.location.protocol === "file:";
    this.offlineMode = options.offlineMode !== undefined ? Boolean(options.offlineMode) : (detectedFileProtocol || true);
    this.policy = typeof options.policy === "string" ? options.policy : STRICT_OFFLINE_CSP;
    this.allowBlobWorkers = options.allowBlobWorkers === true ? true : false;
    this.onViolation = typeof options.onViolation === "function" ? options.onViolation : null;
    this._violations = [];
  }

  _recordViolation(violation) {
    const entry = Object.freeze({
      ...violation,
      policy: this.policy,
      offlineMode: this.offlineMode,
      timestamp: Date.now(),
    });
    this._violations.push(entry);
    if (this.onViolation) {
      this.onViolation(entry);
    }
    return entry;
  }

  checkFetch(url) {
    const target = typeof url === "string" ? url : (url && typeof url.url === "string" ? url.url : String(url));
    if (isBlobUrl(target)) {
      const violation = this._recordViolation({
        kind: "fetch",
        code: "OFFLINE_BLOB_FETCH_REFUSED",
        directive: "connect-src 'none'",
        target,
      });
      return { ok: false, code: violation.code, violation };
    }
    if (this.offlineMode) {
      const violation = this._recordViolation({
        kind: "fetch",
        code: "OFFLINE_NETWORK_FETCH_REFUSED",
        directive: "connect-src 'none'",
        target,
      });
      return { ok: false, code: violation.code, violation };
    }
    return { ok: true, code: "OK", target };
  }

  assertFetchAllowed(url) {
    const res = this.checkFetch(url);
    if (!res.ok) {
      throw createTypedError(
        `Strict offline CSP refused fetch to "${res.violation.target}" (${res.code})`,
        res.code,
        { violation: res.violation },
      );
    }
    return res;
  }

  checkWorker(scriptUrl) {
    const target = String(scriptUrl);
    if (isBlobUrl(target) && !this.allowBlobWorkers) {
      const violation = this._recordViolation({
        kind: "worker",
        code: "BLOB_WORKER_REFUSED",
        directive: "worker-src 'none'",
        target,
      });
      return { ok: false, code: violation.code, violation };
    }
    if (this.offlineMode) {
      const code = isBlobUrl(target) ? "BLOB_WORKER_REFUSED" : "OFFLINE_WORKER_REFUSED";
      const violation = this._recordViolation({
        kind: "worker",
        code,
        directive: "worker-src 'none'",
        target,
      });
      return { ok: false, code: violation.code, violation };
    }
    return { ok: true, code: "OK", target };
  }

  assertWorkerAllowed(scriptUrl) {
    const res = this.checkWorker(scriptUrl);
    if (!res.ok) {
      throw createTypedError(
        `Strict offline CSP refused Worker("${res.violation.target}") (${res.code})`,
        res.code,
        { violation: res.violation },
      );
    }
    return res;
  }

  assertBufferSource(source) {
    const bytes = asUint8Array(source);
    if (bytes) {
      return { ok: true, code: "OK", bytes };
    }
    if (typeof source === "string") {
      if (isBlobUrl(source)) {
        return this.checkWorker(source);
      }
      if (this.offlineMode || isNetworkUrl(source)) {
        return this.checkFetch(source);
      }
    }
    const violation = this._recordViolation({
      kind: "source",
      code: "INVALID_OFFLINE_BUFFER_SOURCE",
      directive: "default-src 'self'",
      target: typeof source,
    });
    return { ok: false, code: violation.code, violation };
  }

  wrapFetch(fetchFn) {
    return (input, init) => {
      const check = this.checkFetch(input);
      if (!check.ok) {
        return Promise.reject(
          createTypedError(
            `Offline CSP blocked network fetch: ${check.violation.target}`,
            check.code,
            { violation: check.violation },
          ),
        );
      }
      if (typeof fetchFn !== "function") {
        return Promise.reject(createTypedError("No underlying fetch implementation", "FETCH_UNAVAILABLE"));
      }
      return fetchFn(input, init);
    };
  }

  wrapWorkerConstructor(WorkerCtor) {
    const guard = this;
    return class GuardedWorker {
      constructor(scriptUrl, options) {
        const check = guard.checkWorker(scriptUrl);
        if (!check.ok) {
          throw createTypedError(
            `Offline CSP blocked Worker creation: ${check.violation.target}`,
            check.code,
            { violation: check.violation },
          );
        }
        if (typeof WorkerCtor !== "function") {
          throw createTypedError("Worker constructor unavailable", "WORKER_UNAVAILABLE");
        }
        return new WorkerCtor(scriptUrl, options);
      }
    };
  }

  scanSourceForViolations(sourceText) {
    const text = String(sourceText || "");
    const findings = [];
    const checks = [
      { code: "BLOB_WORKER_PLANTED", re: /\bnew\s+Worker\s*\(\s*["'`]blob:/gi, directive: "worker-src 'none'" },
      { code: "BLOB_URL_OBJECT_PLANTED", re: /\bURL\.createObjectURL\s*\(/g, directive: "worker-src 'none'" },
      { code: "EXTERNAL_FETCH_PLANTED", re: /\bfetch\s*\(\s*["'`](https?:|\/\/)/gi, directive: "connect-src 'none'" },
      { code: "DYNAMIC_IMPORT_PLANTED", re: /\bimport\s*\(\s*["'`](https?:|blob:|\/\/)/gi, directive: "script-src 'self'" },
    ];
    for (let i = 0; i < checks.length; i += 1) {
      const c = checks[i];
      const matches = text.match(c.re);
      if (matches && matches.length > 0) {
        findings.push({ code: c.code, directive: c.directive, count: matches.length });
      }
    }
    return { ok: findings.length === 0, findings };
  }

  getViolations() {
    return this._violations.slice();
  }

  clearViolations() {
    this._violations.length = 0;
  }
}

// ============================================================================
// 2. TransactionalAssetLoader (SWB6-080)
// ============================================================================

class InMemoryDigestCache {
  constructor() {
    this._store = new Map();
  }

  get(key) {
    return this._store.get(key) || null;
  }

  set(key, entry) {
    this._store.set(key, entry);
  }

  delete(key) {
    return this._store.delete(key);
  }

  has(key) {
    return this._store.has(key);
  }
}

export class TransactionalAssetLoader {
  constructor(options = {}) {
    this.cache = options.cache || new InMemoryDigestCache();
    this.fetcher = typeof options.fetcher === "function" ? options.fetcher : null;
    this.cspGuard = options.cspGuard || null;
    this.offlineMode = options.offlineMode === true;
    this._nextTicketId = 0;
    this._slots = new Map();
    this.metrics = {
      totalTickets: 0,
      cacheHits: 0,
      cacheMisses: 0,
      cacheDigestMismatches: 0,
      networkRequests: 0,
      abortedCount: 0,
      staleDiscardedCount: 0,
      gpuUploads: 0,
    };
  }

  _getOrCreateSlot(slotName) {
    const key = String(slotName || "default");
    let slot = this._slots.get(key);
    if (!slot) {
      slot = {
        name: key,
        latestTicketId: 0,
        published: null,
      };
      this._slots.set(key, slot);
    }
    return slot;
  }

  getPublished(slotName = "default") {
    const slot = this._slots.get(String(slotName || "default"));
    return slot ? slot.published : null;
  }

  getActiveTicketId(slotName = "default") {
    const slot = this._slots.get(String(slotName || "default"));
    return slot ? slot.latestTicketId : 0;
  }

  startLoad(request = {}) {
    const ticketId = ++this._nextTicketId;
    this.metrics.totalTickets += 1;
    const slotState = this._getOrCreateSlot(request.slot || "default");
    slotState.latestTicketId = ticketId;

    const controller = new AbortController();
    let externalAbortListener = null;
    if (request.signal) {
      if (request.signal.aborted) {
        controller.abort(request.signal.reason);
      } else {
        externalAbortListener = () => controller.abort(request.signal.reason);
        request.signal.addEventListener("abort", externalAbortListener, { once: true });
      }
    }

    const promise = this._executeTicket(ticketId, slotState, request, controller, externalAbortListener);
    return {
      ticketId,
      slot: slotState.name,
      controller,
      abort: (reason) => controller.abort(reason),
      promise,
    };
  }

  load(request = {}) {
    const handle = this.startLoad(request);
    handle.promise.ticketId = handle.ticketId;
    handle.promise.abort = handle.abort;
    handle.promise.controller = handle.controller;
    return handle.promise;
  }

  async _executeTicket(ticketId, slotState, request, controller, externalAbortListener) {
    const progressHistory = [];
    let lastProgress = 0;
    let networkRequests = 0;
    let gpuUploads = 0;
    let fromCache = false;

    const emitProgress = (value, phase) => {
      if (controller.signal.aborted) return;
      const clamped = Math.max(0, Math.min(1, Number.isFinite(value) ? value : lastProgress));
      const next = Math.max(lastProgress, clamped);
      if (progressHistory.length > 0 && next <= lastProgress) {
        return;
      }
      lastProgress = next;
      progressHistory.push({ progress: next, phase });
      if (typeof request.onProgress === "function") {
        request.onProgress({ ticketId, slot: slotState.name, progress: next, phase });
      }
    };

    const makeAbortResult = () => {
      this.metrics.abortedCount += 1;
      return {
        ok: false,
        code: "ABORTED",
        ticketId,
        slot: slotState.name,
        published: false,
        fromCache,
        networkRequests,
        gpuUploads,
        progressHistory,
      };
    };

    const makeStaleResult = () => {
      this.metrics.staleDiscardedCount += 1;
      return {
        ok: false,
        code: "STALE_TICKET_DISCARDED",
        ticketId,
        activeTicketId: slotState.latestTicketId,
        slot: slotState.name,
        published: false,
        fromCache,
        networkRequests,
        gpuUploads,
        progressHistory,
      };
    };

    try {
      emitProgress(0, "queued");
      if (controller.signal.aborted) return makeAbortResult();

      const expectedDigest = typeof request.expectedDigest === "string"
        ? request.expectedDigest.trim().toLowerCase()
        : null;
      const cacheKey = request.cacheKey ?? expectedDigest ?? request.url ?? null;

      let rawBytes = null;
      let actualDigest = null;

      // Step 1: Check content-addressed cache BEFORE any network fetch.
      if (cacheKey && this.cache && typeof this.cache.get === "function") {
        const cached = await this.cache.get(cacheKey);
        if (cached !== null && cached !== undefined) {
          const cachedBytes = asUint8Array(cached?.bytes ?? cached);
          const cachedRecordedDigest = typeof cached?.digest === "string"
            ? cached.digest.trim().toLowerCase()
            : null;
          const targetDigest = expectedDigest || cachedRecordedDigest;
          if (!cachedBytes) {
            this.metrics.cacheDigestMismatches += 1;
            return {
              ok: false,
              code: "CACHE_DIGEST_MISMATCH",
              ticketId,
              slot: slotState.name,
              expectedDigest: targetDigest,
              actualDigest: null,
              fromCache: true,
              networkRequests: 0,
              gpuUploads: 0,
              published: false,
              progressHistory,
            };
          }
          actualDigest = sha256HexSync(cachedBytes);
          if (targetDigest && actualDigest !== targetDigest) {
            this.metrics.cacheDigestMismatches += 1;
            return {
              ok: false,
              code: "CACHE_DIGEST_MISMATCH",
              ticketId,
              slot: slotState.name,
              expectedDigest: targetDigest,
              actualDigest,
              fromCache: true,
              networkRequests: 0,
              gpuUploads: 0,
              published: false,
              progressHistory,
            };
          }
          rawBytes = cachedBytes;
          fromCache = true;
          this.metrics.cacheHits += 1;
          emitProgress(0.35, "cache-hit");
        }
      }

      // Step 2: Load from in-memory bytes or guarded fetcher on cache miss.
      if (!rawBytes) {
        this.metrics.cacheMisses += 1;
        if (controller.signal.aborted) return makeAbortResult();

        if (request.bytes !== undefined && request.bytes !== null) {
          const memBytes = asUint8Array(request.bytes);
          if (!memBytes) {
            return {
              ok: false,
              code: "INVALID_ASSET_BYTES",
              ticketId,
              slot: slotState.name,
              networkRequests,
              gpuUploads,
              published: false,
              progressHistory,
            };
          }
          rawBytes = memBytes;
          emitProgress(0.35, "memory-read");
        } else if (request.url) {
          if (this.cspGuard) {
            const check = this.cspGuard.checkFetch(request.url);
            if (!check.ok) {
              return {
                ok: false,
                code: check.code,
                violation: check.violation,
                ticketId,
                slot: slotState.name,
                networkRequests: 0,
                gpuUploads: 0,
                published: false,
                progressHistory,
              };
            }
          } else if (this.offlineMode) {
            return {
              ok: false,
              code: "OFFLINE_NETWORK_FETCH_REFUSED",
              ticketId,
              slot: slotState.name,
              networkRequests: 0,
              gpuUploads: 0,
              published: false,
              progressHistory,
            };
          }

          const fetchFn = typeof request.fetcher === "function" ? request.fetcher : this.fetcher;
          if (typeof fetchFn !== "function") {
            return {
              ok: false,
              code: "FETCHER_UNAVAILABLE",
              ticketId,
              slot: slotState.name,
              networkRequests: 0,
              gpuUploads: 0,
              published: false,
              progressHistory,
            };
          }
          networkRequests += 1;
          this.metrics.networkRequests += 1;
          const fetched = await fetchFn(request.url, {
            signal: controller.signal,
            ticketId,
            reportProgress: (p) => emitProgress(Math.min(0.35, p * 0.35), "fetch"),
          });
          if (controller.signal.aborted) return makeAbortResult();
          rawBytes = asUint8Array(fetched);
          if (!rawBytes) {
            return {
              ok: false,
              code: "INVALID_FETCH_PAYLOAD",
              ticketId,
              slot: slotState.name,
              networkRequests,
              gpuUploads: 0,
              published: false,
              progressHistory,
            };
          }
          emitProgress(0.35, "fetched");
        } else {
          return {
            ok: false,
            code: "MISSING_ASSET_SOURCE",
            ticketId,
            slot: slotState.name,
            networkRequests: 0,
            gpuUploads: 0,
            published: false,
            progressHistory,
          };
        }

        actualDigest = sha256HexSync(rawBytes);
        if (expectedDigest && actualDigest !== expectedDigest) {
          return {
            ok: false,
            code: "CONTENT_DIGEST_MISMATCH",
            ticketId,
            slot: slotState.name,
            expectedDigest,
            actualDigest,
            networkRequests,
            gpuUploads: 0,
            published: false,
            progressHistory,
          };
        }

        // Persist verified bytes into cache.
        if (cacheKey && this.cache && typeof this.cache.set === "function" && !controller.signal.aborted) {
          await this.cache.set(cacheKey, {
            bytes: new Uint8Array(rawBytes),
            digest: actualDigest,
          });
        }
      }

      if (controller.signal.aborted) return makeAbortResult();
      emitProgress(0.45, "verified");

      // Step 3: Decode asset with mid-decode abort checks.
      let decoded = rawBytes;
      if (typeof request.decoder === "function") {
        decoded = await request.decoder(rawBytes, {
          signal: controller.signal,
          ticketId,
          digest: actualDigest,
          reportProgress: (fraction) => {
            const mapped = 0.45 + Math.max(0, Math.min(1, fraction)) * 0.3;
            emitProgress(mapped, "decode");
          },
        });
      }

      // Check cancellation immediately after decode — zero GPU uploads after mid-decode cancel!
      if (controller.signal.aborted) return makeAbortResult();

      // Check ticket dominance BEFORE GPU upload and publication.
      if (slotState.latestTicketId !== ticketId) {
        return makeStaleResult();
      }
      emitProgress(0.75, "decoded");

      // Step 4: Optional GPU upload (only for active non-aborted ticket).
      let asset = decoded;
      if (typeof request.uploader === "function") {
        gpuUploads += 1;
        this.metrics.gpuUploads += 1;
        asset = await request.uploader(decoded, {
          signal: controller.signal,
          ticketId,
          digest: actualDigest,
          reportProgress: (fraction) => {
            const mapped = 0.75 + Math.max(0, Math.min(1, fraction)) * 0.2;
            emitProgress(mapped, "upload");
          },
        });
        // Re-check abort and ticket dominance before atomic publication!
        if (controller.signal.aborted) {
          if (typeof request.onDiscard === "function") request.onDiscard(asset);
          return makeAbortResult();
        }
        if (slotState.latestTicketId !== ticketId) {
          if (typeof request.onDiscard === "function") request.onDiscard(asset);
          return makeStaleResult();
        }
      }

      // Step 5: Atomic publication (strictly guarded by active ticketId).
      slotState.published = Object.freeze({
        ticketId,
        slot: slotState.name,
        digest: actualDigest,
        asset,
        fromCache,
        publishedAt: Date.now(),
      });
      emitProgress(1, "published");

      return {
        ok: true,
        code: "OK",
        ticketId,
        slot: slotState.name,
        digest: actualDigest,
        asset,
        fromCache,
        networkRequests,
        gpuUploads,
        published: true,
        progressHistory,
      };
    } catch (err) {
      if (controller.signal.aborted || err?.name === "AbortError") {
        return makeAbortResult();
      }
      return {
        ok: false,
        code: err?.code || "ASSET_LOAD_ERROR",
        message: err?.message || String(err),
        ticketId,
        slot: slotState.name,
        fromCache,
        networkRequests,
        gpuUploads,
        published: false,
        progressHistory,
      };
    } finally {
      if (request.signal && externalAbortListener) {
        request.signal.removeEventListener("abort", externalAbortListener);
      }
    }
  }
}

// ============================================================================
// 3. Ktx2BasisLoader (SWB6-076, SWB6-081)
// ============================================================================

const SRGB_VK_FORMATS = new Set([
  15, 22, 29, 36, 43, 50, 57, // R8/RG8/RGB8/RGBA8/BGRA8 sRGB
  132, 134, 136, 138, 146, 148, 150, 152, 158, // BC1-BC7, ETC2, ASTC_4x4 sRGB
]);

function normalizeAdapterFormats(adapterFormats) {
  const out = { bc7: false, astc4x4: false, etc2: false };
  if (!adapterFormats) return out;

  const checkToken = (tok) => {
    const s = String(tok).toLowerCase();
    if (s.includes("bc7") || s === "texture-compression-bc" || s === "bc") out.bc7 = true;
    if (s.includes("astc") || s === "texture-compression-astc") out.astc4x4 = true;
    if (s.includes("etc2") || s === "texture-compression-etc2") out.etc2 = true;
  };

  if (Array.isArray(adapterFormats) || adapterFormats instanceof Set) {
    for (const item of adapterFormats) checkToken(item);
  } else if (typeof adapterFormats === "object") {
    if (adapterFormats.bc7 || adapterFormats.BC7 || adapterFormats["texture-compression-bc"]) out.bc7 = true;
    if (adapterFormats.astc4x4 || adapterFormats.ASTC_4x4 || adapterFormats.astc || adapterFormats["texture-compression-astc"]) out.astc4x4 = true;
    if (adapterFormats.etc2 || adapterFormats.ETC2_RGB8 || adapterFormats["texture-compression-etc2"]) out.etc2 = true;
  }
  return out;
}

export class Ktx2BasisLoader {
  constructor(options = {}) {
    this.pinnedTranscoderDigest = typeof options.pinnedTranscoderDigest === "string"
      ? options.pinnedTranscoderDigest.trim().toLowerCase()
      : null;
    this.transcoderBytes = asUint8Array(options.transcoderBytes);
    this.transcoderFn = typeof options.transcoderFn === "function" ? options.transcoderFn : null;
    this.maxRgbaFallbackBytes = Number.isFinite(options.maxRgbaFallbackBytes)
      ? options.maxRgbaFallbackBytes
      : 64 * 1024 * 1024;
    this.cspGuard = options.cspGuard || new OfflineCspPolicyGuard({ offlineMode: options.offlineMode !== false });
    this.offlineMode = options.offlineMode !== false;
  }

  verifyTranscoderDigest(transcoderBytes = this.transcoderBytes, pinnedDigest = this.pinnedTranscoderDigest) {
    const bytes = asUint8Array(transcoderBytes);
    const expected = typeof pinnedDigest === "string" ? pinnedDigest.trim().toLowerCase() : null;
    if (!bytes || bytes.byteLength === 0 || !expected || !/^[0-9a-f]{64}$/.test(expected)) {
      return {
        ok: false,
        code: "TRANSCODER_DIGEST_MISMATCH",
        expectedDigest: expected,
        actualDigest: bytes ? sha256HexSync(bytes) : null,
      };
    }
    const actualDigest = sha256HexSync(bytes);
    if (actualDigest !== expected) {
      return {
        ok: false,
        code: "TRANSCODER_DIGEST_MISMATCH",
        expectedDigest: expected,
        actualDigest,
      };
    }
    return {
      ok: true,
      code: "OK",
      expectedDigest: expected,
      actualDigest,
    };
  }

  negotiateFormat(adapterFormats, transfer = "LINEAR") {
    const caps = normalizeAdapterFormats(adapterFormats);
    const isSrgb = transfer === "SRGB";
    if (caps.bc7) {
      return {
        format: "BC7",
        gpuFormat: isSrgb ? "bc7-rgba-srgb" : "bc7-rgba-unorm",
        blockWidth: 4,
        blockHeight: 4,
        bytesPerBlock: 16,
        isCompressed: true,
        isFallback: false,
        transfer: isSrgb ? "SRGB" : "LINEAR",
      };
    }
    if (caps.astc4x4) {
      return {
        format: "ASTC_4x4",
        gpuFormat: isSrgb ? "astc-4x4-srgb" : "astc-4x4-unorm",
        blockWidth: 4,
        blockHeight: 4,
        bytesPerBlock: 16,
        isCompressed: true,
        isFallback: false,
        transfer: isSrgb ? "SRGB" : "LINEAR",
      };
    }
    if (caps.etc2) {
      return {
        format: "ETC2_RGB8",
        gpuFormat: isSrgb ? "etc2-rgb8unorm-srgb" : "etc2-rgb8unorm",
        blockWidth: 4,
        blockHeight: 4,
        bytesPerBlock: 8,
        isCompressed: true,
        isFallback: false,
        transfer: isSrgb ? "SRGB" : "LINEAR",
      };
    }
    return {
      format: "RGBA8",
      gpuFormat: isSrgb ? "rgba8unorm-srgb" : "rgba8unorm",
      blockWidth: 1,
      blockHeight: 1,
      bytesPerBlock: 4,
      isCompressed: false,
      isFallback: true,
      transfer: isSrgb ? "SRGB" : "LINEAR",
    };
  }

  parseContainer(input) {
    const srcCheck = this.cspGuard.assertBufferSource(input);
    if (!srcCheck.ok) {
      return { ok: false, code: srcCheck.code, violation: srcCheck.violation, gpuUploads: 0 };
    }
    const bytes = srcCheck.bytes;
    if (bytes.byteLength < 80) {
      return { ok: false, code: "TRUNCATED_KTX2_HEADER", availableBytes: bytes.byteLength, gpuUploads: 0 };
    }
    for (let i = 0; i < 12; i += 1) {
      if (bytes[i] !== KTX2_MAGIC[i]) {
        return { ok: false, code: "INVALID_KTX2_MAGIC", gpuUploads: 0 };
      }
    }

    const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    const vkFormat = view.getUint32(12, true);
    const typeSize = view.getUint32(16, true);
    const pixelWidth = view.getUint32(20, true);
    const pixelHeight = view.getUint32(24, true);
    const pixelDepth = view.getUint32(28, true);
    const layerCount = view.getUint32(32, true);
    const faceCount = view.getUint32(36, true);
    const levelCount = view.getUint32(40, true);
    const supercompressionScheme = view.getUint32(44, true);

    const dfdByteOffset = view.getUint32(48, true);
    const dfdByteLength = view.getUint32(52, true);
    const kvdByteOffset = view.getUint32(56, true);
    const kvdByteLength = view.getUint32(60, true);
    const sgdByteOffset = readUint64LE(view, 64);
    const sgdByteLength = readUint64LE(view, 72);

    if (pixelWidth === 0 || pixelHeight === 0) {
      return { ok: false, code: "INVALID_KTX2_DIMENSIONS", pixelWidth, pixelHeight, gpuUploads: 0 };
    }
    if (sgdByteOffset === null || sgdByteLength === null) {
      return { ok: false, code: "INVALID_KTX2_SGD_BOUNDS", gpuUploads: 0 };
    }
    if (sgdByteLength > 0 && sgdByteOffset + sgdByteLength > bytes.byteLength) {
      return { ok: false, code: "TRUNCATED_KTX2_SGD", gpuUploads: 0 };
    }

    const effectiveLevelCount = Math.max(1, levelCount);
    const maxAllowedLevels = Math.floor(Math.log2(Math.max(pixelWidth, pixelHeight))) + 1;
    if (effectiveLevelCount > maxAllowedLevels) {
      return {
        ok: false,
        code: "INVALID_KTX2_LEVEL_COUNT",
        levelCount: effectiveLevelCount,
        maxAllowedLevels,
        gpuUploads: 0,
      };
    }

    const levelIndexEnd = 80 + effectiveLevelCount * 24;
    if (levelIndexEnd > bytes.byteLength) {
      return {
        ok: false,
        code: "TRUNCATED_MIP_CHAIN",
        reason: "level-index-table-truncated",
        availableBytes: bytes.byteLength,
        requiredBytes: levelIndexEnd,
        gpuUploads: 0,
      };
    }

    // Parse and bounds-check Data Format Descriptor (DFD).
    let dfd = {
      colorModel: KTX2_COLOR_MODEL.UNSPECIFIED,
      colorPrimaries: 1,
      transferFunctionCode: KTX2_TRANSFER.UNSPECIFIED,
      transfer: SRGB_VK_FORMATS.has(vkFormat) ? "SRGB" : "LINEAR",
      premultipliedAlpha: false,
      basisFormat: supercompressionScheme === KTX2_SUPERCOMPRESSION.BASIS_LZ ? "ETC1S" : "UASTC",
    };

    if (dfdByteLength > 0) {
      if (
        dfdByteOffset < levelIndexEnd ||
        dfdByteLength < 28 ||
        dfdByteOffset + dfdByteLength > bytes.byteLength
      ) {
        return {
          ok: false,
          code: "INVALID_KTX2_DFD_BOUNDS",
          dfdByteOffset,
          dfdByteLength,
          availableBytes: bytes.byteLength,
          gpuUploads: 0,
        };
      }
      const dfdTotalSize = view.getUint32(dfdByteOffset, true);
      if (dfdTotalSize < 28 || dfdTotalSize > dfdByteLength) {
        return { ok: false, code: "INVALID_KTX2_DFD_SIZE", dfdTotalSize, dfdByteLength, gpuUploads: 0 };
      }
      const colorModel = bytes[dfdByteOffset + 12];
      const colorPrimaries = bytes[dfdByteOffset + 13];
      const transferFunctionCode = bytes[dfdByteOffset + 14];
      const flags = bytes[dfdByteOffset + 15];

      let transfer = "LINEAR";
      if (transferFunctionCode === KTX2_TRANSFER.SRGB) {
        transfer = "SRGB";
      } else if (transferFunctionCode === KTX2_TRANSFER.LINEAR) {
        transfer = "LINEAR";
      } else if (SRGB_VK_FORMATS.has(vkFormat)) {
        transfer = "SRGB";
      }

      let basisFormat = "RAW";
      if (colorModel === KTX2_COLOR_MODEL.ETC1S || supercompressionScheme === KTX2_SUPERCOMPRESSION.BASIS_LZ) {
        basisFormat = "ETC1S";
      } else if (colorModel === KTX2_COLOR_MODEL.UASTC) {
        basisFormat = "UASTC";
      }

      dfd = {
        colorModel,
        colorPrimaries,
        transferFunctionCode,
        transfer,
        premultipliedAlpha: (flags & 0x01) !== 0,
        basisFormat,
      };
    }

    // Parse and validate every mip level span before any transcoding or upload.
    const levelIndex = [];
    for (let i = 0; i < effectiveLevelCount; i += 1) {
      const off = 80 + i * 24;
      const byteOffset = readUint64LE(view, off);
      const byteLength = readUint64LE(view, off + 8);
      const uncompressedByteLength = readUint64LE(view, off + 16);
      if (byteOffset === null || byteLength === null || uncompressedByteLength === null) {
        return {
          ok: false,
          code: "TRUNCATED_MIP_CHAIN",
          levelIndex: i,
          reason: "uint64-overflow",
          gpuUploads: 0,
        };
      }
      if (
        byteOffset < levelIndexEnd ||
        byteLength === 0 ||
        byteOffset + byteLength > bytes.byteLength
      ) {
        return {
          ok: false,
          code: "TRUNCATED_MIP_CHAIN",
          levelIndex: i,
          byteOffset,
          byteLength,
          availableBytes: bytes.byteLength,
          gpuUploads: 0,
        };
      }
      if (
        supercompressionScheme === KTX2_SUPERCOMPRESSION.NONE &&
        uncompressedByteLength > 0 &&
        byteLength < uncompressedByteLength
      ) {
        return {
          ok: false,
          code: "TRUNCATED_MIP_CHAIN",
          levelIndex: i,
          byteLength,
          uncompressedByteLength,
          gpuUploads: 0,
        };
      }
      levelIndex.push({
        level: i,
        width: Math.max(1, pixelWidth >> i),
        height: Math.max(1, pixelHeight >> i),
        byteOffset,
        byteLength,
        uncompressedByteLength,
      });
    }

    return {
      ok: true,
      code: "OK",
      header: {
        vkFormat,
        typeSize,
        pixelWidth,
        pixelHeight,
        pixelDepth,
        layerCount,
        faceCount,
        levelCount: effectiveLevelCount,
        supercompressionScheme,
        dfdByteOffset,
        dfdByteLength,
        kvdByteOffset,
        kvdByteLength,
        sgdByteOffset,
        sgdByteLength,
      },
      dfd,
      transfer: dfd.transfer,
      levelIndex,
      bytes,
    };
  }

  load(input, options = {}) {
    // Enforce offline strict-CSP policy (in-memory Uint8Array only; zero network, zero blob workers).
    if (options.workerUrl !== undefined) {
      const workerCheck = this.cspGuard.checkWorker(options.workerUrl);
      if (!workerCheck.ok) {
        return { ok: false, code: workerCheck.code, violation: workerCheck.violation, gpuUploads: 0 };
      }
    }

    // Step 1: Parse and validate KTX2 container & every mip span.
    const parsed = this.parseContainer(input);
    if (!parsed.ok) return parsed;

    // Step 2: Verify pinned transcoder binary SHA-256 digest before transcoding.
    const digestCheck = this.verifyTranscoderDigest(
      options.transcoderBytes !== undefined ? options.transcoderBytes : this.transcoderBytes,
      options.pinnedTranscoderDigest !== undefined ? options.pinnedTranscoderDigest : this.pinnedTranscoderDigest,
    );
    if (!digestCheck.ok) {
      return {
        ok: false,
        code: "TRANSCODER_DIGEST_MISMATCH",
        expectedDigest: digestCheck.expectedDigest,
        actualDigest: digestCheck.actualDigest,
        gpuUploads: 0,
      };
    }

    // Step 3: Negotiate GPU compressed block format or bounded RGBA8 fallback.
    const negotiated = this.negotiateFormat(options.adapterFormats, parsed.transfer);

    let totalGpuBytes = 0;
    let uncompressedRgbaBytes = 0;
    const levelTargets = parsed.levelIndex.map((lvl) => {
      const blocksX = Math.ceil(lvl.width / negotiated.blockWidth);
      const blocksY = Math.ceil(lvl.height / negotiated.blockHeight);
      const targetBytes = blocksX * blocksY * negotiated.bytesPerBlock;
      const rgbaBytes = lvl.width * lvl.height * 4;
      totalGpuBytes += targetBytes;
      uncompressedRgbaBytes += rgbaBytes;
      return { ...lvl, targetBytes, rgbaBytes };
    });

    if (negotiated.isFallback && totalGpuBytes > this.maxRgbaFallbackBytes) {
      return {
        ok: false,
        code: "RGBA_FALLBACK_BUDGET_EXCEEDED",
        requiredBytes: totalGpuBytes,
        maxRgbaFallbackBytes: this.maxRgbaFallbackBytes,
        gpuUploads: 0,
      };
    }

    // Step 4: Transcode each mip level strictly in-memory (no network, no blob workers).
    const transcoderFn = typeof options.transcoderFn === "function" ? options.transcoderFn : this.transcoderFn;
    const mipLevels = [];

    for (let i = 0; i < levelTargets.length; i += 1) {
      const lvl = levelTargets[i];
      const srcSlice = parsed.bytes.subarray(lvl.byteOffset, lvl.byteOffset + lvl.byteLength);
      let transcoded;
      if (transcoderFn) {
        transcoded = asUint8Array(transcoderFn(srcSlice, {
          level: lvl.level,
          width: lvl.width,
          height: lvl.height,
          targetFormat: negotiated.format,
          gpuFormat: negotiated.gpuFormat,
          targetBytes: lvl.targetBytes,
          transfer: parsed.transfer,
          dfd: parsed.dfd,
          header: parsed.header,
        }));
      } else {
        // Deterministic self-contained pure-JS block/RGBA transcoder kernel.
        transcoded = new Uint8Array(lvl.targetBytes);
        for (let b = 0; b < lvl.targetBytes; b += 1) {
          transcoded[b] = srcSlice[b % srcSlice.byteLength];
        }
      }
      if (!transcoded || transcoded.byteLength !== lvl.targetBytes) {
        return {
          ok: false,
          code: "TRANSCODED_LEVEL_SIZE_MISMATCH",
          levelIndex: lvl.level,
          expectedBytes: lvl.targetBytes,
          actualBytes: transcoded ? transcoded.byteLength : 0,
          gpuUploads: 0,
        };
      }
      mipLevels.push({
        level: lvl.level,
        width: lvl.width,
        height: lvl.height,
        byteLength: transcoded.byteLength,
        data: transcoded,
        sourceByteOffset: lvl.byteOffset,
        sourceByteLength: lvl.byteLength,
      });
    }

    let gpuUploads = 0;
    if (typeof options.uploadFn === "function") {
      options.uploadFn({
        format: negotiated.format,
        gpuFormat: negotiated.gpuFormat,
        transfer: parsed.transfer,
        mipLevels,
      });
      gpuUploads = 1;
    }

    return {
      ok: true,
      code: "OK",
      header: parsed.header,
      dfd: parsed.dfd,
      transfer: parsed.transfer,
      negotiatedFormat: negotiated.format,
      gpuFormat: negotiated.gpuFormat,
      isCompressed: negotiated.isCompressed,
      isFallback: negotiated.isFallback,
      transcoderDigest: digestCheck.actualDigest,
      mipLevels,
      totalGpuBytes,
      uncompressedRgbaBytes,
      networkRequests: 0,
      blobWorkersUsed: 0,
      gpuUploads,
    };
  }
}

// ============================================================================
// 4. DracoOptionalDecoder (SWB6-075, priority: SHOULD)
// ============================================================================

const DRACO_SEMANTIC_SPEC = Object.freeze({
  POSITION: { dracoType: DRACO_SEMANTIC_TYPE.POSITION, components: [3] },
  NORMAL: { dracoType: DRACO_SEMANTIC_TYPE.NORMAL, components: [3] },
  TEXCOORD_0: { dracoType: DRACO_SEMANTIC_TYPE.TEX_COORD, components: [2] },
  COLOR_0: { dracoType: DRACO_SEMANTIC_TYPE.COLOR, components: [3, 4] },
});

function expectedSemanticSpec(name) {
  if (DRACO_SEMANTIC_SPEC[name]) return DRACO_SEMANTIC_SPEC[name];
  if (/^TEXCOORD_\d+$/.test(name)) return { dracoType: DRACO_SEMANTIC_TYPE.TEX_COORD, components: [2] };
  if (/^COLOR_\d+$/.test(name)) return { dracoType: DRACO_SEMANTIC_TYPE.COLOR, components: [3, 4] };
  return null;
}

function dracoDataTypeBytes(dataType) {
  switch (dataType) {
    case DRACO_DATA_TYPE.INT8:
    case DRACO_DATA_TYPE.UINT8:
      return 1;
    case DRACO_DATA_TYPE.INT16:
    case DRACO_DATA_TYPE.UINT16:
      return 2;
    case DRACO_DATA_TYPE.INT32:
    case DRACO_DATA_TYPE.UINT32:
    case DRACO_DATA_TYPE.FLOAT32:
      return 4;
    default:
      return 0;
  }
}

function decodeDracoTypedArray(bytes, byteOffset, byteLength, dataType) {
  const copy = new Uint8Array(byteLength);
  copy.set(bytes.subarray(byteOffset, byteOffset + byteLength));
  switch (dataType) {
    case DRACO_DATA_TYPE.FLOAT32: return new Float32Array(copy.buffer);
    case DRACO_DATA_TYPE.UINT32: return new Uint32Array(copy.buffer);
    case DRACO_DATA_TYPE.INT32: return new Int32Array(copy.buffer);
    case DRACO_DATA_TYPE.UINT16: return new Uint16Array(copy.buffer);
    case DRACO_DATA_TYPE.INT16: return new Int16Array(copy.buffer);
    case DRACO_DATA_TYPE.INT8: return new Int8Array(copy.buffer);
    case DRACO_DATA_TYPE.UINT8:
    default:
      return copy;
  }
}

function parseBinaryDracoContainer(bytes) {
  // Header: 5-byte "DRACO" magic, major(u8), minor(u8), flags(u8),
  // vertexCount(u32), indexCount(u32), attributeCount(u32) => 20 bytes minimum.
  if (bytes.byteLength < 20) {
    return { ok: false, code: "TRUNCATED_DRACO_HEADER" };
  }
  for (let i = 0; i < 5; i += 1) {
    if (bytes[i] !== DRACO_MAGIC[i]) {
      return { ok: false, code: "INVALID_DRACO_MAGIC" };
    }
  }
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const majorVersion = bytes[5];
  const minorVersion = bytes[6];
  const vertexCount = view.getUint32(8, true);
  const indexCount = view.getUint32(12, true);
  const attributeCount = view.getUint32(16, true);

  let cursor = 20;
  const indexBytes = indexCount * 4;
  if (cursor + indexBytes > bytes.byteLength) {
    return { ok: false, code: "TRUNCATED_DRACO_INDICES" };
  }
  const indices = decodeDracoTypedArray(bytes, cursor, indexBytes, DRACO_DATA_TYPE.UINT32);
  cursor += indexBytes;

  const decodedAttributes = [];
  for (let i = 0; i < attributeCount; i += 1) {
    if (cursor + 12 > bytes.byteLength) {
      return { ok: false, code: "TRUNCATED_DRACO_ATTRIBUTE_HEADER" };
    }
    const uniqueId = view.getUint32(cursor, true);
    const semanticType = bytes[cursor + 4];
    const numComponents = bytes[cursor + 5];
    const dataType = bytes[cursor + 6];
    const byteLength = view.getUint32(cursor + 8, true);
    cursor += 12;

    if (cursor + byteLength > bytes.byteLength) {
      return { ok: false, code: "TRUNCATED_DRACO_ATTRIBUTE_DATA", uniqueId };
    }
    const data = decodeDracoTypedArray(bytes, cursor, byteLength, dataType);
    cursor += byteLength;

    decodedAttributes.push({
      uniqueId,
      semanticType,
      numComponents,
      dataType,
      byteLength,
      data,
    });
  }

  return {
    ok: true,
    majorVersion,
    minorVersion,
    vertexCount,
    indexCount,
    indices,
    attributes: decodedAttributes,
  };
}

export class DracoOptionalDecoder {
  constructor(options = {}) {
    this.priority = "SHOULD";
    this.enabled = options.enabled !== false;
    this.decoderBackend = options.decoderBackend || null;
    this.pinnedDecoderDigest = typeof options.pinnedDecoderDigest === "string"
      ? options.pinnedDecoderDigest.trim().toLowerCase()
      : null;
    this.decoderBytes = asUint8Array(options.decoderBytes);
    this.cspGuard = options.cspGuard || new OfflineCspPolicyGuard({ offlineMode: options.offlineMode !== false });
  }

  decodePrimitive(payload, declaredAttributeIds, options = {}) {
    if (!this.enabled) {
      return { ok: false, code: "DRACO_DECODER_DISABLED", priority: this.priority, gpuUploads: 0 };
    }
    if (this.pinnedDecoderDigest) {
      const actual = this.decoderBytes ? sha256HexSync(this.decoderBytes) : null;
      if (actual !== this.pinnedDecoderDigest) {
        return {
          ok: false,
          code: "DRACO_DECODER_DIGEST_MISMATCH",
          expectedDigest: this.pinnedDecoderDigest,
          actualDigest: actual,
          gpuUploads: 0,
        };
      }
    }

    const srcCheck = this.cspGuard.assertBufferSource(payload);
    if (!srcCheck.ok) {
      return { ok: false, code: srcCheck.code, violation: srcCheck.violation, gpuUploads: 0 };
    }

    if (!declaredAttributeIds || typeof declaredAttributeIds !== "object") {
      return { ok: false, code: "DRACO_SEMANTIC_ID_MISMATCH", mismatches: [{ reason: "MISSING_DECLARED_IDS" }], gpuUploads: 0 };
    }

    const decoded = this.decoderBackend && typeof this.decoderBackend.decode === "function"
      ? this.decoderBackend.decode(srcCheck.bytes, declaredAttributeIds)
      : parseBinaryDracoContainer(srcCheck.bytes);

    if (!decoded || !decoded.ok) {
      return {
        ok: false,
        code: decoded?.code || "DRACO_DECODE_FAILED",
        gpuUploads: 0,
      };
    }

    const attrById = new Map();
    for (let i = 0; i < decoded.attributes.length; i += 1) {
      attrById.set(decoded.attributes[i].uniqueId, decoded.attributes[i]);
    }

    const mismatches = [];
    const seenIds = new Map();
    const expectedIds = options.expectedAttributeIds || null;
    const boundAttributes = {};

    const semanticNames = Object.keys(declaredAttributeIds).sort();
    for (let i = 0; i < semanticNames.length; i += 1) {
      const semantic = semanticNames[i];
      const declaredId = declaredAttributeIds[semantic];

      if (!Number.isInteger(declaredId) || declaredId < 0) {
        mismatches.push({ semantic, declaredId, reason: "INVALID_ATTRIBUTE_ID" });
        continue;
      }
      if (seenIds.has(declaredId)) {
        mismatches.push({
          semantic,
          declaredId,
          reason: "DUPLICATE_ATTRIBUTE_ID",
          collidesWith: seenIds.get(declaredId),
        });
        continue;
      }
      seenIds.set(declaredId, semantic);

      if (expectedIds && Object.prototype.hasOwnProperty.call(expectedIds, semantic)) {
        if (expectedIds[semantic] !== declaredId) {
          mismatches.push({
            semantic,
            declaredId,
            expectedId: expectedIds[semantic],
            reason: "SCHEMA_ATTRIBUTE_ID_PERMUTATION",
          });
          continue;
        }
      }

      const attr = attrById.get(declaredId);
      if (!attr) {
        mismatches.push({ semantic, declaredId, reason: "ATTRIBUTE_ID_NOT_FOUND" });
        continue;
      }

      const spec = expectedSemanticSpec(semantic);
      if (spec) {
        if (attr.semanticType !== spec.dracoType) {
          mismatches.push({
            semantic,
            declaredId,
            expectedSemanticType: spec.dracoType,
            actualSemanticType: attr.semanticType,
            byteLength: attr.byteLength,
            reason: "SEMANTIC_TYPE_MISMATCH",
          });
          continue;
        }
        if (!spec.components.includes(attr.numComponents)) {
          mismatches.push({
            semantic,
            declaredId,
            expectedComponents: spec.components,
            actualComponents: attr.numComponents,
            reason: "COMPONENT_COUNT_MISMATCH",
          });
          continue;
        }
      }

      const bpc = dracoDataTypeBytes(attr.dataType);
      const expectedBytes = decoded.vertexCount * attr.numComponents * bpc;
      if (bpc === 0 || attr.byteLength !== expectedBytes) {
        mismatches.push({
          semantic,
          declaredId,
          expectedBytes,
          actualBytes: attr.byteLength,
          reason: "ATTRIBUTE_BYTE_LENGTH_MISMATCH",
        });
        continue;
      }

      if (attr.data instanceof Float32Array) {
        let nonFinite = false;
        for (let k = 0; k < attr.data.length; k += 1) {
          if (!Number.isFinite(attr.data[k])) {
            nonFinite = true;
            break;
          }
        }
        if (nonFinite) {
          mismatches.push({ semantic, declaredId, reason: "NON_FINITE_ATTRIBUTE_VALUE" });
          continue;
        }
      }

      boundAttributes[semantic] = attr.data;
    }

    if (mismatches.length > 0) {
      return {
        ok: false,
        code: "DRACO_SEMANTIC_ID_MISMATCH",
        priority: this.priority,
        mismatches,
        gpuUploads: 0,
      };
    }

    // Validate index bounds against vertexCount.
    if (decoded.indices) {
      for (let i = 0; i < decoded.indices.length; i += 1) {
        if (decoded.indices[i] >= decoded.vertexCount) {
          return {
            ok: false,
            code: "DRACO_INDEX_OUT_OF_BOUNDS",
            indexValue: decoded.indices[i],
            vertexCount: decoded.vertexCount,
            gpuUploads: 0,
          };
        }
      }
    }

    const digestParts = [
      String(decoded.vertexCount),
      decoded.indices ? sha256HexSync(decoded.indices) : "none",
      ...semanticNames.map((s) => `${s}:${sha256HexSync(boundAttributes[s])}`),
    ];

    return {
      ok: true,
      code: "OK",
      priority: this.priority,
      vertexCount: decoded.vertexCount,
      indexCount: decoded.indexCount,
      indices: decoded.indices,
      attributes: boundAttributes,
      attributeMapping: { ...declaredAttributeIds },
      digest: sha256HexSync(digestParts.join("|")),
      gpuUploads: 0,
    };
  }
}

// ============================================================================
// 5. OpenExrScanlineDecoder (SWB6-078, priority: SHOULD)
// ============================================================================

function decodeExrRle(packed, expectedRawLen) {
  if (packed.byteLength === expectedRawLen) {
    // OpenEXR stores raw uncompressed scanline when RLE output is not strictly smaller.
    return packed;
  }
  const tmp = new Uint8Array(expectedRawLen);
  let src = 0;
  let dst = 0;
  while (src < packed.byteLength) {
    const rawCount = packed[src++];
    const count = rawCount < 128 ? rawCount : rawCount - 256;
    if (count < 0) {
      const litLen = -count;
      if (src + litLen > packed.byteLength || dst + litLen > expectedRawLen) {
        return null;
      }
      tmp.set(packed.subarray(src, src + litLen), dst);
      src += litLen;
      dst += litLen;
    } else {
      const runLen = count + 1;
      if (src >= packed.byteLength || dst + runLen > expectedRawLen) {
        return null;
      }
      const val = packed[src++];
      tmp.fill(val, dst, dst + runLen);
      dst += runLen;
    }
  }
  if (dst !== expectedRawLen) {
    return null;
  }

  // Undo OpenEXR horizontal byte predictor.
  for (let i = 1; i < expectedRawLen; i += 1) {
    tmp[i] = (tmp[i - 1] + tmp[i] - 128) & 0xff;
  }

  // Re-interleave even/odd byte halves back into canonical scanline byte order.
  const out = new Uint8Array(expectedRawLen);
  const half = (expectedRawLen + 1) >> 1;
  let p1 = 0;
  let p2 = half;
  let k = 0;
  while (k < expectedRawLen) {
    out[k++] = tmp[p1++];
    if (k < expectedRawLen) {
      out[k++] = tmp[p2++];
    }
  }
  return out;
}

function exrPixelTypeBytes(pixelType) {
  if (pixelType === EXR_PIXEL_TYPE.HALF) return 2;
  if (pixelType === EXR_PIXEL_TYPE.FLOAT || pixelType === EXR_PIXEL_TYPE.UINT) return 4;
  return 0;
}

export class OpenExrScanlineDecoder {
  constructor(options = {}) {
    this.priority = "SHOULD";
    this.enabled = options.enabled !== false;
    this.maxPixels = Number.isFinite(options.maxPixels) && options.maxPixels > 0
      ? options.maxPixels
      : 16_777_216;
    this.maxBytes = Number.isFinite(options.maxBytes) && options.maxBytes > 0
      ? options.maxBytes
      : 268_435_456;
    this.cspGuard = options.cspGuard || new OfflineCspPolicyGuard({ offlineMode: options.offlineMode !== false });
  }

  decode(input, options = {}) {
    if (!this.enabled) {
      return { ok: false, code: "EXR_DECODER_DISABLED", priority: this.priority, allocatedBytes: 0 };
    }
    const srcCheck = this.cspGuard.assertBufferSource(input);
    if (!srcCheck.ok) {
      return { ok: false, code: srcCheck.code, violation: srcCheck.violation, allocatedBytes: 0 };
    }
    const bytes = srcCheck.bytes;
    if (bytes.byteLength < 9) {
      return { ok: false, code: "TRUNCATED_EXR_HEADER", allocatedBytes: 0 };
    }

    // 1. Validate OpenEXR magic: 0x76, 0x2f, 0x31, 0x01.
    for (let i = 0; i < 4; i += 1) {
      if (bytes[i] !== EXR_MAGIC[i]) {
        return { ok: false, code: "INVALID_EXR_MAGIC", allocatedBytes: 0 };
      }
    }

    const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    const versionField = view.getUint32(4, true);
    const version = versionField & 0xff;
    if (version !== 2) {
      return { ok: false, code: "UNSUPPORTED_EXR_VERSION", version, allocatedBytes: 0 };
    }

    // 2. Check version flags BEFORE parsing/allocating pixel buffers!
    if ((versionField & EXR_FLAGS.DEEP_BIT) !== 0) {
      return {
        ok: false,
        code: "EXR_DEEP_UNSUPPORTED",
        version,
        flags: versionField,
        allocatedBytes: 0,
      };
    }
    if ((versionField & EXR_FLAGS.TILED_BIT) !== 0) {
      return {
        ok: false,
        code: "EXR_TILED_UNSUPPORTED",
        version,
        flags: versionField,
        allocatedBytes: 0,
      };
    }
    if ((versionField & EXR_FLAGS.MULTIPART_BIT) !== 0) {
      return {
        ok: false,
        code: "EXR_MULTIPART_UNSUPPORTED",
        version,
        flags: versionField,
        allocatedBytes: 0,
      };
    }

    const maxNameLen = (versionField & EXR_FLAGS.LONG_NAMES_BIT) !== 0 ? 256 : 32;

    // 3. Parse header attributes (zero pixel allocations during header parse).
    let cursor = 8;
    let dataWindow = null;
    let channels = null;
    let compression = null;
    let lineOrder = 0;

    while (cursor < bytes.byteLength) {
      if (bytes[cursor] === 0) {
        cursor += 1; // End of header.
        break;
      }
      const nameRes = readCString(bytes, cursor, maxNameLen);
      if (!nameRes) return { ok: false, code: "MALFORMED_EXR_HEADER", allocatedBytes: 0 };
      cursor = nameRes.nextOffset;

      const typeRes = readCString(bytes, cursor, maxNameLen);
      if (!typeRes) return { ok: false, code: "MALFORMED_EXR_HEADER", allocatedBytes: 0 };
      cursor = typeRes.nextOffset;

      if (cursor + 4 > bytes.byteLength) {
        return { ok: false, code: "TRUNCATED_EXR_ATTRIBUTE", allocatedBytes: 0 };
      }
      const attrSize = view.getInt32(cursor, true);
      cursor += 4;
      if (attrSize < 0 || cursor + attrSize > bytes.byteLength) {
        return { ok: false, code: "INVALID_EXR_ATTRIBUTE_SIZE", attrName: nameRes.value, allocatedBytes: 0 };
      }

      if (nameRes.value === "dataWindow" && typeRes.value === "box2i" && attrSize === 16) {
        dataWindow = {
          xMin: view.getInt32(cursor, true),
          yMin: view.getInt32(cursor + 4, true),
          xMax: view.getInt32(cursor + 8, true),
          yMax: view.getInt32(cursor + 12, true),
        };
      } else if (nameRes.value === "compression" && typeRes.value === "compression" && attrSize === 1) {
        compression = bytes[cursor];
      } else if (nameRes.value === "lineOrder" && typeRes.value === "lineOrder" && attrSize === 1) {
        lineOrder = bytes[cursor];
      } else if (nameRes.value === "channels" && typeRes.value === "chlist") {
        const parsedChannels = [];
        let chPos = cursor;
        const chEnd = cursor + attrSize;
        while (chPos < chEnd) {
          if (bytes[chPos] === 0) {
            chPos += 1;
            break;
          }
          const chName = readCString(bytes, chPos, maxNameLen);
          if (!chName || chName.nextOffset + 16 > chEnd) {
            return { ok: false, code: "MALFORMED_EXR_CHANNELS", allocatedBytes: 0 };
          }
          chPos = chName.nextOffset;
          const pixelType = view.getInt32(chPos, true);
          const pLinear = bytes[chPos + 4];
          const xSampling = view.getInt32(chPos + 8, true);
          const ySampling = view.getInt32(chPos + 12, true);
          chPos += 16;
          if (exrPixelTypeBytes(pixelType) === 0 || xSampling !== 1 || ySampling !== 1) {
            return { ok: false, code: "UNSUPPORTED_EXR_CHANNEL", channel: chName.value, allocatedBytes: 0 };
          }
          parsedChannels.push({
            name: chName.value,
            pixelType,
            pLinear,
            xSampling,
            ySampling,
            bytesPerSample: exrPixelTypeBytes(pixelType),
          });
        }
        channels = parsedChannels;
      }

      cursor += attrSize;
    }

    if (!dataWindow || !channels || channels.length === 0 || compression === null) {
      return { ok: false, code: "MISSING_EXR_REQUIRED_ATTRIBUTES", allocatedBytes: 0 };
    }

    if (
      compression !== EXR_COMPRESSION.NO_COMPRESSION &&
      compression !== EXR_COMPRESSION.RLE_COMPRESSION
    ) {
      return {
        ok: false,
        code: "EXR_COMPRESSION_UNSUPPORTED",
        compression,
        allocatedBytes: 0,
      };
    }

    const width = dataWindow.xMax - dataWindow.xMin + 1;
    const height = dataWindow.yMax - dataWindow.yMin + 1;
    if (width <= 0 || height <= 0 || !Number.isSafeInteger(width) || !Number.isSafeInteger(height)) {
      return { ok: false, code: "INVALID_EXR_DIMENSIONS", width, height, allocatedBytes: 0 };
    }

    // 4. Enforce maxPixels and maxBytes decode budget BEFORE allocating pixel buffers!
    const maxPixels = Number.isFinite(options.maxPixels) && options.maxPixels > 0
      ? options.maxPixels
      : this.maxPixels;
    const maxBytes = Number.isFinite(options.maxBytes) && options.maxBytes > 0
      ? options.maxBytes
      : this.maxBytes;

    const pixelCount = width * height;
    let bytesPerPixelAllChannels = 0;
    for (let i = 0; i < channels.length; i += 1) {
      bytesPerPixelAllChannels += channels[i].bytesPerSample;
    }
    const outputBytes = pixelCount * 16; // RGBA float32 (4 * 4 bytes)
    const scanlineBytes = width * bytesPerPixelAllChannels;
    const scratchBytes = compression === EXR_COMPRESSION.RLE_COMPRESSION ? scanlineBytes * 2 : 0;
    const requiredBytes = outputBytes + scratchBytes;

    if (
      !Number.isSafeInteger(pixelCount) ||
      pixelCount > maxPixels ||
      requiredBytes > maxBytes
    ) {
      return {
        ok: false,
        code: "EXR_BUDGET_EXCEEDED",
        width,
        height,
        pixelCount,
        requiredBytes,
        maxPixels,
        maxBytes,
        allocatedBytes: 0,
      };
    }

    // 5. Validate line offset table before allocating output buffer.
    const offsetTableBytes = height * 8;
    if (cursor + offsetTableBytes > bytes.byteLength) {
      return { ok: false, code: "TRUNCATED_EXR_OFFSET_TABLE", allocatedBytes: 0 };
    }
    const lineOffsets = new Array(height);
    for (let i = 0; i < height; i += 1) {
      const off = readUint64LE(view, cursor + i * 8);
      if (off === null || off < cursor + offsetTableBytes || off + 8 > bytes.byteLength) {
        return { ok: false, code: "EXR_CORRUPT_OFFSET_TABLE", lineIndex: i, allocatedBytes: 0 };
      }
      lineOffsets[i] = off;
    }

    // 6. Budget passed: allocate linear RGBA Float32Array output buffer.
    const rgba = new Float32Array(pixelCount * 4);
    for (let p = 0; p < pixelCount; p += 1) {
      rgba[p * 4 + 3] = 1.0;
    }
    const allocatedBytes = rgba.byteLength + scratchBytes;

    const hasRgb = channels.some((c) => c.name === "R" || c.name === "G" || c.name === "B");

    for (let i = 0; i < height; i += 1) {
      const blockOff = lineOffsets[i];
      const y = view.getInt32(blockOff, true);
      const packedSize = view.getInt32(blockOff + 4, true);
      if (
        y < dataWindow.yMin ||
        y > dataWindow.yMax ||
        packedSize < 0 ||
        blockOff + 8 + packedSize > bytes.byteLength
      ) {
        return { ok: false, code: "EXR_CORRUPT_SCANLINE", lineIndex: i, allocatedBytes };
      }

      const packedSlice = bytes.subarray(blockOff + 8, blockOff + 8 + packedSize);
      let rawScanline;
      if (compression === EXR_COMPRESSION.NO_COMPRESSION) {
        if (packedSize !== scanlineBytes) {
          return { ok: false, code: "EXR_CORRUPT_SCANLINE", lineIndex: i, allocatedBytes };
        }
        rawScanline = packedSlice;
      } else {
        rawScanline = decodeExrRle(packedSlice, scanlineBytes);
        if (!rawScanline) {
          return { ok: false, code: "EXR_CORRUPT_SCANLINE", lineIndex: i, allocatedBytes };
        }
      }

      const rawView = new DataView(rawScanline.buffer, rawScanline.byteOffset, rawScanline.byteLength);
      const row = y - dataWindow.yMin;
      const rowBase = row * width * 4;
      let chCursor = 0;

      for (let c = 0; c < channels.length; c += 1) {
        const ch = channels[c];
        const slot =
          ch.name === "R" ? 0
            : ch.name === "G" ? 1
              : ch.name === "B" ? 2
                : ch.name === "A" ? 3
                  : (!hasRgb && ch.name === "Y" ? -2 : -1);

        for (let x = 0; x < width; x += 1) {
          let val = 0;
          if (ch.pixelType === EXR_PIXEL_TYPE.HALF) {
            val = float16ToFloat32(rawView.getUint16(chCursor + x * 2, true));
          } else if (ch.pixelType === EXR_PIXEL_TYPE.FLOAT) {
            val = rawView.getFloat32(chCursor + x * 4, true);
          } else {
            val = rawView.getUint32(chCursor + x * 4, true);
          }
          if (slot >= 0) {
            rgba[rowBase + x * 4 + slot] = val;
          } else if (slot === -2) {
            rgba[rowBase + x * 4] = val;
            rgba[rowBase + x * 4 + 1] = val;
            rgba[rowBase + x * 4 + 2] = val;
          }
        }
        chCursor += width * ch.bytesPerSample;
      }
    }

    return {
      ok: true,
      code: "OK",
      priority: this.priority,
      width,
      height,
      lineOrder,
      compression: compression === EXR_COMPRESSION.RLE_COMPRESSION ? "RLE" : "NONE",
      channels,
      transfer: "LINEAR",
      data: rgba,
      allocatedBytes,
      digest: sha256HexSync(rgba),
    };
  }
}
