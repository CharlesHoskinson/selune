// OPFS Dual-Slot A/B Authenticated WAL + Exclusive Web Locks + Explicit EphemeralSessionMode
// (WASM-SIGN-024, 025, 026, 027, 036, 045, 046, 049).
//
// Invariants enforced:
// - Exclusive navigator.locks ("selune-vault:" + vaultId) held across read, validate,
//   inactive-slot write, truncate, flush(), and syncHandle.close() with bounded timeout.
// - Separate non-extractable HMAC-SHA-256 journal MAC key (NOT unkeyed CRC or plain SHA-256).
// - Dual fixed slots wal_slot_a.bin and wal_slot_b.bin: writes ONLY to inactive slot;
//   never relies on rename or an active-pointer file.
// - Supports both synchronous and Promise-returning FileSystemSyncAccessHandle.flush().
// - Non-wrapping u64 generation & attemptCounter; predecessor digest chain; rejects
//   divergent equal generations, regression, wrap, corrupt MAC, or missing journal key.
// - Preserves unresolved Reserved attempts as consumed & fenced (never re-signed).
// - EphemeralSessionMode touches zero OPFS/IndexedDB APIs and never silently substitutes for persistent mode.

import {
  CustodyMode,
  ErrorCode,
  NON_UPGRADABLE_BOUNDARIES,
  SigningError,
  WAL_FORMAT_VERSION,
  bytesToHex,
  constantTimeEqual,
  hexToBytes,
} from "./types.mjs";
import { sha256 } from "./framing.mjs";

const TEXT_ENCODER = new TextEncoder();
const TEXT_DECODER = new TextDecoder();
const WAL_MAGIC = new Uint8Array([0x53, 0x4c, 0x4e, 0x57, 0x41, 0x4c, 0x30, 0x31]); // "SLNWAL01"
const MAX_U64 = 0xffffffffffffffffn;
const MAX_WAL_RECORD_BYTES = 16384;
export const DEFAULT_MAX_REPLAY_FENCE_IDS = 256;

export const WAL_SLOT_FILES = Object.freeze({
  A: "wal_slot_a.bin",
  B: "wal_slot_b.bin",
});

export const WalRecordState = Object.freeze({
  InactiveEnrollment: "InactiveEnrollment",
  Active: "Active",
  Reserved: "Reserved",
  Completed: "Completed",
  Revoked: "Revoked",
});

const JOURNAL_KEY_DB_NAME = "selune-wasm-signer-journal-keys-v1";
const JOURNAL_KEY_STORE = "hmac_keys";

function openIndexedDb(idbFactory, dbName, storeName) {
  return new Promise((resolve, reject) => {
    const req = idbFactory.open(dbName, 1);
    req.onupgradeneeded = () => {
      const db = req.result;
      if (!db.objectStoreNames.contains(storeName)) {
        db.createObjectStore(storeName);
      }
    };
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(new SigningError(ErrorCode.ERR_STORAGE_FAILURE, "IndexedDB open failed"));
  });
}

function idbGet(db, storeName, key) {
  return new Promise((resolve, reject) => {
    const tx = db.transaction(storeName, "readonly");
    const req = tx.objectStore(storeName).get(key);
    req.onsuccess = () => resolve(req.result ?? null);
    req.onerror = () => reject(new SigningError(ErrorCode.ERR_STORAGE_FAILURE, "IndexedDB get failed"));
  });
}

function idbPut(db, storeName, key, value) {
  return new Promise((resolve, reject) => {
    const tx = db.transaction(storeName, "readwrite");
    tx.objectStore(storeName).put(value, key);
    tx.oncomplete = () => resolve(true);
    tx.onerror = () => reject(new SigningError(ErrorCode.ERR_STORAGE_FAILURE, "IndexedDB put failed"));
    tx.onabort = () => reject(new SigningError(ErrorCode.ERR_STORAGE_FAILURE, "IndexedDB put aborted"));
  });
}

function idbDelete(db, storeName, key) {
  return new Promise((resolve, reject) => {
    const tx = db.transaction(storeName, "readwrite");
    tx.objectStore(storeName).delete(key);
    tx.oncomplete = () => resolve(true);
    tx.onerror = () => reject(new SigningError(ErrorCode.ERR_STORAGE_FAILURE, "IndexedDB delete failed"));
  });
}

export async function generateJournalMacKey(cryptoObj = globalThis.crypto) {
  const key = await cryptoObj.subtle.generateKey(
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign", "verify"]
  );
  if (key.extractable !== false) {
    throw new SigningError(ErrorCode.ERR_WAL_MISSING_KEY, "Journal HMAC key must be non-extractable");
  }
  return key;
}

export class IndexedDbJournalKeyStore {
  constructor(idbFactory = globalThis.indexedDB, cryptoObj = globalThis.crypto) {
    this._idb = idbFactory;
    this._crypto = cryptoObj;
  }

  async getKey(vaultId) {
    if (!this._idb) {
      throw new SigningError(ErrorCode.ERR_STORAGE_FAILURE, "IndexedDB unavailable for journal MAC key store");
    }
    const db = await openIndexedDb(this._idb, JOURNAL_KEY_DB_NAME, JOURNAL_KEY_STORE);
    try {
      const key = await idbGet(db, JOURNAL_KEY_STORE, `journal-mac:${vaultId}`);
      if (!key) return null;
      if (key.extractable !== false) {
        throw new SigningError(ErrorCode.ERR_WAL_MISSING_KEY, "Stored journal HMAC key is unexpectedly extractable");
      }
      return key;
    } finally {
      db.close();
    }
  }

  async provisionKey(vaultId) {
    const existing = await this.getKey(vaultId);
    if (existing) return existing;
    const key = await generateJournalMacKey(this._crypto);
    const db = await openIndexedDb(this._idb, JOURNAL_KEY_DB_NAME, JOURNAL_KEY_STORE);
    try {
      await idbPut(db, JOURNAL_KEY_STORE, `journal-mac:${vaultId}`, key);
      return key;
    } finally {
      db.close();
    }
  }

  async deleteKey(vaultId) {
    const db = await openIndexedDb(this._idb, JOURNAL_KEY_DB_NAME, JOURNAL_KEY_STORE);
    try {
      await idbDelete(db, JOURNAL_KEY_STORE, `journal-mac:${vaultId}`);
    } finally {
      db.close();
    }
  }
}

export class InMemoryJournalKeyStore {
  constructor(cryptoObj = globalThis.crypto) {
    this._crypto = cryptoObj;
    this._keys = new Map();
  }

  async getKey(vaultId) {
    return this._keys.get(vaultId) ?? null;
  }

  async provisionKey(vaultId) {
    if (this._keys.has(vaultId)) return this._keys.get(vaultId);
    const key = await generateJournalMacKey(this._crypto);
    this._keys.set(vaultId, key);
    return key;
  }

  async deleteKey(vaultId) {
    this._keys.delete(vaultId);
  }
}

function parseU64(value, label) {
  let bi;
  if (typeof value === "bigint") {
    bi = value;
  } else if (typeof value === "string" && /^\d+$/.test(value)) {
    bi = BigInt(value);
  } else if (typeof value === "number" && Number.isSafeInteger(value) && value >= 0) {
    bi = BigInt(value);
  } else {
    throw new SigningError(ErrorCode.ERR_WAL_CORRUPT, `Invalid u64 for ${label}`);
  }
  if (bi < 0n || bi > MAX_U64) {
    throw new SigningError(ErrorCode.ERR_WAL_COUNTER_WRAP, `${label} out of u64 bounds`);
  }
  return bi;
}

function nextU64(current, label) {
  if (current >= MAX_U64) {
    throw new SigningError(ErrorCode.ERR_WAL_COUNTER_WRAP, `Non-wrapping u64 ${label} overflow`);
  }
  return current + 1n;
}

function canonicalRecordPayload(rec) {
  return {
    formatVersion: WAL_FORMAT_VERSION,
    vaultId: String(rec.vaultId),
    keyId: String(rec.keyId),
    epoch: Number(rec.epoch),
    generation: parseU64(rec.generation, "generation").toString(),
    attemptCounter: parseU64(rec.attemptCounter, "attemptCounter").toString(),
    completedAttemptCounter:
      rec.completedAttemptCounter === null || rec.completedAttemptCounter === undefined
        ? null
        : parseU64(rec.completedAttemptCounter, "completedAttemptCounter").toString(),
    prevRecordDigest: String(rec.prevRecordDigest ?? "0".repeat(64)),
    requestId: rec.requestId ?? null,
    inputDigest: rec.inputDigest ?? null,
    state: String(rec.state),
    keyBindingDigest: String(rec.keyBindingDigest ?? "0".repeat(64)),
    replayFenceIds: Array.isArray(rec.replayFenceIds) ? [...rec.replayFenceIds] : [],
  };
}

// Binary framing:
// [0..8)   WAL_MAGIC ("SLNWAL01")
// [8..12)  u32be formatVersion (1)
// [12..16) u32be bodyLen
// [16..16+bodyLen) UTF-8 canonical JSON body
// [16+bodyLen..20+bodyLen) u32be footerLen (== 16 + bodyLen, commits exact frame length)
// [20+bodyLen..52+bodyLen) 32-byte HMAC-SHA-256 over [0..20+bodyLen)
export async function encodeAuthenticatedWalRecord(record, macKey, cryptoObj = globalThis.crypto) {
  if (!macKey) {
    throw new SigningError(ErrorCode.ERR_WAL_MISSING_KEY, "Missing journal HMAC-SHA-256 key");
  }
  const canonical = canonicalRecordPayload(record);
  const bodyBytes = TEXT_ENCODER.encode(JSON.stringify(canonical));
  const prefixAndFooterLen = 16 + bodyBytes.byteLength + 4;
  const totalLen = prefixAndFooterLen + 32;
  if (totalLen > MAX_WAL_RECORD_BYTES) {
    throw new SigningError(ErrorCode.ERR_STORAGE_FAILURE, `WAL record exceeds ${MAX_WAL_RECORD_BYTES} byte bound`);
  }

  const frame = new Uint8Array(totalLen);
  const dv = new DataView(frame.buffer);
  frame.set(WAL_MAGIC, 0);
  dv.setUint32(8, WAL_FORMAT_VERSION, false);
  dv.setUint32(12, bodyBytes.byteLength, false);
  frame.set(bodyBytes, 16);
  dv.setUint32(16 + bodyBytes.byteLength, 16 + bodyBytes.byteLength, false);

  const authSpan = frame.subarray(0, prefixAndFooterLen);
  const macBuf = await cryptoObj.subtle.sign("HMAC", macKey, authSpan);
  const macBytes = new Uint8Array(macBuf);
  if (macBytes.byteLength !== 32) {
    throw new SigningError(ErrorCode.ERR_STORAGE_FAILURE, "Unexpected HMAC-SHA-256 tag length");
  }
  frame.set(macBytes, prefixAndFooterLen);

  const recordDigest = bytesToHex(await sha256(frame, cryptoObj));
  return {
    frame,
    recordDigest,
    record: {
      ...canonical,
      generation: BigInt(canonical.generation),
      attemptCounter: BigInt(canonical.attemptCounter),
      completedAttemptCounter:
        canonical.completedAttemptCounter === null ? null : BigInt(canonical.completedAttemptCounter),
      macTag: bytesToHex(macBytes),
      recordDigest,
    },
  };
}

export async function decodeAndVerifyWalRecord(rawBytes, macKey, cryptoObj = globalThis.crypto) {
  if (!macKey) {
    throw new SigningError(ErrorCode.ERR_WAL_MISSING_KEY, "Missing journal HMAC-SHA-256 key");
  }
  if (!(rawBytes instanceof Uint8Array) || rawBytes.byteLength === 0) {
    return { status: "empty", record: null, reason: "empty_slot" };
  }
  if (rawBytes.byteLength < 52 || rawBytes.byteLength > MAX_WAL_RECORD_BYTES) {
    return { status: "invalid", record: null, reason: "truncated_or_oversized_frame" };
  }
  if (!constantTimeEqual(rawBytes.subarray(0, 8), WAL_MAGIC)) {
    return { status: "invalid", record: null, reason: "bad_magic" };
  }
  const dv = new DataView(rawBytes.buffer, rawBytes.byteOffset, rawBytes.byteLength);
  const version = dv.getUint32(8, false);
  if (version !== WAL_FORMAT_VERSION) {
    return { status: "invalid", record: null, reason: `unsupported_version_${version}` };
  }
  const bodyLen = dv.getUint32(12, false);
  const expectedTotal = 16 + bodyLen + 4 + 32;
  if (rawBytes.byteLength !== expectedTotal) {
    return { status: "invalid", record: null, reason: "length_mismatch_torn_write" };
  }
  const footerCommitLen = dv.getUint32(16 + bodyLen, false);
  if (footerCommitLen !== 16 + bodyLen) {
    return { status: "invalid", record: null, reason: "commit_footer_mismatch" };
  }

  const authSpan = rawBytes.subarray(0, 16 + bodyLen + 4);
  const storedMac = rawBytes.subarray(16 + bodyLen + 4, expectedTotal);
  const recomputedMac = new Uint8Array(await cryptoObj.subtle.sign("HMAC", macKey, authSpan));
  if (!constantTimeEqual(storedMac, recomputedMac)) {
    return { status: "corrupt_mac", record: null, reason: "hmac_verification_failed" };
  }

  let parsed;
  try {
    parsed = JSON.parse(TEXT_DECODER.decode(rawBytes.subarray(16, 16 + bodyLen)));
  } catch {
    return { status: "invalid", record: null, reason: "json_decode_failed" };
  }

  if (parsed.formatVersion !== WAL_FORMAT_VERSION || !Object.values(WalRecordState).includes(parsed.state)) {
    return { status: "invalid", record: null, reason: "invalid_schema_or_state" };
  }

  let generation;
  let attemptCounter;
  let completedAttemptCounter;
  try {
    generation = parseU64(parsed.generation, "generation");
    attemptCounter = parseU64(parsed.attemptCounter, "attemptCounter");
    completedAttemptCounter =
      parsed.completedAttemptCounter === null || parsed.completedAttemptCounter === undefined
        ? null
        : parseU64(parsed.completedAttemptCounter, "completedAttemptCounter");
  } catch (err) {
    return { status: "invalid", record: null, reason: err.code };
  }

  const recordDigest = bytesToHex(await sha256(rawBytes, cryptoObj));
  return {
    status: "valid",
    reason: null,
    record: {
      ...parsed,
      generation,
      attemptCounter,
      completedAttemptCounter,
      macTag: bytesToHex(storedMac),
      recordDigest,
    },
  };
}

// Browser OPFS SyncAccessHandle backend (Dedicated Worker)
export class OpfsSyncSlotBackend {
  constructor(vaultId, storageManager = globalThis.navigator?.storage) {
    this.vaultId = vaultId;
    this._storage = storageManager;
  }

  async _openDir() {
    if (!this._storage || typeof this._storage.getDirectory !== "function") {
      throw new SigningError(ErrorCode.ERR_STORAGE_FAILURE, "OPFS navigator.storage.getDirectory() unavailable");
    }
    const root = await this._storage.getDirectory();
    const base = await root.getDirectoryHandle("selune-wasm-signer-wal", { create: true });
    return base.getDirectoryHandle(`vault-${this.vaultId}`, { create: true });
  }

  async readSlot(slotName) {
    const dir = await this._openDir();
    const fh = await dir.getFileHandle(WAL_SLOT_FILES[slotName], { create: true });
    if (typeof fh.createSyncAccessHandle !== "function") {
      throw new SigningError(ErrorCode.ERR_STORAGE_FAILURE, "OPFS FileSystemSyncAccessHandle unavailable");
    }
    const handle = await fh.createSyncAccessHandle();
    try {
      const size = Number(await handle.getSize());
      if (size === 0) return new Uint8Array(0);
      const buf = new Uint8Array(size);
      const readCount = Number(await handle.read(buf, { at: 0 }));
      if (readCount !== size) {
        throw new SigningError(ErrorCode.ERR_STORAGE_FAILURE, `Short OPFS read: expected ${size}, got ${readCount}`);
      }
      return buf;
    } finally {
      await handle.close();
    }
  }

  async writeSlotAtomicFlush(slotName, bytes) {
    const dir = await this._openDir();
    const fh = await dir.getFileHandle(WAL_SLOT_FILES[slotName], { create: true });
    if (typeof fh.createSyncAccessHandle !== "function") {
      throw new SigningError(ErrorCode.ERR_STORAGE_FAILURE, "OPFS FileSystemSyncAccessHandle unavailable");
    }
    const handle = await fh.createSyncAccessHandle();
    try {
      await handle.truncate(0);
      const written = Number(await handle.write(bytes, { at: 0 }));
      if (written !== bytes.byteLength) {
        throw new SigningError(
          ErrorCode.ERR_STORAGE_FAILURE,
          `Short OPFS write on slot ${slotName}: wrote ${written} of ${bytes.byteLength}`
        );
      }
      await handle.truncate(bytes.byteLength);
      // Support both synchronous and Promise-returning flush()
      const flushRes = handle.flush();
      if (flushRes && typeof flushRes.then === "function") {
        await flushRes;
      }
    } finally {
      await handle.close();
    }
  }
}

// In-memory dual-slot backend + lock manager for deterministic Node conformance & fault injection
export class InMemorySlotBackend {
  constructor() {
    this.slots = { A: new Uint8Array(0), B: new Uint8Array(0) };
    this.failNextFlush = false;
    this.flushCount = 0;
  }

  async readSlot(slotName) {
    return new Uint8Array(this.slots[slotName]);
  }

  async writeSlotAtomicFlush(slotName, bytes) {
    if (this.failNextFlush) {
      this.failNextFlush = false;
      // Leave truncated/torn inactive slot to simulate flush failure
      this.slots[slotName] = new Uint8Array(bytes.subarray(0, Math.min(20, bytes.byteLength)));
      throw new SigningError(ErrorCode.ERR_STORAGE_FAILURE, "Injected OPFS flush failure");
    }
    this.slots[slotName] = new Uint8Array(bytes);
    this.flushCount += 1;
  }

  injectRawSlot(slotName, bytes) {
    this.slots[slotName] = new Uint8Array(bytes);
  }
}

export class InMemoryExclusiveLockManager {
  constructor() {
    this._chains = new Map();
    this.activeHolders = new Map();
    this.maxConcurrentObserved = 0;
  }

  async request(name, options, callback) {
    if (options?.mode !== "exclusive") {
      throw new SigningError(ErrorCode.ERR_STORAGE_LOCK_FAILED, "Vault lock requires mode='exclusive'");
    }
    const signal = options?.signal;
    const prev = this._chains.get(name) ?? Promise.resolve();
    let release;
    const next = new Promise((res) => {
      release = res;
    });
    this._chains.set(name, prev.then(() => next));

    // Wait for prior lock holder or abort signal
    if (signal) {
      if (signal.aborted) {
        release();
        throw new SigningError(ErrorCode.ERR_STORAGE_LOCK_FAILED, "Web Lock wait aborted before acquisition");
      }
      await new Promise((resolve, reject) => {
        const onAbort = () => {
          release();
          reject(new SigningError(ErrorCode.ERR_STORAGE_LOCK_FAILED, "Exclusive vault Web Lock acquisition timed out"));
        };
        signal.addEventListener("abort", onAbort, { once: true });
        prev.then(() => {
          signal.removeEventListener("abort", onAbort);
          resolve();
        });
      });
    } else {
      await prev;
    }

    const curCount = (this.activeHolders.get(name) ?? 0) + 1;
    this.activeHolders.set(name, curCount);
    if (curCount > this.maxConcurrentObserved) {
      this.maxConcurrentObserved = curCount;
    }

    try {
      return await callback({ name, mode: "exclusive" });
    } finally {
      this.activeHolders.set(name, (this.activeHolders.get(name) ?? 1) - 1);
      release();
    }
  }
}

export class OpfsDualSlotWal {
  constructor({
    vaultId,
    slotBackend,
    keyStore,
    locksManager = globalThis.navigator?.locks,
    cryptoObj = globalThis.crypto,
    lockTimeoutMs = 5000,
    maxReplayFenceIds = DEFAULT_MAX_REPLAY_FENCE_IDS,
  }) {
    if (typeof vaultId !== "string" || vaultId.length === 0 || !/^[A-Za-z0-9._-]{1,64}$/.test(vaultId)) {
      throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, "vaultId must be 1..64 safe identifier characters");
    }
    if (!Number.isSafeInteger(maxReplayFenceIds) || maxReplayFenceIds < 1 || maxReplayFenceIds > 384) {
      throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, "maxReplayFenceIds must be a safe integer in [1, 384]");
    }
    this.vaultId = vaultId;
    this.lockName = `selune-vault:${vaultId}`;
    this._slots = slotBackend;
    this._keyStore = keyStore;
    this._locks = locksManager;
    this._crypto = cryptoObj;
    this._lockTimeoutMs = lockTimeoutMs;
    this._maxReplayFenceIds = maxReplayFenceIds;
    this._trustedMinGeneration = 0n;
    this._trustedMinCounter = 0n;
    this._fenced = false;
  }

  get fenced() {
    return this._fenced;
  }

  async withExclusiveVaultLock(fn, timeoutMs = this._lockTimeoutMs) {
    if (!this._locks || typeof this._locks.request !== "function") {
      throw new SigningError(ErrorCode.ERR_STORAGE_LOCK_FAILED, "navigator.locks exclusive Web Locks API unavailable");
    }
    const controller = typeof AbortController !== "undefined" ? new AbortController() : null;
    let timer = null;
    if (controller && timeoutMs > 0) {
      timer = setTimeout(() => controller.abort(new Error("vault_lock_timeout")), timeoutMs);
    }
    try {
      const lockOpts = controller ? { mode: "exclusive", signal: controller.signal } : { mode: "exclusive" };
      return await this._locks.request(this.lockName, lockOpts, async () => {
        if (timer) {
          clearTimeout(timer);
          timer = null;
        }
        return await fn();
      });
    } catch (err) {
      if (err instanceof SigningError) throw err;
      throw new SigningError(
        ErrorCode.ERR_STORAGE_LOCK_FAILED,
        `Exclusive Web Lock '${this.lockName}' failed: ${String(err?.message ?? err)}`
      );
    } finally {
      if (timer) clearTimeout(timer);
    }
  }

  async _requireMacKey() {
    const key = await this._keyStore.getKey(this.vaultId);
    if (!key) {
      this._fenced = true;
      throw new SigningError(ErrorCode.ERR_WAL_MISSING_KEY, `Journal HMAC key missing for vault ${this.vaultId}`);
    }
    return key;
  }

  async initializeVault({ keyId, epoch = 1, keyBindingDigest, initialState = WalRecordState.Active }) {
    if (typeof keyBindingDigest !== "string" || !/^[0-9a-f]{64}$/.test(keyBindingDigest)) {
      throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "initializeVault requires a valid 64-hex SHA-256 keyBindingDigest");
    }
    return this.withExclusiveVaultLock(async () => {
      // Fail closed if either slot already contains data (refuse silent vault re-initialization).
      const existingA = await this._slots.readSlot("A");
      const existingB = await this._slots.readSlot("B");
      if (existingA.byteLength > 0 || existingB.byteLength > 0) {
        throw new SigningError(
          ErrorCode.ERR_WAL_CORRUPT,
          `Vault ${this.vaultId} already initialized (slot A=${existingA.byteLength}B, slot B=${existingB.byteLength}B); refusing overwrite`
        );
      }
      const macKey = await this._keyStore.provisionKey(this.vaultId);
      const encoded = await encodeAuthenticatedWalRecord(
        {
          vaultId: this.vaultId,
          keyId,
          epoch,
          generation: 1n,
          attemptCounter: 0n,
          completedAttemptCounter: null,
          prevRecordDigest: "0".repeat(64),
          requestId: null,
          inputDigest: null,
          state: initialState,
          keyBindingDigest,
          replayFenceIds: [],
        },
        macKey,
        this._crypto
      );
      await this._slots.writeSlotAtomicFlush("A", encoded.frame);
      this._trustedMinGeneration = 1n;
      this._trustedMinCounter = 0n;
      this._fenced = false;
      return { activeSlot: "A", record: encoded.record };
    });
  }

  async _recoverLocked(options = {}) {
    if (this._fenced && !options.allowReprobeForError) {
      throw new SigningError(ErrorCode.ERR_VAULT_FENCED, `Vault ${this.vaultId} is fenced after integrity violation`);
    }
    const macKey = await this._requireMacKey();
    const rawA = await this._slots.readSlot("A");
    const rawB = await this._slots.readSlot("B");

    const decA = await decodeAndVerifyWalRecord(rawA, macKey, this._crypto);
    const decB = await decodeAndVerifyWalRecord(rawB, macKey, this._crypto);

    const validA = decA.status === "valid" ? decA.record : null;
    const validB = decB.status === "valid" ? decB.record : null;

    if (validA && validA.vaultId !== this.vaultId) {
      this._fenced = true;
      throw new SigningError(ErrorCode.ERR_WAL_CORRUPT, "Slot A vaultId mismatch");
    }
    if (validB && validB.vaultId !== this.vaultId) {
      this._fenced = true;
      throw new SigningError(ErrorCode.ERR_WAL_CORRUPT, "Slot B vaultId mismatch");
    }

    if (!validA && !validB) {
      this._fenced = true;
      const reason =
        decA.status === "corrupt_mac" || decB.status === "corrupt_mac"
          ? "Authenticated journal MAC verification failed on slot(s)"
          : `No intact authenticated WAL slot found (A=${decA.status}:${decA.reason}, B=${decB.status}:${decB.reason})`;
      throw new SigningError(ErrorCode.ERR_WAL_CORRUPT, reason);
    }

    let activeSlot;
    let inactiveSlot;
    let latest;
    let recoveredFromTornInactiveSlot = false;

    if (validA && validB) {
      if (validA.generation === validB.generation) {
        if (validA.recordDigest !== validB.recordDigest) {
          this._fenced = true;
          throw new SigningError(
            ErrorCode.ERR_WAL_DIVERGENT,
            `Divergent equal-generation OPFS WAL slots at generation ${validA.generation}`
          );
        }
        activeSlot = "A";
        inactiveSlot = "B";
        latest = validA;
      } else {
        const newerIsA = validA.generation > validB.generation;
        const newer = newerIsA ? validA : validB;
        const older = newerIsA ? validB : validA;
        if (newer.generation !== older.generation + 1n) {
          this._fenced = true;
          throw new SigningError(
            ErrorCode.ERR_WAL_CORRUPT,
            `Non-contiguous WAL generations: older=${older.generation}, newer=${newer.generation}`
          );
        }
        if (newer.prevRecordDigest !== older.recordDigest) {
          this._fenced = true;
          throw new SigningError(ErrorCode.ERR_WAL_CORRUPT, "Broken WAL predecessor digest chain between slots A and B");
        }
        if (newer.attemptCounter < older.attemptCounter) {
          this._fenced = true;
          throw new SigningError(ErrorCode.ERR_WAL_REGRESSION, "WAL attemptCounter regressed across slots");
        }
        activeSlot = newerIsA ? "A" : "B";
        inactiveSlot = newerIsA ? "B" : "A";
        latest = newer;
      }
    } else {
      const onlyA = Boolean(validA);
      activeSlot = onlyA ? "A" : "B";
      inactiveSlot = onlyA ? "B" : "A";
      latest = onlyA ? validA : validB;
      const otherDec = onlyA ? decB : decA;
      if (otherDec.status === "corrupt_mac") {
        // Tampered MAC on inactive slot is treated as corruption unless strictly torn framing
        if (options.strictMacOnBothSlots !== false) {
          this._fenced = true;
          throw new SigningError(
            ErrorCode.ERR_WAL_CORRUPT,
            `Inactive slot ${inactiveSlot} failed HMAC authentication`
          );
        }
      }
      if (otherDec.status === "invalid") {
        recoveredFromTornInactiveSlot = true;
      }
    }

    const trustedMinGen = options.trustedMinGeneration ?? this._trustedMinGeneration;
    const trustedMinCtr = options.trustedMinCounter ?? this._trustedMinCounter;
    if (latest.generation < trustedMinGen || latest.attemptCounter < trustedMinCtr) {
      this._fenced = true;
      throw new SigningError(
        ErrorCode.ERR_WAL_REGRESSION,
        `WAL regression detected: gen=${latest.generation} (< ${trustedMinGen}) or counter=${latest.attemptCounter} (< ${trustedMinCtr})`
      );
    }

    this._trustedMinGeneration = latest.generation;
    this._trustedMinCounter = latest.attemptCounter;

    // Unresolved Reserved attempt stays permanently consumed & fenced
    const unresolvedReserved = latest.state === WalRecordState.Reserved;
    const replayFenceSet = new Set(latest.replayFenceIds ?? []);
    if (unresolvedReserved && latest.requestId) {
      replayFenceSet.add(latest.requestId);
    }

    return {
      activeSlot,
      inactiveSlot,
      latest,
      recoveredFromTornInactiveSlot,
      unresolvedReserved,
      unresolvedRequestId: unresolvedReserved ? latest.requestId : null,
      replayFenceIds: [...replayFenceSet],
      wholeStoreFreshness: NON_UPGRADABLE_BOUNDARIES.whole_store_freshness,
    };
  }

  async recover(options = {}) {
    return this.withExclusiveVaultLock(() => this._recoverLocked(options));
  }

  async _appendTransitionLocked(transformFn) {
    const state = await this._recoverLocked();
    const macKey = await this._requireMacKey();
    const nextGen = nextU64(state.latest.generation, "generation");
    const nextFields = await transformFn(state, nextGen);

    const encoded = await encodeAuthenticatedWalRecord(
      {
        vaultId: this.vaultId,
        keyId: nextFields.keyId ?? state.latest.keyId,
        epoch: nextFields.epoch ?? state.latest.epoch,
        generation: nextGen,
        attemptCounter: nextFields.attemptCounter ?? state.latest.attemptCounter,
        completedAttemptCounter: nextFields.completedAttemptCounter ?? null,
        prevRecordDigest: state.latest.recordDigest,
        requestId: nextFields.requestId ?? null,
        inputDigest: nextFields.inputDigest ?? null,
        state: nextFields.state,
        keyBindingDigest: nextFields.keyBindingDigest ?? state.latest.keyBindingDigest,
        replayFenceIds: nextFields.replayFenceIds ?? state.replayFenceIds,
      },
      macKey,
      this._crypto
    );

    // Write ONLY to the inactive slot; keep active slot untouched until flush completes!
    await this._slots.writeSlotAtomicFlush(state.inactiveSlot, encoded.frame);
    this._trustedMinGeneration = encoded.record.generation;
    this._trustedMinCounter = encoded.record.attemptCounter;
    return {
      writtenSlot: state.inactiveSlot,
      previousSlot: state.activeSlot,
      record: encoded.record,
    };
  }

  async reserveAttemptLocked({ requestId, inputDigest, keyId, epoch, keyBindingDigest }) {
    return this._appendTransitionLocked((state) => {
      if (state.latest.state === WalRecordState.Revoked) {
        throw new SigningError(ErrorCode.ERR_KEY_REVOKED, "Cannot reserve signing attempt on revoked key");
      }
      if (state.latest.state === WalRecordState.InactiveEnrollment) {
        throw new SigningError(ErrorCode.ERR_KEY_NOT_ACTIVE, "Cannot sign with inactive enrollment");
      }
      if (state.latest.keyId !== keyId || state.latest.epoch !== epoch) {
        throw new SigningError(ErrorCode.ERR_EPOCH_MISMATCH, "Vault keyId or epoch mismatch during reservation");
      }
      if (typeof keyBindingDigest !== "string" || !/^[0-9a-f]{64}$/.test(keyBindingDigest)) {
        throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "Mandatory 64-hex keyBindingDigest missing during reservation");
      }
      if (state.latest.keyBindingDigest !== keyBindingDigest) {
        throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "Vault keyBindingDigest mismatch during reservation");
      }
      if (state.replayFenceIds.includes(requestId)) {
        throw new SigningError(ErrorCode.ERR_REPLAY_DETECTED, `Request ${requestId} is fenced/already consumed in WAL`);
      }
      if (state.replayFenceIds.length >= this._maxReplayFenceIds) {
        throw new SigningError(
          ErrorCode.ERR_REPLAY_FENCE_FULL,
          `WAL replay fence reached strict capacity (${this._maxReplayFenceIds}); refusing silent eviction`,
          { requestId }
        );
      }

      const nextCounter = nextU64(state.latest.attemptCounter, "attemptCounter");
      const nextFences = [...state.replayFenceIds, requestId];
      return {
        state: WalRecordState.Reserved,
        attemptCounter: nextCounter,
        completedAttemptCounter: null,
        requestId,
        inputDigest,
        replayFenceIds: nextFences,
      };
    });
  }

  async commitCompletedLocked({ requestId, inputDigest, reservedAttemptCounter, cleanupReceipt }) {
    if (!cleanupReceipt || cleanupReceipt.preFallbackSecretOr !== 0 || cleanupReceipt.fullMemoryOr !== 0) {
      throw new SigningError(
        ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
        "Refusing to commit Completed WAL record without verified zero-readback CleanupReceipt"
      );
    }
    return this._appendTransitionLocked((state) => {
      if (state.latest.state !== WalRecordState.Reserved || state.latest.requestId !== requestId) {
        throw new SigningError(
          ErrorCode.ERR_WAL_CORRUPT,
          `Cannot commit Completed record: latest WAL state is ${state.latest.state} for ${String(state.latest.requestId)}`
        );
      }
      if (state.latest.inputDigest !== inputDigest) {
        throw new SigningError(
          ErrorCode.ERR_WAL_CORRUPT,
          `Completed WAL inputDigest mismatch: reserved=${String(state.latest.inputDigest)}, commit=${String(inputDigest)}`
        );
      }
      const parsedCompletedCtr = parseU64(reservedAttemptCounter, "reservedAttemptCounter");
      if (parsedCompletedCtr !== state.latest.attemptCounter) {
        throw new SigningError(
          ErrorCode.ERR_WAL_CORRUPT,
          `Completed WAL attemptCounter mismatch: reserved=${state.latest.attemptCounter}, commit=${parsedCompletedCtr}`
        );
      }
      return {
        state: WalRecordState.Completed,
        attemptCounter: state.latest.attemptCounter,
        completedAttemptCounter: parsedCompletedCtr,
        requestId,
        inputDigest,
        replayFenceIds: state.replayFenceIds,
      };
    });
  }

  async activateEnrollment({ keyId, epoch, keyBindingDigest }) {
    return this.withExclusiveVaultLock(() =>
      this._appendTransitionLocked((state) => {
        if (state.latest.state !== WalRecordState.InactiveEnrollment) {
          throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, `Expected InactiveEnrollment, got ${state.latest.state}`);
        }
        if (state.latest.keyId !== keyId || state.latest.epoch !== epoch) {
          throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "Enrollment activation keyId/epoch mismatch");
        }
        return {
          state: WalRecordState.Active,
          keyBindingDigest: keyBindingDigest ?? state.latest.keyBindingDigest,
        };
      })
    );
  }

  async flushRevocation({ keyId, epoch }) {
    return this.withExclusiveVaultLock(() =>
      this._appendTransitionLocked((state) => {
        if (state.latest.keyId !== keyId || state.latest.epoch !== epoch) {
          throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "Revocation keyId/epoch mismatch");
        }
        return {
          state: WalRecordState.Revoked,
        };
      })
    );
  }
}

// Explicit EphemeralSessionMode: zero OPFS / IndexedDB touch, single attempt only (WASM-SIGN-027)
export class EphemeralSessionCustody {
  constructor(sessionInstanceId) {
    this.custodyMode = CustodyMode.EphemeralSessionMode;
    this.sessionInstanceId = sessionInstanceId;
    this._used = false;
    this.opfsTouched = false;
    this.indexedDbTouched = false;
  }

  consumeSingleAttempt(requestId) {
    if (this._used) {
      throw new SigningError(
        ErrorCode.ERR_SINGLE_ATTEMPT_VIOLATION,
        "EphemeralSessionMode worker serves strictly one signing attempt",
        { requestId }
      );
    }
    this._used = true;
    return Object.freeze({
      custodyMode: CustodyMode.EphemeralSessionMode,
      transientScope: true,
      crashRecovery: false,
      crossSessionMonotonicity: false,
      opfsTouched: false,
      indexedDbTouched: false,
      ephemeralInstanceId: this.sessionInstanceId,
    });
  }
}
