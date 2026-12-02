// Fresh Dedicated Enrollment Worker for WebCrypto P-256 key generation and
// independent reopen + challenge verification in the same storage bucket (WASM-SIGN-003, 004).

import {
  IndexedDbP256HandleStore,
  assertP256PrivateKeyNotExportable,
  generateNonExtractableP256KeyPair,
  verifyReopenedP256Identity,
} from "./p256_custody.mjs";
import {
  IndexedDbJournalKeyStore,
  OpfsDualSlotWal,
  OpfsSyncSlotBackend,
  WalRecordState,
} from "./opfs_wal.mjs";
import { ErrorCode, SigningError } from "./types.mjs";
import {
  ATTESTED_WASM_SHA256,
  ATTESTED_WORKER_BUNDLE_SHA256,
} from "../dist/worker_bundle_pin.mjs";

let handledOnce = false;

function buildEnrollWorkerAttestation() {
  return Object.freeze({
    workerBundleSha256: ATTESTED_WORKER_BUNDLE_SHA256,
    wasmSha256: ATTESTED_WASM_SHA256,
    workerScriptUrl: String(self.location?.href ?? ""),
  });
}

self.addEventListener("message", async (event) => {
  const msg = event.data ?? {};
  try {
    if (handledOnce) {
      throw new SigningError(ErrorCode.ERR_SINGLE_ATTEMPT_VIOLATION, "Enrollment worker is single-use");
    }
    handledOnce = true;

    if (msg.action === "generate_and_persist_inactive") {
      const { vaultId, keyId, epoch = 1 } = msg;
      const generated = await generateNonExtractableP256KeyPair(self.crypto);
      const nonExtractableCheck = await assertP256PrivateKeyNotExportable(generated.privateKey, self.crypto);

      const wal = new OpfsDualSlotWal({
        vaultId,
        slotBackend: new OpfsSyncSlotBackend(vaultId, self.navigator.storage),
        keyStore: new IndexedDbJournalKeyStore(self.indexedDB, self.crypto),
        locksManager: self.navigator.locks,
        cryptoObj: self.crypto,
      });
      await wal.initializeVault({
        keyId,
        epoch,
        keyBindingDigest: generated.publicKeyDigestHex,
        initialState: WalRecordState.InactiveEnrollment,
      });

      const handleStore = new IndexedDbP256HandleStore(self.indexedDB);
      await handleStore.putIdentity({
        vaultId,
        keyId,
        epoch,
        algorithm: "P256Ecdsa",
        privateKey: generated.privateKey,
        publicKey: generated.publicKey,
        publicKeyHex: generated.publicKeyHex,
        publicKeyDigestHex: generated.publicKeyDigestHex,
        createdAt: new Date().toISOString(),
      });

      self.postMessage({
        ok: true,
        action: msg.action,
        publicKeyHex: generated.publicKeyHex,
        publicKeyDigestHex: generated.publicKeyDigestHex,
        nonExtractableCheck,
        workerAttestation: buildEnrollWorkerAttestation(),
      });
      return;
    }

    if (msg.action === "reopen_and_verify_challenge") {
      const { vaultId, keyId, epoch = 1, expectedPublicKeyHex, expectedPublicKeyDigestHex } = msg;
      const wal = new OpfsDualSlotWal({
        vaultId,
        slotBackend: new OpfsSyncSlotBackend(vaultId, self.navigator.storage),
        keyStore: new IndexedDbJournalKeyStore(self.indexedDB, self.crypto),
        locksManager: self.navigator.locks,
        cryptoObj: self.crypto,
      });
      const handleStore = new IndexedDbP256HandleStore(self.indexedDB);
      const result = await verifyReopenedP256Identity({
        vaultId,
        keyId,
        epoch,
        expectedPublicKeyHex,
        expectedPublicKeyDigestHex,
        handleStore,
        wal,
        cryptoObj: self.crypto,
      });
      self.postMessage({
        ok: true,
        action: msg.action,
        reopenResult: result,
        workerAttestation: buildEnrollWorkerAttestation(),
      });
      return;
    }

    if (msg.action === "activate_enrollment") {
      const { vaultId, keyId, epoch = 1, keyBindingDigest } = msg;
      const wal = new OpfsDualSlotWal({
        vaultId,
        slotBackend: new OpfsSyncSlotBackend(vaultId, self.navigator.storage),
        keyStore: new IndexedDbJournalKeyStore(self.indexedDB, self.crypto),
        locksManager: self.navigator.locks,
        cryptoObj: self.crypto,
      });
      const activation = await wal.activateEnrollment({ keyId, epoch, keyBindingDigest });
      self.postMessage({
        ok: true,
        action: msg.action,
        generation: activation.record.generation.toString(),
        workerAttestation: buildEnrollWorkerAttestation(),
      });
      return;
    }

    if (msg.action === "revoke_before_delete") {
      const { vaultId, keyId, epoch = 1, simulateCrashAfterJournalFlush = false } = msg;
      const wal = new OpfsDualSlotWal({
        vaultId,
        slotBackend: new OpfsSyncSlotBackend(vaultId, self.navigator.storage),
        keyStore: new IndexedDbJournalKeyStore(self.indexedDB, self.crypto),
        locksManager: self.navigator.locks,
        cryptoObj: self.crypto,
      });
      const handleStore = new IndexedDbP256HandleStore(self.indexedDB);
      const revokedWal = await wal.flushRevocation({ keyId, epoch });
      if (!simulateCrashAfterJournalFlush) {
        await handleStore.deleteIdentity(vaultId, keyId);
      }
      self.postMessage({
        ok: true,
        action: msg.action,
        journalRevoked: true,
        idbDeleted: !simulateCrashAfterJournalFlush,
        walRevocationGeneration: revokedWal.record.generation.toString(),
        workerAttestation: buildEnrollWorkerAttestation(),
      });
      return;
    }

    throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, `Unknown enrollment worker action: ${String(msg.action)}`);
  } catch (err) {
    self.postMessage({
      ok: false,
      code: err?.code ?? ErrorCode.ERR_STORAGE_FAILURE,
      message: String(err?.message ?? err),
    });
  }
});
