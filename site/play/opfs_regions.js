/**
 * SelûneCraft v3 — OPFS 32x32 Region-File Chunk Store (SC3-A-011)
 * Persists modified chunks into 32x32 region files in the Origin Private File
 * System with serialized per-region/per-chunk read/write, revision header
 * validation, CRC-32 integrity checks, and per-entry corruption quarantine.
 */

export const REGION_SIZE = 32;
export const CHUNKS_PER_REGION = REGION_SIZE * REGION_SIZE;
export const REGION_MAGIC = 0x53435233; // "SCR3"
export const REGION_FORMAT_VERSION = 1;
export const CHUNK_ENTRY_MAGIC = 0x53434333; // "SCC3"
export const REGION_HEADER_BYTES = 16;
export const SLOT_ENTRY_BYTES = 24;
export const CHUNK_HEADER_BYTES = 24;
export const DATA_START_OFFSET = REGION_HEADER_BYTES + CHUNKS_PER_REGION * SLOT_ENTRY_BYTES;

const FLAG_NORMAL = 0;
const FLAG_QUARANTINED = 1;

const CRC32_TABLE = (() => {
  const table = new Uint32Array(256);
  for (let i = 0; i < 256; i++) {
    let c = i;
    for (let k = 0; k < 8; k++) {
      c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
    }
    table[i] = c >>> 0;
  }
  return table;
})();

function normalizeZero(n) {
  return n === 0 ? 0 : n;
}

function assertInt32(value, name) {
  if (!Number.isInteger(value) || value < -2147483648 || value > 2147483647) {
    throw new RangeError(`${name} must be a signed 32-bit integer, got ${value}`);
  }
  return value | 0;
}

function toBigRevision(revision) {
  if (typeof revision === "bigint") {
    if (revision < 0n) throw new RangeError(`revision must be non-negative, got ${revision}`);
    return revision;
  }
  if (!Number.isSafeInteger(revision) || revision < 0) {
    throw new RangeError(`revision must be a non-negative integer, got ${revision}`);
  }
  return BigInt(revision);
}

function toUint8Array(data) {
  if (data instanceof Uint8Array) return data;
  if (data instanceof ArrayBuffer) return new Uint8Array(data);
  if (ArrayBuffer.isView(data)) return new Uint8Array(data.buffer, data.byteOffset, data.byteLength);
  throw new TypeError("Chunk payload must be a Uint8Array, ArrayBuffer, or ArrayBufferView.");
}

export function crc32(bytes, start = 0, length = bytes.byteLength - start) {
  let c = 0xffffffff;
  const end = start + length;
  for (let i = start; i < end; i++) {
    c = CRC32_TABLE[(c ^ bytes[i]) & 0xff] ^ (c >>> 8);
  }
  return (c ^ 0xffffffff) >>> 0;
}

export function bytesEqual(a, b) {
  if (a === b) return true;
  if (!a || !b || a.byteLength !== b.byteLength) return false;
  for (let i = 0; i < a.byteLength; i++) {
    if (a[i] !== b[i]) return false;
  }
  return true;
}

export function regionOf(cx, cz) {
  const x = assertInt32(cx, "cx");
  const z = assertInt32(cz, "cz");
  return [
    normalizeZero(Math.floor(x / REGION_SIZE)),
    normalizeZero(Math.floor(z / REGION_SIZE)),
  ];
}

export function localCoordsOf(cx, cz) {
  const x = assertInt32(cx, "cx");
  const z = assertInt32(cz, "cz");
  const lx = ((x % REGION_SIZE) + REGION_SIZE) % REGION_SIZE;
  const lz = ((z % REGION_SIZE) + REGION_SIZE) % REGION_SIZE;
  return [normalizeZero(lx), normalizeZero(lz)];
}

export function chunkSlotIndex(cx, cz) {
  const [lx, lz] = localCoordsOf(cx, cz);
  return lz * REGION_SIZE + lx;
}

export function regionFileName(rx, rz) {
  const x = assertInt32(rx, "rx");
  const z = assertInt32(rz, "rz");
  return `r.${x}.${z}.screg`;
}

export function chunkCoordKey(cx, cz) {
  return `${cx | 0},${cz | 0}`;
}

export function isOpfsAvailable() {
  return (
    typeof navigator !== "undefined" &&
    navigator !== null &&
    typeof navigator.storage !== "undefined" &&
    navigator.storage !== null &&
    typeof navigator.storage.getDirectory === "function"
  );
}

/**
 * Serialize a region's chunks (and optional quarantined raw records) into a
 * single binary 32x32 region file buffer.
 */
export function encodeRegion(rx, rz, entries, quarantined = []) {
  const regionX = assertInt32(rx, "rx");
  const regionZ = assertInt32(rz, "rz");
  const slots = new Array(CHUNKS_PER_REGION).fill(null);

  const list = entries instanceof Map ? entries.values() : entries;
  for (const entry of list) {
    if (!entry) continue;
    const cx = assertInt32(entry.cx, "cx");
    const cz = assertInt32(entry.cz, "cz");
    const [erx, erz] = regionOf(cx, cz);
    if (erx !== regionX || erz !== regionZ) {
      throw new RangeError(`Chunk (${cx}, ${cz}) belongs to region (${erx}, ${erz}), not (${regionX}, ${regionZ}).`);
    }
    const slot = chunkSlotIndex(cx, cz);
    slots[slot] = {
      cx,
      cz,
      revision: toBigRevision(entry.revision),
      bytes: toUint8Array(entry.bytes),
      flags: FLAG_NORMAL,
    };
  }

  for (const q of quarantined) {
    if (!q || !q.rawBytes) continue;
    const slot = q.slot;
    if (Number.isInteger(slot) && slot >= 0 && slot < CHUNKS_PER_REGION && !slots[slot]) {
      slots[slot] = {
        rawQuarantined: true,
        revision: toBigRevision(q.revision ?? 0n),
        rawBytes: toUint8Array(q.rawBytes),
        flags: FLAG_QUARANTINED,
      };
    }
  }

  let totalBytes = DATA_START_OFFSET;
  for (let i = 0; i < CHUNKS_PER_REGION; i++) {
    const s = slots[i];
    if (!s) continue;
    if (s.rawQuarantined) {
      totalBytes += s.rawBytes.byteLength;
    } else {
      totalBytes += CHUNK_HEADER_BYTES + s.bytes.byteLength;
    }
  }

  const out = new Uint8Array(totalBytes);
  const view = new DataView(out.buffer);
  view.setUint32(0, REGION_MAGIC, true);
  view.setUint32(4, REGION_FORMAT_VERSION, true);
  view.setInt32(8, regionX, true);
  view.setInt32(12, regionZ, true);

  let cursor = DATA_START_OFFSET;
  for (let slot = 0; slot < CHUNKS_PER_REGION; slot++) {
    const s = slots[slot];
    if (!s) continue;
    const slotOff = REGION_HEADER_BYTES + slot * SLOT_ENTRY_BYTES;
    if (s.rawQuarantined) {
      const len = s.rawBytes.byteLength;
      out.set(s.rawBytes, cursor);
      view.setBigUint64(slotOff, s.revision, true);
      view.setUint32(slotOff + 8, cursor, true);
      view.setUint32(slotOff + 12, len, true);
      view.setUint32(slotOff + 16, crc32(out, cursor, len), true);
      view.setUint32(slotOff + 20, FLAG_QUARANTINED, true);
      cursor += len;
      continue;
    }

    const payloadLen = s.bytes.byteLength;
    const recLen = CHUNK_HEADER_BYTES + payloadLen;
    view.setUint32(cursor, CHUNK_ENTRY_MAGIC, true);
    view.setInt32(cursor + 4, s.cx, true);
    view.setInt32(cursor + 8, s.cz, true);
    view.setBigUint64(cursor + 12, s.revision, true);
    view.setUint32(cursor + 20, payloadLen, true);
    out.set(s.bytes, cursor + CHUNK_HEADER_BYTES);

    const checksum = crc32(out, cursor, recLen);
    view.setBigUint64(slotOff, s.revision, true);
    view.setUint32(slotOff + 8, cursor, true);
    view.setUint32(slotOff + 12, payloadLen, true);
    view.setUint32(slotOff + 16, checksum, true);
    view.setUint32(slotOff + 20, FLAG_NORMAL, true);
    cursor += recLen;
  }

  return out;
}

/**
 * Decode a binary 32x32 region file. Corrupted chunk entries are quarantined
 * and preserved with raw bytes for recovery while all healthy chunks load.
 */
export function decodeRegion(buffer, expectedRx = null, expectedRz = null) {
  const bytes = toUint8Array(buffer);
  const chunks = new Map();
  const quarantined = [];

  if (bytes.byteLength < DATA_START_OFFSET) {
    return {
      ok: false,
      rx: expectedRx,
      rz: expectedRz,
      chunks,
      quarantined,
      error: `Region file truncated (${bytes.byteLength} < ${DATA_START_OFFSET} bytes).`,
    };
  }

  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const magic = view.getUint32(0, true);
  const version = view.getUint32(4, true);
  const rx = view.getInt32(8, true);
  const rz = view.getInt32(12, true);

  if (magic !== REGION_MAGIC) {
    return { ok: false, rx, rz, chunks, quarantined, error: `Invalid region magic 0x${magic.toString(16)}.` };
  }
  if (version !== REGION_FORMAT_VERSION) {
    return { ok: false, rx, rz, chunks, quarantined, error: `Unsupported region format version ${version}.` };
  }
  if (expectedRx !== null && rx !== (expectedRx | 0)) {
    return { ok: false, rx, rz, chunks, quarantined, error: `Region X mismatch: header=${rx}, expected=${expectedRx}.` };
  }
  if (expectedRz !== null && rz !== (expectedRz | 0)) {
    return { ok: false, rx, rz, chunks, quarantined, error: `Region Z mismatch: header=${rz}, expected=${expectedRz}.` };
  }

  for (let slot = 0; slot < CHUNKS_PER_REGION; slot++) {
    const slotOff = REGION_HEADER_BYTES + slot * SLOT_ENTRY_BYTES;
    const slotRev = view.getBigUint64(slotOff, true);
    const offset = view.getUint32(slotOff + 8, true);
    const byteLength = view.getUint32(slotOff + 12, true);
    const expectedCrc = view.getUint32(slotOff + 16, true);
    const flags = view.getUint32(slotOff + 20, true);

    if (offset === 0 && byteLength === 0 && slotRev === 0n && flags === 0) {
      continue;
    }

    const lx = slot % REGION_SIZE;
    const lz = Math.floor(slot / REGION_SIZE);
    const expectedCx = rx * REGION_SIZE + lx;
    const expectedCz = rz * REGION_SIZE + lz;

    const quarantine = (reason, rawStart, rawEnd) => {
      const clampedStart = Math.max(0, Math.min(bytes.byteLength, rawStart));
      const clampedEnd = Math.max(clampedStart, Math.min(bytes.byteLength, rawEnd));
      quarantined.push({
        slot,
        cx: expectedCx,
        cz: expectedCz,
        revision: slotRev,
        reason,
        rawBytes: bytes.slice(clampedStart, clampedEnd),
      });
    };

    if (flags === FLAG_QUARANTINED) {
      quarantine("previously-quarantined", offset, offset + byteLength);
      continue;
    }

    const recEnd = offset + CHUNK_HEADER_BYTES + byteLength;
    if (offset < DATA_START_OFFSET || recEnd > bytes.byteLength) {
      quarantine("out-of-bounds", offset, Math.min(bytes.byteLength, Math.max(offset, recEnd)));
      continue;
    }

    const actualCrc = crc32(bytes, offset, CHUNK_HEADER_BYTES + byteLength);
    if (actualCrc !== expectedCrc) {
      quarantine("crc-mismatch", offset, recEnd);
      continue;
    }

    const entryMagic = view.getUint32(offset, true);
    const entryCx = view.getInt32(offset + 4, true);
    const entryCz = view.getInt32(offset + 8, true);
    const entryRev = view.getBigUint64(offset + 12, true);
    const entryLen = view.getUint32(offset + 20, true);

    if (entryMagic !== CHUNK_ENTRY_MAGIC) {
      quarantine("invalid-chunk-magic", offset, recEnd);
      continue;
    }
    if (entryCx !== expectedCx || entryCz !== expectedCz) {
      quarantine("coord-mismatch", offset, recEnd);
      continue;
    }
    if (entryRev !== slotRev) {
      quarantine("revision-header-mismatch", offset, recEnd);
      continue;
    }
    if (entryLen !== byteLength) {
      quarantine("length-header-mismatch", offset, recEnd);
      continue;
    }

    const payload = bytes.slice(offset + CHUNK_HEADER_BYTES, recEnd);
    chunks.set(chunkCoordKey(entryCx, entryCz), {
      cx: entryCx,
      cz: entryCz,
      revision: entryRev,
      bytes: payload,
    });
  }

  return { ok: true, rx, rz, chunks, quarantined };
}

/**
 * Lightweight OPFS-compatible in-memory directory handle for non-browser tests.
 */
let NEXT_MEMORY_ROOT_ID = 1;

export function createMemoryRegionRoot() {
  const dirs = new Map();
  const files = new Map();
  const memRootId = NEXT_MEMORY_ROOT_ID++;

  function makeDir(name) {
    const subDirs = new Map();
    const subFiles = new Map();
    return {
      kind: "directory",
      name,
      async getDirectoryHandle(childName, opts = {}) {
        let d = subDirs.get(childName);
        if (!d) {
          if (!opts.create) {
            const err = new Error(`Directory not found: ${childName}`);
            err.name = "NotFoundError";
            throw err;
          }
          d = makeDir(childName);
          subDirs.set(childName, d);
        }
        return d;
      },
      async getFileHandle(fileName, opts = {}) {
        if (!subFiles.has(fileName)) {
          if (!opts.create) {
            const err = new Error(`File not found: ${fileName}`);
            err.name = "NotFoundError";
            throw err;
          }
          subFiles.set(fileName, new Uint8Array(0));
        }
        return {
          kind: "file",
          name: fileName,
          async getFile() {
            const buf = subFiles.get(fileName) || new Uint8Array(0);
            return {
              async arrayBuffer() {
                return buf.slice().buffer;
              },
            };
          },
          async createWritable() {
            let pending = new Uint8Array(0);
            return {
              async write(data) {
                pending = toUint8Array(data).slice();
              },
              async close() {
                subFiles.set(fileName, pending);
              },
              async abort() {
                pending = null;
              },
            };
          },
        };
      },
      _files: subFiles,
      _dirs: subDirs,
    };
  }

  const root = makeDir("root");
  root._allDirs = dirs;
  root._allFiles = files;
  root._memRootId = memRootId;
  return root;
}

const REGION_LOCK_QUEUES = new Map();
const DEFAULT_LOCK_TIMEOUT_MS = 15000;

function createLockTimeoutError(ms, label) {
  const err = new Error(`OPFS region lock timed out after ${ms}ms (${label})`);
  err.code = "OPFS_LOCK_TIMEOUT";
  err.isTimeout = true;
  return err;
}

/**
 * Runs `promiseFactory(lockCtrl)` with a timeout that ONLY fires BEFORE
 * `lockCtrl.enterCommitPhase()` is called (i.e. before `writable.close()` starts).
 * Once `enterCommitPhase()` succeeds, the timeout timer is disarmed so the
 * Web Lock and in-process region queue remain held until `close()` settles,
 * preventing a late-completing close from rolling back a newer durable revision.
 */
function runWithPreCommitTimeout(promiseFactory, timeoutMs, label) {
  const ms = Number.isFinite(timeoutMs) && timeoutMs > 0 ? timeoutMs : DEFAULT_LOCK_TIMEOUT_MS;
  const controller =
    typeof AbortController === "function"
      ? new AbortController()
      : {
          signal: { aborted: false, reason: null, addEventListener() {}, removeEventListener() {} },
          abort(r) {
            this.signal.aborted = true;
            this.signal.reason = r;
          },
        };
  let timer = null;
  let committed = false;
  let settled = false;

  const cancelTimer = () => {
    if (timer !== null) {
      clearTimeout(timer);
      timer = null;
    }
  };

  const timeoutPromise = new Promise((_, reject) => {
    timer = setTimeout(() => {
      timer = null;
      if (committed || settled) return;
      const err = createLockTimeoutError(ms, label);
      controller.abort(err);
      reject(err);
    }, ms);
  });

  const lockCtrl = {
    signal: controller.signal,
    enterCommitPhase() {
      if (controller.signal.aborted) return false;
      committed = true;
      cancelTimer();
      return true;
    },
    get inCommitPhase() {
      return committed;
    },
  };

  let workPromise;
  try {
    workPromise = Promise.resolve().then(() => promiseFactory(lockCtrl));
  } catch (err) {
    settled = true;
    cancelTimer();
    return Promise.reject(err);
  }

  return Promise.race([workPromise, timeoutPromise]).finally(() => {
    settled = true;
    cancelTimer();
  });
}

export class OpfsRegionStore {
  constructor(worldId, regionsDir, opts = {}) {
    this.worldId = String(worldId);
    this.regionsDir = regionsDir;
    const isLegacyRootArg = opts && !("lockScope" in opts) && !("lockTimeoutMs" in opts) && !("useWebLocks" in opts);
    const memId = isLegacyRootArg ? opts._memRootId : opts.memRootId;
    this._lockScope = memId ? `mem:${memId}` : "opfs";
    this._useWebLocks =
      !memId &&
      (isLegacyRootArg ? true : opts.useWebLocks !== false) &&
      typeof navigator !== "undefined" &&
      Boolean(navigator.locks && typeof navigator.locks.request === "function");
    this._lockTimeoutMs =
      !isLegacyRootArg && Number.isFinite(opts.lockTimeoutMs) && opts.lockTimeoutMs > 0
        ? opts.lockTimeoutMs
        : DEFAULT_LOCK_TIMEOUT_MS;
    this._durableRevisions = new Map();
    this._quarantined = [];
  }

  static async open(worldId, opts = {}) {
    if (!worldId || typeof worldId !== "string") {
      throw new Error("worldId must be a non-empty string.");
    }
    const explicitRoot = opts.rootHandle || opts.root || null;
    let root = explicitRoot;
    if (!root) {
      if (!isOpfsAvailable()) {
        throw new Error("OPFS authoritative storage is unavailable in this environment.");
      }
      root = await navigator.storage.getDirectory();
    }
    const appDir = await root.getDirectoryHandle("selunecraft-v3", { create: true });
    const worldDir = await appDir.getDirectoryHandle(worldId, { create: true });
    const regionsDir = await worldDir.getDirectoryHandle("regions", { create: true });
    return new OpfsRegionStore(worldId, regionsDir, {
      memRootId: explicitRoot?._memRootId || null,
      lockTimeoutMs: opts.lockTimeoutMs,
      useWebLocks: opts.useWebLocks,
    });
  }

  _regionKey(rx, rz) {
    return `${this._lockScope}:${this.worldId}:${rx | 0}:${rz | 0}`;
  }

  _withRegionLock(rx, rz, fn) {
    const key = this._regionKey(rx, rz);
    const timeoutMs =
      Number.isFinite(this._lockTimeoutMs) && this._lockTimeoutMs > 0
        ? this._lockTimeoutMs
        : DEFAULT_LOCK_TIMEOUT_MS;
    let waitAborted = false;
    let waitAbortErr = null;
    let waitTimer = null;

    const prev = REGION_LOCK_QUEUES.get(key) || Promise.resolve();
    const queueWaitPromise = new Promise((resolve, reject) => {
      waitTimer = setTimeout(() => {
        waitTimer = null;
        waitAborted = true;
        waitAbortErr = createLockTimeoutError(timeoutMs, `${key}:queue-wait`);
        reject(waitAbortErr);
      }, timeoutMs);
      const onPrevSettled = () => {
        if (waitTimer !== null) {
          clearTimeout(waitTimer);
          waitTimer = null;
        }
        if (!waitAborted) resolve();
      };
      prev.then(onPrevSettled, onPrevSettled);
    });

    const execLocked = () => {
      if (waitAborted) {
        return Promise.reject(
          waitAbortErr || createLockTimeoutError(timeoutMs, `${key}:queue-wait`),
        );
      }
      if (this._useWebLocks) {
        return runWithPreCommitTimeout(
          (outerCtrl) =>
            navigator.locks.request(key, () => {
              if (outerCtrl.signal.aborted) {
                throw outerCtrl.signal.reason || createLockTimeoutError(timeoutMs, key);
              }
              // Web Lock acquired: disarm acquisition timeout so inner pre-commit
              // barrier holds the lock until any in-flight writable.close() settles.
              outerCtrl.enterCommitPhase();
              return runWithPreCommitTimeout((innerCtrl) => fn(innerCtrl), timeoutMs, key);
            }),
          timeoutMs,
          key,
        );
      }
      return runWithPreCommitTimeout((lockCtrl) => fn(lockCtrl), timeoutMs, key);
    };

    const chainTail = prev.then(
      () => (waitAborted ? undefined : execLocked()),
      () => (waitAborted ? undefined : execLocked()),
    );
    const settled = chainTail.then(
      () => { if (REGION_LOCK_QUEUES.get(key) === settled) REGION_LOCK_QUEUES.delete(key); },
      () => { if (REGION_LOCK_QUEUES.get(key) === settled) REGION_LOCK_QUEUES.delete(key); },
    );
    REGION_LOCK_QUEUES.set(key, settled);

    return queueWaitPromise.then(() => chainTail);
  }

  async _readRegionFile(rx, rz) {
    const fileName = regionFileName(rx, rz);
    try {
      const fh = await this.regionsDir.getFileHandle(fileName, { create: false });
      const file = await fh.getFile();
      const ab = await file.arrayBuffer();
      if (ab.byteLength === 0) {
        return { ok: true, exists: false, rx, rz, chunks: new Map(), quarantined: [] };
      }
      const decoded = decodeRegion(new Uint8Array(ab), rx, rz);
      return { ...decoded, exists: true };
    } catch (err) {
      if (err && (err.name === "NotFoundError" || err.code === 8)) {
        return { ok: true, exists: false, rx, rz, chunks: new Map(), quarantined: [] };
      }
      return { ok: false, exists: false, rx, rz, chunks: new Map(), quarantined: [], error: String(err?.message || err) };
    }
  }

  async _writeRegionFile(rx, rz, chunksMap, quarantined, lockCtrl = null) {
    const signal = lockCtrl && "signal" in lockCtrl ? lockCtrl.signal : lockCtrl;
    const enterCommitPhase =
      lockCtrl && typeof lockCtrl.enterCommitPhase === "function"
        ? () => lockCtrl.enterCommitPhase()
        : () => !(signal && signal.aborted);
    const checkAborted = () => {
      if (signal?.aborted) {
        throw signal.reason || new Error(`OPFS region write aborted (${rx},${rz})`);
      }
    };
    checkAborted();
    const fileName = regionFileName(rx, rz);
    const encoded = encodeRegion(rx, rz, chunksMap, quarantined);
    const fh = await this.regionsDir.getFileHandle(fileName, { create: true });
    checkAborted();
    const writable = await fh.createWritable();
    let closeStarted = false;
    const onAbort = () => {
      if (!closeStarted && typeof writable.abort === "function") {
        writable.abort().catch(() => {});
      }
    };
    if (signal && typeof signal.addEventListener === "function") {
      signal.addEventListener("abort", onAbort, { once: true });
    }
    try {
      checkAborted();
      await writable.write(encoded);
      // Enter commit phase BEFORE calling writable.close():
      // - If already timed out, abort and never invoke close().
      // - Otherwise disarm timeout so the lock stays held until close() settles!
      if (!enterCommitPhase()) {
        throw signal?.reason || new Error(`OPFS region write aborted before close (${rx},${rz})`);
      }
      closeStarted = true;
      await writable.close();
    } catch (err) {
      if (!closeStarted && typeof writable.abort === "function") {
        await writable.abort().catch(() => {});
      }
      throw err;
    } finally {
      if (signal && typeof signal.removeEventListener === "function") {
        signal.removeEventListener("abort", onAbort);
      }
    }
  }

  durableRevision(cx, cz) {
    return this._durableRevisions.get(chunkCoordKey(cx, cz)) ?? 0n;
  }

  getQuarantined() {
    return this._quarantined.slice();
  }

  _recordQuarantined(list) {
    for (const q of list) {
      const exists = this._quarantined.some(
        (item) => item.cx === q.cx && item.cz === q.cz && item.revision === q.revision && item.reason === q.reason,
      );
      if (!exists) this._quarantined.push(q);
    }
  }

  async loadRegion(rx, rz) {
    const regionX = assertInt32(rx, "rx");
    const regionZ = assertInt32(rz, "rz");
    try {
      return await this._withRegionLock(regionX, regionZ, async () => {
        const res = await this._readRegionFile(regionX, regionZ);
        if (!res.ok) return res;
        for (const [k, entry] of res.chunks.entries()) {
          const known = this._durableRevisions.get(k) ?? 0n;
          if (entry.revision > known) this._durableRevisions.set(k, entry.revision);
        }
        if (res.quarantined.length > 0) this._recordQuarantined(res.quarantined);
        return res;
      });
    } catch (err) {
      const isTimeout = Boolean(err?.isTimeout || err?.code === "OPFS_LOCK_TIMEOUT");
      return {
        ok: false,
        exists: false,
        rx: regionX,
        rz: regionZ,
        chunks: new Map(),
        quarantined: [],
        reason: isTimeout ? "timeout" : "error",
        error: String(err?.message || err),
      };
    }
  }

  async readChunk(cx, cz) {
    const x = assertInt32(cx, "cx");
    const z = assertInt32(cz, "cz");
    const [rx, rz] = regionOf(x, z);
    try {
      return await this._withRegionLock(rx, rz, async () => {
        const res = await this._readRegionFile(rx, rz);
        if (!res.ok) {
          return { ok: false, found: false, cx: x, cz: z, revision: 0n, bytes: null, quarantined: null, reason: "read_error", error: res.error };
        }
        if (res.quarantined.length > 0) this._recordQuarantined(res.quarantined);
        const key = chunkCoordKey(x, z);
        const entry = res.chunks.get(key);
        if (entry) {
          const known = this._durableRevisions.get(key) ?? 0n;
          if (entry.revision > known) this._durableRevisions.set(key, entry.revision);
          return { ok: true, found: true, cx: x, cz: z, revision: entry.revision, bytes: entry.bytes, quarantined: null };
        }
        const damaged = res.quarantined.find((q) => q.cx === x && q.cz === z) || null;
        return { ok: true, found: false, cx: x, cz: z, revision: 0n, bytes: null, quarantined: damaged };
      });
    } catch (err) {
      const isTimeout = Boolean(err?.isTimeout || err?.code === "OPFS_LOCK_TIMEOUT");
      return {
        ok: false,
        found: false,
        cx: x,
        cz: z,
        revision: 0n,
        bytes: null,
        quarantined: null,
        reason: isTimeout ? "timeout" : "error",
        error: String(err?.message || err),
      };
    }
  }

  async writeChunk(cx, cz, revision, bytes) {
    const x = assertInt32(cx, "cx");
    const z = assertInt32(cz, "cz");
    const rev = toBigRevision(revision);
    const payload = toUint8Array(bytes).slice();
    const [rx, rz] = regionOf(x, z);
    const key = chunkCoordKey(x, z);

    const toFailedResult = (err) => {
      const isTimeout = Boolean(err?.isTimeout || err?.code === "OPFS_LOCK_TIMEOUT");
      return {
        status: "failed",
        reason: isTimeout ? "timeout" : "error",
        durableRevision: this.durableRevision(x, z),
        error: String(err?.message || err),
      };
    };

    try {
      return await this._withRegionLock(rx, rz, async (lockCtrl) => {
        const signal = lockCtrl?.signal || null;
        try {
          if (signal?.aborted) {
            throw signal.reason || new Error("OPFS region write aborted before read");
          }
          const res = await this._readRegionFile(rx, rz);
          if (signal?.aborted) {
            throw signal.reason || new Error("OPFS region write aborted after read");
          }
          if (!res.ok) {
            return { status: "failed", reason: "read_error", durableRevision: this.durableRevision(x, z), error: res.error };
          }
          if (res.quarantined.length > 0) this._recordQuarantined(res.quarantined);

          const existing = res.chunks.get(key) || null;
          const durableRev = existing ? existing.revision : (this._durableRevisions.get(key) ?? 0n);

          if (rev < durableRev) {
            return { status: "rejected_stale", durableRevision: durableRev };
          }
          if (existing && rev === durableRev) {
            if (bytesEqual(existing.bytes, payload)) {
              if (!signal?.aborted) this._durableRevisions.set(key, durableRev);
              return { status: "durable", durableRevision: durableRev, unchanged: true };
            }
            return { status: "rejected_conflict", durableRevision: durableRev };
          }

          res.chunks.set(key, { cx: x, cz: z, revision: rev, bytes: payload });
          const keptQuarantined = res.quarantined.filter((q) => !(q.cx === x && q.cz === z));
          await this._writeRegionFile(rx, rz, res.chunks, keptQuarantined, lockCtrl);
          this._durableRevisions.set(key, rev);
          return { status: "durable", durableRevision: rev, unchanged: false };
        } catch (err) {
          return toFailedResult(err);
        }
      });
    } catch (err) {
      return toFailedResult(err);
    }
  }
}
