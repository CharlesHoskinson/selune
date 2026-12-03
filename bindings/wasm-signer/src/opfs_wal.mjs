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
  ENVELOPE_SCHEMA_VERSION_V1,
  ENVELOPE_SCHEMA_VERSION_V2,
  ErrorCode,
  NON_UPGRADABLE_BOUNDARIES,
  SigningError,
  WAL_FORMAT_VERSION,
  bytesToHex,
  constantTimeEqual,
  hexToBytes,
} from "./types.mjs";
import { generateRandomId128, sha256 } from "./framing.mjs";
import { computeEnvelopeDigest } from "./envelope.mjs";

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

export const WalMigrationPhase = Object.freeze({
  None: "None",
  CommittedPendingRetirement: "CommittedPendingRetirement",
  Retired: "Retired",
});

export const WAL_FRESHNESS_BOUNDARY_NOTE =
  "OPFS slot overwrite and legacy envelope removal are logical only with zero physical erasure credit under WasmSign048; a deleted WAL, wholesale A/B snapshot rollback, or missing independent external freshness authority remains permanently unupgradable under WasmSign049WholeStoreFreshnessBoundary.";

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

function parseMinEnvelopeVersion(value) {
  const v = value === undefined || value === null ? ENVELOPE_SCHEMA_VERSION_V1 : value;
  if (!Number.isSafeInteger(v) || v < ENVELOPE_SCHEMA_VERSION_V1 || v > 3) {
    throw new SigningError(ErrorCode.ERR_WAL_CORRUPT, `Invalid WAL minEnvelopeVersion: ${String(value)}`);
  }
  return v;
}

function normalizeOptionalSha256Hex(value, label) {
  if (value === undefined || value === null) return null;
  if (typeof value !== "string" || !/^[0-9a-f]{64}$/.test(value)) {
    throw new SigningError(ErrorCode.ERR_WAL_CORRUPT, `Invalid 64-hex SHA-256 for WAL ${label}`);
  }
  return value;
}

function normalizeOptionalRef(value, label) {
  if (value === undefined || value === null) return null;
  if (typeof value !== "string" || !/^[A-Za-z0-9._-]{1,128}$/.test(value)) {
    throw new SigningError(ErrorCode.ERR_WAL_CORRUPT, `Invalid WAL reference name for ${label}`);
  }
  if (value === "." || value === ".." || value === WAL_SLOT_FILES.A || value === WAL_SLOT_FILES.B) {
    throw new SigningError(
      ErrorCode.ERR_WAL_CORRUPT,
      `Reserved WAL filename '${value}' is forbidden for ${label}`
    );
  }
  return value;
}

function buildFreshImmutableRefCandidate(requestedRef, { epoch, nextGeneration, targetVersion, nonceHex }) {
  const safeBase = normalizeOptionalRef(requestedRef, "requestedRef") ?? "envelope";
  const match = /^([A-Za-z0-9._-]+?)(\.[A-Za-z0-9_-]{1,16})$/.exec(safeBase);
  const stem = match ? match[1] : safeBase;
  const ext = match ? match[2] : ".bin";
  const parts = [];
  if (Number.isSafeInteger(targetVersion) && targetVersion >= 1) {
    parts.push(`v${targetVersion}`);
  }
  if (Number.isSafeInteger(epoch) && epoch >= 1) {
    parts.push(`e${epoch}`);
  }
  if (typeof nextGeneration === "bigint" && nextGeneration >= 1n) {
    parts.push(`g${nextGeneration.toString()}`);
  }
  parts.push(nonceHex);
  const suffix = `.${parts.join(".")}${ext}`;
  if (suffix.length >= 127) {
    return normalizeOptionalRef(`env.${nonceHex}.bin`, "immutableEnvelopeRef");
  }
  const maxStemLen = 128 - suffix.length;
  const clampedStem = stem.slice(0, maxStemLen).replace(/\.+$/, "") || "env";
  return normalizeOptionalRef(`${clampedStem}${suffix}`, "immutableEnvelopeRef");
}

function normalizeMigrationPhase(value) {
  const v = value === undefined || value === null ? WalMigrationPhase.None : value;
  if (!Object.values(WalMigrationPhase).includes(v)) {
    throw new SigningError(ErrorCode.ERR_WAL_CORRUPT, `Invalid WAL migrationPhase: ${String(value)}`);
  }
  return v;
}

function isDurableEnvelopeStore(store) {
  return Boolean(
    store &&
      typeof store === "object" &&
      typeof store.stageAndSyncEnvelope === "function" &&
      typeof store.readAndVerifyEnvelope === "function" &&
      typeof store.hasEnvelope === "function" &&
      typeof store.deleteEnvelopeLogical === "function"
  );
}

function assertDurableEnvelopeStore(store, contextLabel) {
  if (!isDurableEnvelopeStore(store)) {
    throw new SigningError(
      ErrorCode.ERR_STORAGE_FAILURE,
      `${contextLabel} requires a durable envelopeStore`
    );
  }
  return store;
}

function canonicalRecordPayload(rec) {
  const minEnvelopeVersion = parseMinEnvelopeVersion(rec.minEnvelopeVersion);
  const committedEnvelopeDigest = normalizeOptionalSha256Hex(rec.committedEnvelopeDigest, "committedEnvelopeDigest");
  const committedEnvelopeRef = normalizeOptionalRef(rec.committedEnvelopeRef, "committedEnvelopeRef");
  const legacyEnvelopeRef = normalizeOptionalRef(rec.legacyEnvelopeRef, "legacyEnvelopeRef");
  const migrationPhase = normalizeMigrationPhase(rec.migrationPhase);
  const legacyRetired = Boolean(rec.legacyRetired ?? false);
  if (committedEnvelopeRef !== null && committedEnvelopeDigest === null) {
    throw new SigningError(
      ErrorCode.ERR_WAL_CORRUPT,
      "WAL record with committedEnvelopeRef must also authenticate committedEnvelopeDigest"
    );
  }
  if (committedEnvelopeDigest !== null && committedEnvelopeRef === null) {
    throw new SigningError(
      ErrorCode.ERR_WAL_CORRUPT,
      "WAL record with committedEnvelopeDigest must also authenticate committedEnvelopeRef"
    );
  }
  if (minEnvelopeVersion >= ENVELOPE_SCHEMA_VERSION_V2 && legacyEnvelopeRef !== null) {
    throw new SigningError(
      ErrorCode.ERR_WAL_CORRUPT,
      "Committed v2+ WAL record cannot retain a non-null legacyEnvelopeRef"
    );
  }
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
    minEnvelopeVersion,
    committedEnvelopeDigest,
    committedEnvelopeRef,
    legacyEnvelopeRef,
    legacyRetired,
    migrationPhase,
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
  let minEnvelopeVersion;
  let committedEnvelopeDigest;
  let committedEnvelopeRef;
  let legacyEnvelopeRef;
  let migrationPhase;
  let legacyRetired;
  try {
    generation = parseU64(parsed.generation, "generation");
    attemptCounter = parseU64(parsed.attemptCounter, "attemptCounter");
    completedAttemptCounter =
      parsed.completedAttemptCounter === null || parsed.completedAttemptCounter === undefined
        ? null
        : parseU64(parsed.completedAttemptCounter, "completedAttemptCounter");
    minEnvelopeVersion = parseMinEnvelopeVersion(parsed.minEnvelopeVersion);
    committedEnvelopeDigest = normalizeOptionalSha256Hex(parsed.committedEnvelopeDigest, "committedEnvelopeDigest");
    committedEnvelopeRef = normalizeOptionalRef(parsed.committedEnvelopeRef, "committedEnvelopeRef");
    legacyEnvelopeRef = normalizeOptionalRef(parsed.legacyEnvelopeRef, "legacyEnvelopeRef");
    migrationPhase = normalizeMigrationPhase(parsed.migrationPhase);
    legacyRetired = Boolean(parsed.legacyRetired ?? false);
    if (committedEnvelopeRef !== null && committedEnvelopeDigest === null) {
      throw new SigningError(ErrorCode.ERR_WAL_CORRUPT, "WAL record with committedEnvelopeRef missing committedEnvelopeDigest");
    }
    if (committedEnvelopeDigest !== null && committedEnvelopeRef === null) {
      throw new SigningError(ErrorCode.ERR_WAL_CORRUPT, "WAL record with committedEnvelopeDigest missing committedEnvelopeRef");
    }
    if (minEnvelopeVersion >= ENVELOPE_SCHEMA_VERSION_V2 && legacyEnvelopeRef !== null) {
      throw new SigningError(ErrorCode.ERR_WAL_CORRUPT, "Committed v2+ WAL record retains legacyEnvelopeRef");
    }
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
      minEnvelopeVersion,
      committedEnvelopeDigest,
      committedEnvelopeRef,
      legacyEnvelopeRef,
      legacyRetired,
      migrationPhase,
      macTag: bytesToHex(storedMac),
      recordDigest,
    },
  };
}

// Enforce authenticated WAL envelope version floor, exact committed ref & committed digest BEFORE
// any WebCrypto `subtle.decrypt` or in-Wasm unwrap executes (SFC-010, SFC-037).
export async function assertEnvelopeAdmittedByWal(
  walRecord,
  envelope,
  cryptoObj = globalThis.crypto,
  options = {}
) {
  if (!walRecord || typeof walRecord !== "object") {
    throw new SigningError(ErrorCode.ERR_WAL_CORRUPT, "Missing authenticated WAL record for envelope admission check");
  }
  if (!envelope || typeof envelope !== "object") {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Missing envelope for WAL admission check");
  }
  const minVer = parseMinEnvelopeVersion(walRecord.minEnvelopeVersion);
  const envVer = envelope.schemaVersion;
  if (!Number.isSafeInteger(envVer) || envVer < minVer) {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
      `Envelope schemaVersion=${String(envVer)} rejected below authenticated WAL floor minEnvelopeVersion=${minVer}`
    );
  }
  if (
    options?.envelopeRef !== undefined &&
    options?.envelopeRef !== null &&
    walRecord.committedEnvelopeRef !== null &&
    walRecord.committedEnvelopeRef !== undefined &&
    options.envelopeRef !== walRecord.committedEnvelopeRef
  ) {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
      `Envelope ref '${String(options.envelopeRef)}' mismatches authenticated WAL committedEnvelopeRef '${walRecord.committedEnvelopeRef}'`
    );
  }
  if (walRecord.committedEnvelopeDigest !== null && walRecord.committedEnvelopeDigest !== undefined) {
    const actualDigest = await computeEnvelopeDigest(envelope, cryptoObj);
    if (actualDigest !== walRecord.committedEnvelopeDigest) {
      throw new SigningError(
        ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
        `Envelope digest mismatch against authenticated WAL committedEnvelopeDigest (expected=${walRecord.committedEnvelopeDigest}, actual=${actualDigest})`
      );
    }
  }
  return true;
}

// Deterministic in-memory OPFS-style envelope store for staging v2 before WAL publish,
// verifying committed v2 integrity on recovery, and logically retiring legacy v1 files (SFC-028, 037).
export class InMemoryEnvelopeStore {
  constructor() {
    this._files = new Map();
    this.failNextStageFlush = false;
    this.stageFlushCount = 0;
    this.logicalDeletionLog = [];
  }

  async stageAndSyncEnvelope(refName, envelope, expectedDigest, cryptoObj = globalThis.crypto) {
    const ref = normalizeOptionalRef(refName, "envelopeRef");
    if (!ref) {
      throw new SigningError(ErrorCode.ERR_WAL_CORRUPT, "stageAndSyncEnvelope requires a non-empty envelopeRef");
    }
    if (this._files.has(ref)) {
      throw new SigningError(
        ErrorCode.ERR_STORAGE_FAILURE,
        `Refusing in-place overwrite of existing immutable envelope ref '${ref}'`
      );
    }
    const actualDigest = await computeEnvelopeDigest(envelope, cryptoObj);
    if (expectedDigest && actualDigest !== expectedDigest) {
      throw new SigningError(ErrorCode.ERR_WAL_CORRUPT, "Staged envelope digest does not match expectedDigest");
    }
    if (this.failNextStageFlush) {
      this.failNextStageFlush = false;
      throw new SigningError(ErrorCode.ERR_STORAGE_FAILURE, `Injected envelope stage flush failure for ${ref}`);
    }
    this._files.set(ref, TEXT_ENCODER.encode(JSON.stringify(envelope)));
    this.stageFlushCount += 1;
    return Object.freeze({
      refName: ref,
      digest: actualDigest,
      synced: true,
    });
  }

  async readAndVerifyEnvelope(refName, expectedDigest = null, cryptoObj = globalThis.crypto) {
    const ref = normalizeOptionalRef(refName, "envelopeRef");
    const raw = this._files.get(ref);
    if (!raw || raw.byteLength === 0) {
      return { present: false, intact: false, envelope: null, actualDigest: null, reason: "missing_envelope" };
    }
    let parsed;
    try {
      parsed = JSON.parse(TEXT_DECODER.decode(raw));
    } catch {
      return { present: true, intact: false, envelope: null, actualDigest: null, reason: "corrupt_json" };
    }
    const actualDigest = await computeEnvelopeDigest(parsed, cryptoObj);
    if (expectedDigest !== null && actualDigest !== expectedDigest) {
      return { present: true, intact: false, envelope: parsed, actualDigest, reason: "digest_mismatch" };
    }
    return { present: true, intact: true, envelope: parsed, actualDigest, reason: null };
  }

  async hasEnvelope(refName) {
    const ref = normalizeOptionalRef(refName, "envelopeRef");
    return this._files.has(ref);
  }

  async deleteEnvelopeLogical(refName) {
    const ref = normalizeOptionalRef(refName, "envelopeRef");
    const existed = this._files.delete(ref);
    const rec = Object.freeze({
      refName: ref,
      existed,
      logicalRemovalOnly: true,
      physicalErasureCredit: false,
      erasureBoundary: NON_UPGRADABLE_BOUNDARIES.erasure_beyond_observed_memory,
    });
    this.logicalDeletionLog.push(rec);
    return rec;
  }

  corruptRawEnvelope(refName, rawBytes) {
    const ref = normalizeOptionalRef(refName, "envelopeRef");
    this._files.set(ref, new Uint8Array(rawBytes));
  }

  listRefs() {
    return [...this._files.keys()].sort();
  }
}

// Browser Dedicated Worker OPFS envelope store using FileSystemSyncAccessHandle (logical removal only).
export class OpfsEnvelopeStore {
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

  async stageAndSyncEnvelope(refName, envelope, expectedDigest, cryptoObj = globalThis.crypto) {
    const ref = normalizeOptionalRef(refName, "envelopeRef");
    if (!ref) {
      throw new SigningError(ErrorCode.ERR_WAL_CORRUPT, "stageAndSyncEnvelope requires a non-empty envelopeRef");
    }
    const actualDigest = await computeEnvelopeDigest(envelope, cryptoObj);
    if (expectedDigest && actualDigest !== expectedDigest) {
      throw new SigningError(ErrorCode.ERR_WAL_CORRUPT, "Staged envelope digest does not match expectedDigest");
    }
    const dir = await this._openDir();
    let alreadyExists = false;
    try {
      await dir.getFileHandle(ref, { create: false });
      alreadyExists = true;
    } catch {
      alreadyExists = false;
    }
    if (alreadyExists) {
      throw new SigningError(
        ErrorCode.ERR_STORAGE_FAILURE,
        `Refusing in-place overwrite of existing immutable OPFS envelope ref '${ref}'`
      );
    }
    const bytes = TEXT_ENCODER.encode(JSON.stringify(envelope));
    const fh = await dir.getFileHandle(ref, { create: true });
    const handle = await fh.createSyncAccessHandle();
    try {
      const existingSize = Number(await handle.getSize());
      if (existingSize > 0) {
        throw new SigningError(
          ErrorCode.ERR_STORAGE_FAILURE,
          `Refusing in-place truncation of non-empty OPFS envelope ref '${ref}'`
        );
      }
      const written = Number(await handle.write(bytes, { at: 0 }));
      if (written !== bytes.byteLength) {
        throw new SigningError(ErrorCode.ERR_STORAGE_FAILURE, `Short OPFS envelope write on ${ref}`);
      }
      await handle.truncate(bytes.byteLength);
      const flushRes = handle.flush();
      if (flushRes && typeof flushRes.then === "function") {
        await flushRes;
      }
    } finally {
      await handle.close();
    }
    return Object.freeze({ refName: ref, digest: actualDigest, synced: true });
  }

  async readAndVerifyEnvelope(refName, expectedDigest = null, cryptoObj = globalThis.crypto) {
    const ref = normalizeOptionalRef(refName, "envelopeRef");
    const dir = await this._openDir();
    let fh;
    try {
      fh = await dir.getFileHandle(ref, { create: false });
    } catch {
      return { present: false, intact: false, envelope: null, actualDigest: null, reason: "missing_envelope" };
    }
    const handle = await fh.createSyncAccessHandle();
    let raw;
    try {
      const size = Number(await handle.getSize());
      if (size === 0) {
        return { present: false, intact: false, envelope: null, actualDigest: null, reason: "empty_envelope" };
      }
      raw = new Uint8Array(size);
      const n = Number(await handle.read(raw, { at: 0 }));
      if (n !== size) {
        return { present: true, intact: false, envelope: null, actualDigest: null, reason: "short_read" };
      }
    } finally {
      await handle.close();
    }
    let parsed;
    try {
      parsed = JSON.parse(TEXT_DECODER.decode(raw));
    } catch {
      return { present: true, intact: false, envelope: null, actualDigest: null, reason: "corrupt_json" };
    }
    const actualDigest = await computeEnvelopeDigest(parsed, cryptoObj);
    if (expectedDigest !== null && actualDigest !== expectedDigest) {
      return { present: true, intact: false, envelope: parsed, actualDigest, reason: "digest_mismatch" };
    }
    return { present: true, intact: true, envelope: parsed, actualDigest, reason: null };
  }

  async hasEnvelope(refName) {
    const ref = normalizeOptionalRef(refName, "envelopeRef");
    const dir = await this._openDir();
    try {
      await dir.getFileHandle(ref, { create: false });
      return true;
    } catch {
      return false;
    }
  }

  async deleteEnvelopeLogical(refName) {
    const ref = normalizeOptionalRef(refName, "envelopeRef");
    const dir = await this._openDir();
    let existed = false;
    try {
      await dir.removeEntry(ref);
      existed = true;
    } catch {
      existed = false;
    }
    return Object.freeze({
      refName: ref,
      existed,
      logicalRemovalOnly: true,
      physicalErasureCredit: false,
      erasureBoundary: NON_UPGRADABLE_BOUNDARIES.erasure_beyond_observed_memory,
    });
  }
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
    envelopeStore = null,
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
    this._envelopeStore = envelopeStore;
    this._crypto = cryptoObj;
    this._lockTimeoutMs = lockTimeoutMs;
    this._maxReplayFenceIds = maxReplayFenceIds;
    this._trustedMinGeneration = 0n;
    this._trustedMinCounter = 0n;
    this._trustedMinEnvelopeVersion = ENVELOPE_SCHEMA_VERSION_V1;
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

  async initializeVault({
    keyId,
    epoch = 1,
    keyBindingDigest,
    initialState = WalRecordState.Active,
    minEnvelopeVersion = ENVELOPE_SCHEMA_VERSION_V1,
    committedEnvelope = null,
    committedEnvelopeDigest = null,
    committedEnvelopeRef = null,
    legacyEnvelopeRef = null,
    envelopeStore = null,
  }) {
    if (typeof keyBindingDigest !== "string" || !/^[0-9a-f]{64}$/.test(keyBindingDigest)) {
      throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "initializeVault requires a valid 64-hex SHA-256 keyBindingDigest");
    }
    const parsedMinVer = parseMinEnvelopeVersion(minEnvelopeVersion);
    const hasCommittedEnvelope = committedEnvelope !== null && committedEnvelope !== undefined;
    let parsedDigest = normalizeOptionalSha256Hex(committedEnvelopeDigest, "committedEnvelopeDigest");
    if (hasCommittedEnvelope) {
      if (typeof committedEnvelope !== "object" || Array.isArray(committedEnvelope)) {
        throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "initializeVault committedEnvelope must be an object");
      }
      const computedDigest = await computeEnvelopeDigest(committedEnvelope, this._crypto);
      if (parsedDigest !== null && parsedDigest !== computedDigest) {
        throw new SigningError(ErrorCode.ERR_WAL_CORRUPT, "initializeVault committedEnvelope digest mismatch");
      }
      parsedDigest = computedDigest;
      const envVer = committedEnvelope.schemaVersion;
      if (!Number.isSafeInteger(envVer) || envVer < parsedMinVer) {
        throw new SigningError(
          ErrorCode.ERR_ENVELOPE_MALFORMED,
          `initializeVault committedEnvelope schemaVersion=${String(envVer)} below floor ${parsedMinVer}`
        );
      }
      if (
        committedEnvelope.vaultId !== this.vaultId ||
        committedEnvelope.keyId !== keyId ||
        committedEnvelope.epoch !== epoch
      ) {
        throw new SigningError(
          ErrorCode.ERR_KEY_MISMATCH,
          "initializeVault committedEnvelope vaultId/keyId/epoch does not match WAL initialization parameters"
        );
      }
    }
    const parsedLegacyRef =
      parsedMinVer >= ENVELOPE_SCHEMA_VERSION_V2
        ? null
        : normalizeOptionalRef(legacyEnvelopeRef, "legacyEnvelopeRef");
    if (parsedMinVer >= ENVELOPE_SCHEMA_VERSION_V2 && legacyEnvelopeRef !== null && legacyEnvelopeRef !== undefined) {
      throw new SigningError(
        ErrorCode.ERR_WAL_CORRUPT,
        "Cannot initialize v2+ WAL floor with a non-null legacyEnvelopeRef"
      );
    }
    const parsedCommittedRef = normalizeOptionalRef(
      committedEnvelopeRef ?? (parsedMinVer === ENVELOPE_SCHEMA_VERSION_V1 && parsedDigest !== null ? parsedLegacyRef : null),
      "committedEnvelopeRef"
    );
    if (parsedDigest !== null && parsedCommittedRef === null) {
      throw new SigningError(
        ErrorCode.ERR_WAL_CORRUPT,
        "initializeVault with committedEnvelopeDigest requires an authenticated committedEnvelopeRef"
      );
    }
    if (parsedCommittedRef !== null && parsedDigest === null) {
      throw new SigningError(
        ErrorCode.ERR_WAL_CORRUPT,
        "initializeVault with committedEnvelopeRef requires committedEnvelopeDigest"
      );
    }
    const store = envelopeStore ?? this._envelopeStore ?? null;
    if (hasCommittedEnvelope) {
      assertDurableEnvelopeStore(store, "initializeVault");
    } else if (parsedCommittedRef !== null && store !== null) {
      assertDurableEnvelopeStore(store, "initializeVault");
    }
    return this.withExclusiveVaultLock(async () => {
      // Fail closed if either slot already contains data (refuse silent vault re-initialization)
      // STRICTLY BEFORE staging, verifying, or mutating any envelope bytes or provisioning keys!
      const existingA = await this._slots.readSlot("A");
      const existingB = await this._slots.readSlot("B");
      if (existingA.byteLength > 0 || existingB.byteLength > 0) {
        throw new SigningError(
          ErrorCode.ERR_WAL_CORRUPT,
          `Vault ${this.vaultId} already initialized (slot A=${existingA.byteLength}B, slot B=${existingB.byteLength}B); refusing overwrite`
        );
      }
      if (hasCommittedEnvelope) {
        if (await store.hasEnvelope(parsedCommittedRef)) {
          throw new SigningError(
            ErrorCode.ERR_STORAGE_FAILURE,
            `initializeVault refusing overwrite of existing immutable envelope '${parsedCommittedRef}'`
          );
        }
        await store.stageAndSyncEnvelope(parsedCommittedRef, committedEnvelope, parsedDigest, this._crypto);
      }
      if (parsedCommittedRef !== null && store !== null) {
        const staged = await store.readAndVerifyEnvelope(parsedCommittedRef, parsedDigest, this._crypto);
        const envVer = staged.envelope?.schemaVersion;
        const identityOk =
          staged.envelope?.vaultId === this.vaultId &&
          staged.envelope?.keyId === keyId &&
          staged.envelope?.epoch === epoch;
        if (!staged.present || !staged.intact || !Number.isSafeInteger(envVer) || envVer < parsedMinVer || !identityOk) {
          throw new SigningError(
            ErrorCode.ERR_STORAGE_FAILURE,
            `initializeVault staged envelope '${parsedCommittedRef}' failed verification (${String(
              staged.reason ?? (!identityOk ? "identity_mismatch" : "version_below_floor")
            )})`
          );
        }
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
          minEnvelopeVersion: parsedMinVer,
          committedEnvelopeDigest: parsedDigest,
          committedEnvelopeRef: parsedCommittedRef,
          legacyEnvelopeRef: parsedLegacyRef,
          legacyRetired: parsedMinVer >= ENVELOPE_SCHEMA_VERSION_V2,
          migrationPhase:
            parsedMinVer >= ENVELOPE_SCHEMA_VERSION_V2 ? WalMigrationPhase.Retired : WalMigrationPhase.None,
        },
        macKey,
        this._crypto
      );
      await this._slots.writeSlotAtomicFlush("A", encoded.frame);
      this._trustedMinGeneration = 1n;
      this._trustedMinCounter = 0n;
      this._trustedMinEnvelopeVersion = parsedMinVer;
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
    let olderRecord = null;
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
        olderRecord = validB;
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
        if (newer.minEnvelopeVersion < older.minEnvelopeVersion) {
          this._fenced = true;
          throw new SigningError(
            ErrorCode.ERR_WAL_REGRESSION,
            `WAL minEnvelopeVersion regressed across slots: older=${older.minEnvelopeVersion}, newer=${newer.minEnvelopeVersion}`
          );
        }
        activeSlot = newerIsA ? "A" : "B";
        inactiveSlot = newerIsA ? "B" : "A";
        latest = newer;
        olderRecord = older;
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
    const trustedMinEnvVer = options.trustedMinEnvelopeVersion ?? this._trustedMinEnvelopeVersion;
    if (
      latest.generation < trustedMinGen ||
      latest.attemptCounter < trustedMinCtr ||
      latest.minEnvelopeVersion < trustedMinEnvVer
    ) {
      this._fenced = true;
      throw new SigningError(
        ErrorCode.ERR_WAL_REGRESSION,
        `WAL regression detected: gen=${latest.generation} (< ${trustedMinGen}), counter=${latest.attemptCounter} (< ${trustedMinCtr}), or minEnvelopeVersion=${latest.minEnvelopeVersion} (< ${trustedMinEnvVer})`
      );
    }

    this._trustedMinGeneration = latest.generation;
    this._trustedMinCounter = latest.attemptCounter;
    this._trustedMinEnvelopeVersion = latest.minEnvelopeVersion;

    // SFC-037: Verify exact HMAC-authenticated committed (ref, digest, version) pair against
    // durable storage BEFORE any retirement or admission! Never trust unauthenticated option refs.
    const envelopeStore = options.envelopeStore ?? this._envelopeStore ?? null;
    const authCommittedRef = latest.committedEnvelopeRef ?? null;
    const authCommittedDigest = latest.committedEnvelopeDigest ?? null;
    const authMinVersion = latest.minEnvelopeVersion;
    if (options.committedEnvelopeRef !== undefined && options.committedEnvelopeRef !== null) {
      const requestedRef = normalizeOptionalRef(options.committedEnvelopeRef, "committedEnvelopeRef");
      if (authCommittedRef !== null && requestedRef !== authCommittedRef) {
        throw new SigningError(
          ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
          `Requested committedEnvelopeRef '${requestedRef}' mismatches authenticated WAL committedEnvelopeRef '${authCommittedRef}'`
        );
      }
    }
    if (authCommittedDigest !== null || authCommittedRef !== null) {
      if (authCommittedRef === null || authCommittedDigest === null) {
        this._fenced = true;
        throw new SigningError(
          ErrorCode.ERR_WAL_CORRUPT,
          "Authenticated WAL committed envelope metadata is incomplete (missing ref or digest); vault fenced"
        );
      }
      const verifiedStore = assertDurableEnvelopeStore(
        envelopeStore,
        "OpfsDualSlotWal.recover (authenticated committed envelope verification)"
      );
      const check = await verifiedStore.readAndVerifyEnvelope(
        authCommittedRef,
        authCommittedDigest,
        this._crypto
      );
      const envVer = check.envelope?.schemaVersion;
      const versionOk = Number.isSafeInteger(envVer) && envVer >= authMinVersion;
      const identityOk =
        check.envelope?.vaultId === this.vaultId &&
        check.envelope?.keyId === latest.keyId &&
        check.envelope?.epoch === latest.epoch;
      if (!check.present || !check.intact || !versionOk || !identityOk) {
        this._fenced = true;
        throw new SigningError(
          ErrorCode.ERR_VAULT_FENCED,
          `Committed authenticated envelope '${authCommittedRef}' failed storage verification (${String(check.reason ?? (!versionOk ? "version_below_floor" : "identity_mismatch"))}); vault fenced`
        );
      }
    }

    // SFC-028 / SFC-037: Idempotent crash recovery logical retirement of legacy v1
    // references across BOTH WAL A/B slots and OPFS envelope store once v2+ commits.
    let retirementPerformed = false;
    let logicalDeletions = [];
    const olderSlotHasLegacy = Boolean(
      olderRecord &&
        (olderRecord.minEnvelopeVersion < latest.minEnvelopeVersion || olderRecord.legacyEnvelopeRef !== null)
    );
    const legacyRefsToCheck = new Set();
    if (olderRecord?.legacyEnvelopeRef && olderRecord.legacyEnvelopeRef !== authCommittedRef) {
      legacyRefsToCheck.add(olderRecord.legacyEnvelopeRef);
    }
    if (
      olderRecord?.committedEnvelopeRef &&
      olderRecord.committedEnvelopeRef !== authCommittedRef &&
      (olderRecord.minEnvelopeVersion < latest.minEnvelopeVersion ||
        latest.migrationPhase === WalMigrationPhase.CommittedPendingRetirement ||
        latest.legacyRetired !== true)
    ) {
      legacyRefsToCheck.add(olderRecord.committedEnvelopeRef);
    }
    if (options.legacyEnvelopeRefToRetire && options.legacyEnvelopeRefToRetire !== authCommittedRef) {
      legacyRefsToCheck.add(options.legacyEnvelopeRefToRetire);
    }
    if (latest.minEnvelopeVersion >= ENVELOPE_SCHEMA_VERSION_V2 && authCommittedRef !== "envelope-v1.json") {
      legacyRefsToCheck.add("envelope-v1.json");
    }

    let storeStillHasLegacy = false;
    if (envelopeStore && isDurableEnvelopeStore(envelopeStore) && latest.minEnvelopeVersion >= ENVELOPE_SCHEMA_VERSION_V2) {
      for (const ref of legacyRefsToCheck) {
        if (ref !== authCommittedRef && (await envelopeStore.hasEnvelope(ref))) {
          storeStillHasLegacy = true;
        }
      }
    }

    const needsLogicalRetirement =
      latest.minEnvelopeVersion >= ENVELOPE_SCHEMA_VERSION_V2 &&
      (latest.migrationPhase === WalMigrationPhase.CommittedPendingRetirement ||
        latest.legacyRetired !== true ||
        olderSlotHasLegacy ||
        storeStillHasLegacy);

    if (needsLogicalRetirement && options.autoRetireLegacy !== false) {
      const retireStore = assertDurableEnvelopeStore(
        envelopeStore,
        "OpfsDualSlotWal.recover (legacy retirement)"
      );
      for (const ref of legacyRefsToCheck) {
        if (ref !== authCommittedRef && (await retireStore.hasEnvelope(ref))) {
          logicalDeletions.push(await retireStore.deleteEnvelopeLogical(ref));
        }
      }
      if (
        latest.migrationPhase === WalMigrationPhase.CommittedPendingRetirement ||
        latest.legacyRetired !== true ||
        olderSlotHasLegacy
      ) {
        const nextGen = nextU64(latest.generation, "generation");
        const retiredEncoded = await encodeAuthenticatedWalRecord(
          {
            vaultId: this.vaultId,
            keyId: latest.keyId,
            epoch: latest.epoch,
            generation: nextGen,
            attemptCounter: latest.attemptCounter,
            completedAttemptCounter: latest.completedAttemptCounter,
            prevRecordDigest: latest.recordDigest,
            requestId: latest.requestId,
            inputDigest: latest.inputDigest,
            state: latest.state,
            keyBindingDigest: latest.keyBindingDigest,
            replayFenceIds: latest.replayFenceIds,
            minEnvelopeVersion: latest.minEnvelopeVersion,
            committedEnvelopeDigest: latest.committedEnvelopeDigest,
            committedEnvelopeRef: latest.committedEnvelopeRef,
            legacyEnvelopeRef: null,
            legacyRetired: true,
            migrationPhase: WalMigrationPhase.Retired,
          },
          macKey,
          this._crypto
        );
        // Overwrite the inactive (previously older/legacy or torn) slot atomically!
        await this._slots.writeSlotAtomicFlush(inactiveSlot, retiredEncoded.frame);
        const prevActive = activeSlot;
        activeSlot = inactiveSlot;
        inactiveSlot = prevActive;
        olderRecord = latest;
        latest = retiredEncoded.record;
        this._trustedMinGeneration = latest.generation;
        retirementPerformed = true;
      } else if (logicalDeletions.length > 0) {
        retirementPerformed = true;
      }
    }

    const bothSlotsLegacyFree =
      latest.minEnvelopeVersion >= ENVELOPE_SCHEMA_VERSION_V2 &&
      latest.legacyEnvelopeRef === null &&
      latest.legacyRetired === true &&
      (!olderRecord || (olderRecord.minEnvelopeVersion >= ENVELOPE_SCHEMA_VERSION_V2 && olderRecord.legacyEnvelopeRef === null));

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
      olderCommittedEnvelopeRef: olderRecord?.committedEnvelopeRef ?? null,
      olderLegacyEnvelopeRef: olderRecord?.legacyEnvelopeRef ?? null,
      recoveredFromTornInactiveSlot,
      unresolvedReserved,
      unresolvedRequestId: unresolvedReserved ? latest.requestId : null,
      replayFenceIds: [...replayFenceSet],
      minEnvelopeVersion: latest.minEnvelopeVersion,
      committedEnvelopeDigest: latest.committedEnvelopeDigest,
      committedEnvelopeRef: latest.committedEnvelopeRef,
      legacyRetired: latest.legacyRetired,
      migrationPhase: latest.migrationPhase,
      retirementPerformed,
      bothSlotsLegacyFree,
      logicalDeletions: Object.freeze(logicalDeletions),
      logicalRetirementOnly: true,
      opfsRemovalPhysicalErasureCredit: false,
      wholeStoreFreshness: NON_UPGRADABLE_BOUNDARIES.whole_store_freshness,
      wholeStoreFreshnessBoundary: "WasmSign049WholeStoreFreshnessBoundary",
      closesWasmSign049: false,
      freshnessBoundaryNote: WAL_FRESHNESS_BOUNDARY_NOTE,
    };
  }

  async recover(options = {}) {
    return this.withExclusiveVaultLock(() => this._recoverLocked(options));
  }

  async _appendTransitionLocked(transformFn, recoverOptions = {}) {
    const state = await this._recoverLocked(recoverOptions);
    const macKey = await this._requireMacKey();
    const nextGen = nextU64(state.latest.generation, "generation");
    const nextFields = await transformFn(state, nextGen);

    const nextMinEnvVer = parseMinEnvelopeVersion(
      nextFields.minEnvelopeVersion ?? state.latest.minEnvelopeVersion
    );
    if (nextMinEnvVer < state.latest.minEnvelopeVersion) {
      throw new SigningError(
        ErrorCode.ERR_WAL_REGRESSION,
        `Refusing WAL minEnvelopeVersion downgrade from ${state.latest.minEnvelopeVersion} to ${nextMinEnvVer}`
      );
    }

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
        minEnvelopeVersion: nextMinEnvVer,
        committedEnvelopeDigest:
          nextFields.committedEnvelopeDigest !== undefined
            ? nextFields.committedEnvelopeDigest
            : state.latest.committedEnvelopeDigest,
        committedEnvelopeRef:
          nextFields.committedEnvelopeRef !== undefined
            ? nextFields.committedEnvelopeRef
            : state.latest.committedEnvelopeRef,
        legacyEnvelopeRef:
          nextFields.legacyEnvelopeRef !== undefined
            ? nextFields.legacyEnvelopeRef
            : state.latest.legacyEnvelopeRef,
        legacyRetired:
          nextFields.legacyRetired !== undefined
            ? nextFields.legacyRetired
            : state.latest.legacyRetired,
        migrationPhase:
          nextFields.migrationPhase !== undefined
            ? nextFields.migrationPhase
            : state.latest.migrationPhase,
      },
      macKey,
      this._crypto
    );

    // Write ONLY to the inactive slot; keep active slot untouched until flush completes!
    await this._slots.writeSlotAtomicFlush(state.inactiveSlot, encoded.frame);
    this._trustedMinGeneration = encoded.record.generation;
    this._trustedMinCounter = encoded.record.attemptCounter;
    this._trustedMinEnvelopeVersion = encoded.record.minEnvelopeVersion;
    return {
      writtenSlot: state.inactiveSlot,
      previousSlot: state.activeSlot,
      record: encoded.record,
    };
  }

  _assertUpgradeTargetCompatibleWithWal(latest, targetEnvelope, targetVer) {
    if (latest.state === WalRecordState.Revoked) {
      throw new SigningError(ErrorCode.ERR_KEY_REVOKED, "Cannot upgrade envelope on revoked key");
    }
    if (
      targetEnvelope.vaultId !== this.vaultId ||
      latest.keyId !== targetEnvelope.keyId ||
      latest.epoch !== targetEnvelope.epoch
    ) {
      throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "Target envelope vaultId/keyId/epoch does not match WAL");
    }
    if (targetVer < latest.minEnvelopeVersion) {
      throw new SigningError(
        ErrorCode.ERR_WAL_REGRESSION,
        `Refusing envelope version downgrade from ${latest.minEnvelopeVersion} to ${targetVer}`
      );
    }
  }

  // Reserve a fresh immutable envelope reference under the exclusive vault lock BEFORE staging any bytes.
  // Guarantees the returned ref is distinct from the active WAL committed/legacy refs, inactive slot refs,
  // caller-excluded refs, reserved WAL slot filenames, and any file already present in `envelopeStore`.
  async reserveFreshImmutableEnvelopeRefLocked({
    requestedRef = "envelope-v2.json",
    envelopeStore = null,
    currentState = null,
    excludedRefs = [],
    epoch = null,
    targetVersion = null,
  } = {}) {
    const store = assertDurableEnvelopeStore(
      envelopeStore ?? this._envelopeStore,
      "reserveFreshImmutableEnvelopeRefLocked"
    );
    const normalizedRequested = normalizeOptionalRef(requestedRef, "requestedRef");
    if (!normalizedRequested) {
      throw new SigningError(
        ErrorCode.ERR_ENVELOPE_MALFORMED,
        "reserveFreshImmutableEnvelopeRefLocked requires a non-empty requestedRef"
      );
    }
    const state =
      currentState ??
      (await this._recoverLocked({
        envelopeStore: store,
        autoRetireLegacy: false,
      }));

    const protectedRefs = new Set([WAL_SLOT_FILES.A, WAL_SLOT_FILES.B]);
    if (state.latest?.committedEnvelopeRef) protectedRefs.add(state.latest.committedEnvelopeRef);
    if (state.latest?.legacyEnvelopeRef) protectedRefs.add(state.latest.legacyEnvelopeRef);
    if (state.olderCommittedEnvelopeRef) protectedRefs.add(state.olderCommittedEnvelopeRef);
    if (state.olderLegacyEnvelopeRef) protectedRefs.add(state.olderLegacyEnvelopeRef);
    for (const ref of excludedRefs ?? []) {
      const normalized = normalizeOptionalRef(ref, "excludedRef");
      if (normalized) protectedRefs.add(normalized);
    }

    if (!protectedRefs.has(normalizedRequested) && !(await store.hasEnvelope(normalizedRequested))) {
      return normalizedRequested;
    }

    const effectiveEpoch = epoch ?? state.latest?.epoch ?? 1;
    const nextGeneration = nextU64(state.latest.generation, "generation");
    for (let attempt = 0; attempt < 16; attempt += 1) {
      const nonceHex = generateRandomId128(this._crypto).slice(0, 16);
      const candidate = buildFreshImmutableRefCandidate(normalizedRequested, {
        epoch: effectiveEpoch,
        nextGeneration,
        targetVersion,
        nonceHex,
      });
      if (!protectedRefs.has(candidate) && !(await store.hasEnvelope(candidate))) {
        return candidate;
      }
    }
    throw new SigningError(
      ErrorCode.ERR_STORAGE_FAILURE,
      `Failed to allocate collision-free immutable envelope ref derived from '${normalizedRequested}'`
    );
  }

  // Phase 2 of crash-atomic v1->v2+ upgrade (SFC-010, SFC-028, SFC-037):
  // Publishes the new minimum envelope version floor, exact committed envelope ref, and digest
  // to the inactive WAL slot ONLY AFTER verifying the target envelope is durably staged & synced.
  // Callers MUST hold `withExclusiveVaultLock` and supply a durable `envelopeStore`.
  async publishEnvelopeUpgradeLocked({
    targetEnvelope,
    targetEnvelopeDigest = null,
    targetEnvelopeRef = "envelope-v2.json",
    envelopeStore = null,
  }) {
    if (!targetEnvelope || typeof targetEnvelope !== "object") {
      throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "publishEnvelopeUpgradeLocked requires targetEnvelope");
    }
    const store = assertDurableEnvelopeStore(
      envelopeStore ?? this._envelopeStore,
      "publishEnvelopeUpgradeLocked"
    );
    const committedRef = normalizeOptionalRef(targetEnvelopeRef, "targetEnvelopeRef");
    if (!committedRef) {
      throw new SigningError(
        ErrorCode.ERR_ENVELOPE_MALFORMED,
        "publishEnvelopeUpgradeLocked requires non-empty targetEnvelopeRef"
      );
    }
    const targetVer = parseMinEnvelopeVersion(targetEnvelope.schemaVersion);
    if (targetVer < ENVELOPE_SCHEMA_VERSION_V2) {
      throw new SigningError(
        ErrorCode.ERR_ENVELOPE_MALFORMED,
        `Upgrade target envelope must have schemaVersion >= 2, got ${targetVer}`
      );
    }
    const computedDigest = await computeEnvelopeDigest(targetEnvelope, this._crypto);
    if (targetEnvelopeDigest !== null && targetEnvelopeDigest !== computedDigest) {
      throw new SigningError(ErrorCode.ERR_WAL_CORRUPT, "Target envelope digest mismatch before WAL publish");
    }
    // Enforce mandatory durable stage-and-sync BEFORE publish!
    const staged = await store.readAndVerifyEnvelope(committedRef, computedDigest, this._crypto);
    if (!staged.present || !staged.intact || staged.envelope?.schemaVersion !== targetVer) {
      throw new SigningError(
        ErrorCode.ERR_STORAGE_FAILURE,
        `Refusing WAL upgrade publish before staged envelope '${committedRef}' (v${targetVer}) is flushed and verified (${String(staged.reason ?? "version_mismatch")})`
      );
    }
    return this._appendTransitionLocked(
      (state) => {
        this._assertUpgradeTargetCompatibleWithWal(state.latest, targetEnvelope, targetVer);
        if (state.latest.committedEnvelopeRef !== null && committedRef === state.latest.committedEnvelopeRef) {
          throw new SigningError(
            ErrorCode.ERR_WAL_CORRUPT,
            `Refusing in-place envelope upgrade publication on active committedEnvelopeRef '${committedRef}'`
          );
        }
        return {
          state: state.latest.state,
          attemptCounter: state.latest.attemptCounter,
          completedAttemptCounter: state.latest.completedAttemptCounter,
          requestId: state.latest.requestId,
          inputDigest: state.latest.inputDigest,
          replayFenceIds: state.replayFenceIds,
          minEnvelopeVersion: targetVer,
          committedEnvelopeDigest: computedDigest,
          committedEnvelopeRef: committedRef,
          legacyEnvelopeRef: null,
          legacyRetired: false,
          migrationPhase: WalMigrationPhase.CommittedPendingRetirement,
        };
      },
      { autoRetireLegacy: false, envelopeStore: store }
    );
  }

  // Phase 3 of crash-atomic upgrade: idempotent logical retirement across BOTH WAL A/B slots
  // and OPFS envelope store. Callers MUST hold `withExclusiveVaultLock`.
  async retireLegacyAcrossBothSlotsLocked({
    envelopeStore = null,
    committedEnvelopeRef = undefined,
    legacyEnvelopeRef = "envelope-v1.json",
  } = {}) {
    const store = assertDurableEnvelopeStore(
      envelopeStore ?? this._envelopeStore,
      "retireLegacyAcrossBothSlotsLocked"
    );
    return this._recoverLocked({
      envelopeStore: store,
      committedEnvelopeRef,
      legacyEnvelopeRefToRetire: legacyEnvelopeRef,
      autoRetireLegacy: true,
    });
  }

  // Full crash-atomic v1->v2+ upgrade under exclusive lock:
  // (0) recover & validate active WAL -> (1) reserve fresh immutable ref -> (2) stage & sync v2+ durably
  // -> (3) publish new A/B commitment -> (4) logically retire superseded ref across both slots.
  async commitEnvelopeUpgrade({
    targetEnvelope,
    targetEnvelopeDigest = null,
    targetEnvelopeRef = "envelope-v2.json",
    legacyEnvelopeRef = null,
    envelopeStore = null,
  }) {
    if (!targetEnvelope || typeof targetEnvelope !== "object") {
      throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "commitEnvelopeUpgrade requires targetEnvelope");
    }
    const store = assertDurableEnvelopeStore(
      envelopeStore ?? this._envelopeStore,
      "commitEnvelopeUpgrade"
    );
    const requestedRef = normalizeOptionalRef(targetEnvelopeRef, "targetEnvelopeRef");
    if (!requestedRef) {
      throw new SigningError(
        ErrorCode.ERR_ENVELOPE_MALFORMED,
        "commitEnvelopeUpgrade requires non-empty targetEnvelopeRef"
      );
    }
    const targetVer = parseMinEnvelopeVersion(targetEnvelope.schemaVersion);
    if (targetVer < ENVELOPE_SCHEMA_VERSION_V2) {
      throw new SigningError(
        ErrorCode.ERR_ENVELOPE_MALFORMED,
        `Upgrade target envelope must have schemaVersion >= 2, got ${targetVer}`
      );
    }
    const computedDigest = await computeEnvelopeDigest(targetEnvelope, this._crypto);
    if (targetEnvelopeDigest !== null && targetEnvelopeDigest !== computedDigest) {
      throw new SigningError(ErrorCode.ERR_WAL_CORRUPT, "Target envelope digest mismatch before WAL stage");
    }
    return this.withExclusiveVaultLock(async () => {
      // Inspect & validate live WAL state BEFORE staging ANY bytes.
      const pre = await this._recoverLocked({
        envelopeStore: store,
        autoRetireLegacy: false,
      });
      this._assertUpgradeTargetCompatibleWithWal(pre.latest, targetEnvelope, targetVer);

      const resolvedLegacyRef =
        normalizeOptionalRef(legacyEnvelopeRef, "legacyEnvelopeRef") ??
        pre.latest.legacyEnvelopeRef ??
        pre.latest.committedEnvelopeRef ??
        "envelope-v1.json";
      const stagedRef = await this.reserveFreshImmutableEnvelopeRefLocked({
        requestedRef,
        envelopeStore: store,
        currentState: pre,
        excludedRefs: [resolvedLegacyRef, pre.latest.committedEnvelopeRef, pre.latest.legacyEnvelopeRef],
        epoch: targetEnvelope.epoch,
        targetVersion: targetVer,
      });
      await store.stageAndSyncEnvelope(stagedRef, targetEnvelope, computedDigest, this._crypto);
      const published = await this.publishEnvelopeUpgradeLocked({
        targetEnvelope,
        targetEnvelopeDigest: computedDigest,
        targetEnvelopeRef: stagedRef,
        envelopeStore: store,
      });
      const retired = await this.retireLegacyAcrossBothSlotsLocked({
        envelopeStore: store,
        committedEnvelopeRef: stagedRef,
        legacyEnvelopeRef: resolvedLegacyRef,
      });
      return Object.freeze({
        published,
        retired,
        committedEnvelopeDigest: computedDigest,
        committedEnvelopeRef: retired.committedEnvelopeRef,
        minEnvelopeVersion: retired.minEnvelopeVersion,
        bothSlotsLegacyFree: retired.bothSlotsLegacyFree,
        logicalRetirementOnly: true,
        opfsRemovalPhysicalErasureCredit: false,
        wholeStoreFreshness: NON_UPGRADABLE_BOUNDARIES.whole_store_freshness,
        wholeStoreFreshnessBoundary: "WasmSign049WholeStoreFreshnessBoundary",
        closesWasmSign049: false,
        freshnessBoundaryNote: WAL_FRESHNESS_BOUNDARY_NOTE,
      });
    });
  }

  async reserveAttemptLocked({ requestId, inputDigest, keyId, epoch, keyBindingDigest, envelopeStore = null }) {
    return this._appendTransitionLocked(
      (state) => {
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
      },
      { envelopeStore: envelopeStore ?? this._envelopeStore }
    );
  }

  async commitCompletedLocked({
    requestId,
    inputDigest,
    reservedAttemptCounter,
    cleanupReceipt,
    envelopeStore = null,
  }) {
    if (!cleanupReceipt || cleanupReceipt.preFallbackSecretOr !== 0 || cleanupReceipt.fullMemoryOr !== 0) {
      throw new SigningError(
        ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
        "Refusing to commit Completed WAL record without verified zero-readback CleanupReceipt"
      );
    }
    return this._appendTransitionLocked(
      (state) => {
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
      },
      { envelopeStore: envelopeStore ?? this._envelopeStore }
    );
  }

  async activateEnrollment({ keyId, epoch, keyBindingDigest, envelopeStore = null }) {
    return this.withExclusiveVaultLock(() =>
      this._appendTransitionLocked(
        (state) => {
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
        },
        { envelopeStore: envelopeStore ?? this._envelopeStore }
      )
    );
  }

  async flushRevocation({ keyId, epoch, envelopeStore = null }) {
    return this.withExclusiveVaultLock(() =>
      this._appendTransitionLocked(
        (state) => {
          if (state.latest.keyId !== keyId || state.latest.epoch !== epoch) {
            throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "Revocation keyId/epoch mismatch");
          }
          return {
            state: WalRecordState.Revoked,
          };
        },
        { envelopeStore: envelopeStore ?? this._envelopeStore }
      )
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
