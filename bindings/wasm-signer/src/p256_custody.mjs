// WebCrypto P-256 non-extractable key custody, IndexedDB handle storage,
// fresh-worker reopen & internal challenge verification before journal activation,
// preimage-only signing, and revoke-before-delete ordering (WASM-SIGN-003, 004, 005, 046).

import {
  CustodyMode,
  ErrorCode,
  KeyAlgorithm,
  SigningError,
  SigningProfile,
  bytesToHex,
  constantTimeEqual,
  toUint8Array,
} from "./types.mjs";
import { generateRandomId128, sha256 } from "./framing.mjs";
import { WalRecordState } from "./opfs_wal.mjs";

const TEXT_ENCODER = new TextEncoder();
const P256_DB_NAME = "selune-wasm-signer-p256-handles-v1";
const P256_STORE_NAME = "p256_identities";

function openP256Db(idbFactory) {
  return new Promise((resolve, reject) => {
    const req = idbFactory.open(P256_DB_NAME, 1);
    req.onupgradeneeded = () => {
      const db = req.result;
      if (!db.objectStoreNames.contains(P256_STORE_NAME)) {
        db.createObjectStore(P256_STORE_NAME);
      }
    };
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(new SigningError(ErrorCode.ERR_STORAGE_FAILURE, "Failed to open P-256 IndexedDB"));
  });
}

function idbTxGet(db, key) {
  return new Promise((resolve, reject) => {
    const tx = db.transaction(P256_STORE_NAME, "readonly");
    const req = tx.objectStore(P256_STORE_NAME).get(key);
    req.onsuccess = () => resolve(req.result ?? null);
    req.onerror = () => reject(new SigningError(ErrorCode.ERR_STORAGE_FAILURE, "P-256 IndexedDB get failed"));
  });
}

function idbTxPut(db, key, value) {
  return new Promise((resolve, reject) => {
    const tx = db.transaction(P256_STORE_NAME, "readwrite");
    tx.objectStore(P256_STORE_NAME).put(value, key);
    tx.oncomplete = () => resolve(true);
    tx.onerror = () => reject(new SigningError(ErrorCode.ERR_STORAGE_FAILURE, "P-256 IndexedDB put failed"));
    tx.onabort = () => reject(new SigningError(ErrorCode.ERR_STORAGE_FAILURE, "P-256 IndexedDB put aborted"));
  });
}

function idbTxDelete(db, key) {
  return new Promise((resolve, reject) => {
    const tx = db.transaction(P256_STORE_NAME, "readwrite");
    tx.objectStore(P256_STORE_NAME).delete(key);
    tx.oncomplete = () => resolve(true);
    tx.onerror = () => reject(new SigningError(ErrorCode.ERR_STORAGE_FAILURE, "P-256 IndexedDB delete failed"));
  });
}

export class IndexedDbP256HandleStore {
  constructor(idbFactory = globalThis.indexedDB) {
    this._idb = idbFactory;
  }

  _recordKey(vaultId, keyId) {
    return `${vaultId}:${keyId}`;
  }

  async putIdentity(record) {
    if (!this._idb) {
      throw new SigningError(ErrorCode.ERR_STORAGE_FAILURE, "IndexedDB unavailable for P-256 handle storage");
    }
    const db = await openP256Db(this._idb);
    try {
      await idbTxPut(db, this._recordKey(record.vaultId, record.keyId), record);
    } finally {
      db.close();
    }
  }

  async getIdentity(vaultId, keyId) {
    if (!this._idb) {
      throw new SigningError(ErrorCode.ERR_STORAGE_FAILURE, "IndexedDB unavailable for P-256 handle storage");
    }
    const db = await openP256Db(this._idb);
    try {
      return await idbTxGet(db, this._recordKey(vaultId, keyId));
    } finally {
      db.close();
    }
  }

  async deleteIdentity(vaultId, keyId) {
    if (!this._idb) {
      throw new SigningError(ErrorCode.ERR_STORAGE_FAILURE, "IndexedDB unavailable for P-256 handle storage");
    }
    const db = await openP256Db(this._idb);
    try {
      await idbTxDelete(db, this._recordKey(vaultId, keyId));
    } finally {
      db.close();
    }
  }
}

export class InMemoryP256HandleStore {
  constructor() {
    this._records = new Map();
  }

  _recordKey(vaultId, keyId) {
    return `${vaultId}:${keyId}`;
  }

  async putIdentity(record) {
    this._records.set(this._recordKey(record.vaultId, record.keyId), { ...record });
  }

  async getIdentity(vaultId, keyId) {
    return this._records.get(this._recordKey(vaultId, keyId)) ?? null;
  }

  async deleteIdentity(vaultId, keyId) {
    this._records.delete(this._recordKey(vaultId, keyId));
  }
}

export function validateP256PrivateKeyHandle(privateKey) {
  if (!privateKey || typeof privateKey !== "object") {
    throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "Missing P-256 private CryptoKey handle");
  }
  if (privateKey.type !== "private") {
    throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, `Expected private CryptoKey, got ${String(privateKey.type)}`);
  }
  if (privateKey.extractable !== false) {
    throw new SigningError(
      ErrorCode.ERR_P256_EXTRACTABLE_KEY,
      "P-256 private key MUST be non-extractable (extractable === false)"
    );
  }
  if (privateKey.algorithm?.name !== "ECDSA" || privateKey.algorithm?.namedCurve !== "P-256") {
    throw new SigningError(
      ErrorCode.ERR_KEY_MISMATCH,
      `Unexpected P-256 key algorithm: ${JSON.stringify(privateKey.algorithm)}`
    );
  }
  const usages = Array.isArray(privateKey.usages) ? privateKey.usages : [];
  if (usages.length !== 1 || usages[0] !== "sign") {
    throw new SigningError(
      ErrorCode.ERR_KEY_MISMATCH,
      `P-256 private key must have exact usages ['sign'], got ${JSON.stringify(usages)}`
    );
  }
  return true;
}

export async function generateNonExtractableP256KeyPair(cryptoObj = globalThis.crypto) {
  if (!cryptoObj?.subtle) {
    throw new SigningError(ErrorCode.ERR_UNSUPPORTED_TARGET, "WebCrypto SubtleCrypto unavailable");
  }
  const keyPair = await cryptoObj.subtle.generateKey(
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["sign", "verify"]
  );
  validateP256PrivateKeyHandle(keyPair.privateKey);
  if (keyPair.publicKey?.type !== "public" || keyPair.publicKey.algorithm?.namedCurve !== "P-256") {
    throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "Generated P-256 public key failed validation");
  }

  const rawPubBuf = await cryptoObj.subtle.exportKey("raw", keyPair.publicKey);
  const publicKeyRaw65 = new Uint8Array(rawPubBuf);
  if (publicKeyRaw65.byteLength !== 65 || publicKeyRaw65[0] !== 0x04) {
    throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "Exported P-256 public key is not 65-byte uncompressed SEC1");
  }
  const publicKeyHex = bytesToHex(publicKeyRaw65);
  const publicKeyDigestHex = bytesToHex(await sha256(publicKeyRaw65, cryptoObj));

  return {
    privateKey: keyPair.privateKey,
    publicKey: keyPair.publicKey,
    publicKeyRaw65,
    publicKeyHex,
    publicKeyDigestHex,
  };
}

export async function assertP256PrivateKeyNotExportable(privateKey, cryptoObj = globalThis.crypto) {
  let exportRejected = false;
  try {
    await cryptoObj.subtle.exportKey("pkcs8", privateKey);
  } catch {
    exportRejected = true;
  }
  if (!exportRejected) {
    throw new SigningError(ErrorCode.ERR_P256_EXTRACTABLE_KEY, "P-256 private key exportKey unexpectedly succeeded!");
  }

  let wrapRejected = false;
  try {
    const tempWrapKey = await cryptoObj.subtle.generateKey(
      { name: "AES-GCM", length: 256 },
      false,
      ["wrapKey", "unwrapKey"]
    );
    const iv = new Uint8Array(12);
    cryptoObj.getRandomValues(iv);
    await cryptoObj.subtle.wrapKey("pkcs8", privateKey, tempWrapKey, { name: "AES-GCM", iv });
  } catch {
    wrapRejected = true;
  }
  if (!wrapRejected) {
    throw new SigningError(ErrorCode.ERR_P256_EXTRACTABLE_KEY, "P-256 private key wrapKey unexpectedly succeeded!");
  }
  return { exportRejected: true, wrapRejected: true };
}

// Reopen and independently challenge-verify a stored P-256 identity inside a fresh worker context.
// The internal challenge signature NEVER leaves the signer!
export async function verifyReopenedP256Identity({
  vaultId,
  keyId,
  epoch,
  expectedPublicKeyHex,
  expectedPublicKeyDigestHex,
  handleStore,
  wal,
  cryptoObj = globalThis.crypto,
}) {
  const stored = await handleStore.getIdentity(vaultId, keyId);
  if (!stored) {
    throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, `P-256 handle missing in IndexedDB for ${vaultId}:${keyId}`);
  }
  if (stored.vaultId !== vaultId || stored.keyId !== keyId || stored.epoch !== epoch) {
    throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "Stored P-256 metadata mismatch on reopen");
  }
  validateP256PrivateKeyHandle(stored.privateKey);
  if (stored.publicKeyHex !== expectedPublicKeyHex || stored.publicKeyDigestHex !== expectedPublicKeyDigestHex) {
    throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "Stored P-256 public key does not match enrollment record");
  }

  const rawPub = new Uint8Array(await cryptoObj.subtle.exportKey("raw", stored.publicKey));
  if (bytesToHex(rawPub) !== expectedPublicKeyHex) {
    throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "Stored P-256 publicKey CryptoKey does not match saved raw bytes");
  }

  // Build fresh domain-separated internal enrollment challenge (never leaves signer!)
  const challengeNonce = generateRandomId128(cryptoObj);
  const challengePreimage = TEXT_ENCODER.encode(
    `SELUNE-P256-ENROLL-CHALLENGE-V1|${vaultId}|${keyId}|${epoch}|${challengeNonce}`
  );
  const challengeDigestHex = bytesToHex(await sha256(challengePreimage, cryptoObj));

  // Verify WAL holds InactiveEnrollment matching this identity and reserve internal challenge check under exclusive lock
  await wal.withExclusiveVaultLock(async () => {
    const recovered = await wal._recoverLocked();
    if (recovered.latest.state !== WalRecordState.InactiveEnrollment) {
      throw new SigningError(
        ErrorCode.ERR_KEY_NOT_ACTIVE,
        `Expected InactiveEnrollment before reopen challenge, got ${recovered.latest.state}`
      );
    }
    if (recovered.latest.keyBindingDigest !== expectedPublicKeyDigestHex) {
      throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "WAL keyBindingDigest mismatch during reopen challenge");
    }

    const rawSigBuf = await cryptoObj.subtle.sign(
      { name: "ECDSA", hash: "SHA-256" },
      stored.privateKey,
      challengePreimage
    );
    const sigBytes = new Uint8Array(rawSigBuf);
    if (sigBytes.byteLength !== 64) {
      throw new SigningError(ErrorCode.ERR_VERIFY_FAILED, "WebCrypto P-256 challenge signature not 64-byte P1363");
    }

    const importedVerifyKey = await cryptoObj.subtle.importKey(
      "raw",
      rawPub,
      { name: "ECDSA", namedCurve: "P-256" },
      false,
      ["verify"]
    );
    const verified = await cryptoObj.subtle.verify(
      { name: "ECDSA", hash: "SHA-256" },
      importedVerifyKey,
      sigBytes,
      challengePreimage
    );
    // Zero local copy of internal challenge signature immediately (never returns to caller)
    sigBytes.fill(0);
    if (!verified) {
      throw new SigningError(ErrorCode.ERR_VERIFY_FAILED, "P-256 reopen challenge verification failed");
    }
  });

  return {
    verified: true,
    challengeDigestHex,
    challengeSignatureLeaked: false,
    publicKeyHex: expectedPublicKeyHex,
    publicKeyDigestHex: expectedPublicKeyDigestHex,
  };
}

// Persistent P-256 enrollment sequence (WASM-SIGN-003, 004):
// 1. Flush InactiveEnrollment record in OPFS WAL.
// 2. Store opaque CryptoKey handle + canonical public key in ONE IndexedDB transaction.
// 3. Reopen & verify challenge in a FRESH dedicated worker context.
// 4. Activate identity in OPFS WAL ONLY after reopen check and worker cleanup pass!
export async function enrollPersistentP256Identity({
  vaultId,
  keyId,
  epoch = 1,
  wal,
  handleStore,
  runFreshReopenWorker,
  cryptoObj = globalThis.crypto,
}) {
  // Generate key pair
  const generated = await generateNonExtractableP256KeyPair(cryptoObj);
  const nonExtractableCheck = await assertP256PrivateKeyNotExportable(generated.privateKey, cryptoObj);

  // Step 1: Flush InactiveEnrollment record in OPFS WAL
  await wal.initializeVault({
    keyId,
    epoch,
    keyBindingDigest: generated.publicKeyDigestHex,
    initialState: WalRecordState.InactiveEnrollment,
  });

  // Step 2: Store opaque CryptoKey handle + canonical public key in ONE IndexedDB transaction
  await handleStore.putIdentity({
    vaultId,
    keyId,
    epoch,
    algorithm: KeyAlgorithm.P256Ecdsa,
    privateKey: generated.privateKey,
    publicKey: generated.publicKey,
    publicKeyHex: generated.publicKeyHex,
    publicKeyDigestHex: generated.publicKeyDigestHex,
    createdAt: new Date().toISOString(),
  });

  // Step 3: Spawn fresh dedicated enrollment worker in same storage bucket to reopen & verify challenge
  const reopenResult =
    typeof runFreshReopenWorker === "function"
      ? await runFreshReopenWorker({
          vaultId,
          keyId,
          epoch,
          expectedPublicKeyHex: generated.publicKeyHex,
          expectedPublicKeyDigestHex: generated.publicKeyDigestHex,
        })
      : await verifyReopenedP256Identity({
          vaultId,
          keyId,
          epoch,
          expectedPublicKeyHex: generated.publicKeyHex,
          expectedPublicKeyDigestHex: generated.publicKeyDigestHex,
          handleStore,
          wal,
          cryptoObj,
        });

  if (!reopenResult?.verified) {
    throw new SigningError(
      ErrorCode.ERR_KEY_NOT_ACTIVE,
      "P-256 fresh-worker reopen challenge failed; enrollment remains InactiveEnrollment"
    );
  }

  // Step 4: Activate identity in OPFS WAL ONLY after reopen check & fresh worker cleanup passed
  const activation = await wal.activateEnrollment({
    keyId,
    epoch,
    keyBindingDigest: generated.publicKeyDigestHex,
  });

  const registeredKey = Object.freeze({
    vaultId,
    keyId,
    epoch,
    algorithm: KeyAlgorithm.P256Ecdsa,
    publicKeyHex: generated.publicKeyHex,
    publicKeyDigestHex: generated.publicKeyDigestHex,
    allowedProfiles: Object.freeze([
      SigningProfile.P256TranscriptP1363,
      SigningProfile.P256TranscriptStrictDer,
    ]),
    custodyMode: CustodyMode.PersistentOpfs,
    active: true,
    revoked: false,
  });

  return {
    registeredKey,
    nonExtractableCheck,
    reopenResult,
    walActivationGeneration: activation.record.generation.toString(),
  };
}

// Revocation ordering (WASM-SIGN-046):
// Flush OPFS journal revocation BEFORE deleting the IndexedDB private handle!
export async function revokePersistentP256Identity({
  vaultId,
  keyId,
  epoch,
  wal,
  handleStore,
  simulateCrashAfterJournalFlush = false,
}) {
  const revokedWal = await wal.flushRevocation({ keyId, epoch });
  if (simulateCrashAfterJournalFlush) {
    return {
      journalRevoked: true,
      idbDeleted: false,
      orphanHandleRemaining: true,
      walRevocationGeneration: revokedWal.record.generation.toString(),
    };
  }
  await handleStore.deleteIdentity(vaultId, keyId);
  return {
    journalRevoked: true,
    idbDeleted: true,
    orphanHandleRemaining: false,
    walRevocationGeneration: revokedWal.record.generation.toString(),
  };
}

// Sign canonical P-256 message preimage ONLY (reject raw-digest/prehash requests: WASM-SIGN-005)
export async function signP256PreimageWithWebCrypto({
  privateKey,
  canonicalTranscriptBytes,
  prehashAuthorized = false,
  cryptoObj = globalThis.crypto,
}) {
  if (prehashAuthorized) {
    throw new SigningError(
      ErrorCode.ERR_UNAUTHORIZED_PREHASH,
      "WebCrypto P-256 refuses prehashed/raw-digest signing; canonical preimage required"
    );
  }
  validateP256PrivateKeyHandle(privateKey);
  const preimage = toUint8Array(canonicalTranscriptBytes, "canonicalTranscriptBytes");
  const sigBuf = await cryptoObj.subtle.sign(
    { name: "ECDSA", hash: "SHA-256" },
    privateKey,
    preimage
  );
  const p1363 = new Uint8Array(sigBuf);
  if (p1363.byteLength !== 64) {
    throw new SigningError(ErrorCode.ERR_ENCODING_FAILED, `Expected 64-byte P1363 WebCrypto P-256 signature, got ${p1363.byteLength}`);
  }
  return p1363;
}

export async function verifyP256SignatureWithWebCrypto({
  publicKeyRaw65,
  p1363Sig64,
  canonicalTranscriptBytes,
  cryptoObj = globalThis.crypto,
}) {
  const pub = toUint8Array(publicKeyRaw65, "publicKeyRaw65");
  const sig = toUint8Array(p1363Sig64, "p1363Sig64");
  const msg = toUint8Array(canonicalTranscriptBytes, "canonicalTranscriptBytes");
  if (pub.byteLength !== 65 || sig.byteLength !== 64) {
    return false;
  }
  const verifyKey = await cryptoObj.subtle.importKey(
    "raw",
    pub,
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["verify"]
  );
  return cryptoObj.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, verifyKey, sig, msg);
}

export function p1363Equal(a, b) {
  return constantTimeEqual(a, b);
}
