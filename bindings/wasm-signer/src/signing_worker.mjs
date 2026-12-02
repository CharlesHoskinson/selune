// One-Shot Dedicated Signing Worker (type="module").
// Loads pinned embedded Wasm bytes (zero network requests under connect-src 'none'),
// enforces single-attempt worker lifetime, runs live capability probes, and executes
// OPFS A/B WAL + Web Locks + WebCrypto P-256 + linear-memory Wasm signing + wipe checks.

import {
  CustodyMode,
  ErrorCode,
  SigningError,
  hexToBytes,
} from "./types.mjs";
import { executeSingleSigningAttempt } from "./signing_core.mjs";
import {
  IndexedDbJournalKeyStore,
  OpfsDualSlotWal,
  OpfsSyncSlotBackend,
  WalRecordState,
  encodeAuthenticatedWalRecord,
} from "./opfs_wal.mjs";
import { IndexedDbP256HandleStore } from "./p256_custody.mjs";

let attemptConsumed = false;
let workerId = `worker-${Math.random().toString(16).slice(2, 10)}`;

async function runWorkerCapabilityProbe() {
  let opfsSyncAccessHandle = false;
  try {
    if (self.navigator?.storage && typeof self.navigator.storage.getDirectory === "function") {
      const root = await self.navigator.storage.getDirectory();
      const probeDir = await root.getDirectoryHandle("selune-probe", { create: true });
      const fh = await probeDir.getFileHandle("sync_probe.bin", { create: true });
      if (typeof fh.createSyncAccessHandle === "function") {
        const sh = await fh.createSyncAccessHandle();
        await sh.close();
        opfsSyncAccessHandle = true;
      }
    }
  } catch {
    opfsSyncAccessHandle = false;
  }

  let webCryptoP256 = false;
  try {
    if (self.crypto?.subtle) {
      const kp = await self.crypto.subtle.generateKey(
        { name: "ECDSA", namedCurve: "P-256" },
        false,
        ["sign", "verify"]
      );
      webCryptoP256 = kp.privateKey.extractable === false;
    }
  } catch {
    webCryptoP256 = false;
  }

  // Also test connect-src 'none' denial if requested
  return {
    available: true,
    workerId,
    isSecureContext: Boolean(self.isSecureContext),
    crossOriginIsolated: Boolean(self.crossOriginIsolated),
    opfsSyncAccessHandle,
    webLocks: Boolean(self.navigator?.locks && typeof self.navigator.locks.request === "function"),
    webCryptoP256,
  };
}

function makeBrowserWal(vaultId, lockTimeoutMs = 5000) {
  return new OpfsDualSlotWal({
    vaultId,
    slotBackend: new OpfsSyncSlotBackend(vaultId, self.navigator.storage),
    keyStore: new IndexedDbJournalKeyStore(self.indexedDB, self.crypto),
    locksManager: self.navigator.locks,
    cryptoObj: self.crypto,
    lockTimeoutMs,
  });
}

self.addEventListener("message", async (event) => {
  const msg = event.data ?? {};

  try {
    if (msg.type === "probe") {
      const probe = await runWorkerCapabilityProbe();
      self.postMessage({ ok: true, type: "probe_result", probe });
      return;
    }

    // Persistent vault administration & E2E fault-injection helpers (run under OPFS SyncAccessHandle in worker)
    if (msg.type === "wal_init") {
      const wal = makeBrowserWal(msg.vaultId);
      const res = await wal.initializeVault({
        keyId: msg.keyId,
        epoch: msg.epoch ?? 1,
        keyBindingDigest: msg.keyBindingDigest ?? "0".repeat(64),
        initialState: msg.initialState ?? WalRecordState.Active,
      });
      self.postMessage({
        ok: true,
        type: "wal_init_result",
        activeSlot: res.activeSlot,
        generation: res.record.generation.toString(),
        attemptCounter: res.record.attemptCounter.toString(),
      });
      return;
    }

    if (msg.type === "wal_recover") {
      const wal = makeBrowserWal(msg.vaultId);
      const res = await wal.recover({
        trustedMinGeneration: msg.trustedMinGeneration ? BigInt(msg.trustedMinGeneration) : undefined,
        trustedMinCounter: msg.trustedMinCounter ? BigInt(msg.trustedMinCounter) : undefined,
      });
      self.postMessage({
        ok: true,
        type: "wal_recover_result",
        activeSlot: res.activeSlot,
        inactiveSlot: res.inactiveSlot,
        state: res.latest.state,
        generation: res.latest.generation.toString(),
        attemptCounter: res.latest.attemptCounter.toString(),
        recoveredFromTornInactiveSlot: res.recoveredFromTornInactiveSlot,
        unresolvedReserved: res.unresolvedReserved,
        unresolvedRequestId: res.unresolvedRequestId,
        replayFenceIds: res.replayFenceIds,
        wholeStoreFreshness: res.wholeStoreFreshness,
      });
      return;
    }

    if (msg.type === "wal_dump_raw_slots") {
      const backend = new OpfsSyncSlotBackend(msg.vaultId, self.navigator.storage);
      const a = await backend.readSlot("A");
      const b = await backend.readSlot("B");
      self.postMessage({
        ok: true,
        type: "wal_dump_raw_slots_result",
        slotA: Array.from(a),
        slotB: Array.from(b),
      });
      return;
    }

    if (msg.type === "wal_write_raw_slot") {
      const backend = new OpfsSyncSlotBackend(msg.vaultId, self.navigator.storage);
      await backend.writeSlotAtomicFlush(msg.slotName, new Uint8Array(msg.bytes));
      self.postMessage({ ok: true, type: "wal_write_raw_slot_result" });
      return;
    }

    if (msg.type === "wal_inject_divergent_equal_gen") {
      const keyStore = new IndexedDbJournalKeyStore(self.indexedDB, self.crypto);
      const macKey = await keyStore.provisionKey(msg.vaultId);
      const backend = new OpfsSyncSlotBackend(msg.vaultId, self.navigator.storage);
      const rA = await encodeAuthenticatedWalRecord(
        {
          vaultId: msg.vaultId,
          keyId: "k-div",
          epoch: 1,
          generation: 2n,
          attemptCounter: 1n,
          prevRecordDigest: "0".repeat(64),
          requestId: "11".repeat(16),
          inputDigest: "aa".repeat(32),
          state: WalRecordState.Reserved,
          keyBindingDigest: "bb".repeat(32),
          replayFenceIds: [],
        },
        macKey,
        self.crypto
      );
      const rB = await encodeAuthenticatedWalRecord(
        {
          vaultId: msg.vaultId,
          keyId: "k-div",
          epoch: 1,
          generation: 2n,
          attemptCounter: 2n,
          prevRecordDigest: "0".repeat(64),
          requestId: "22".repeat(16),
          inputDigest: "cc".repeat(32),
          state: WalRecordState.Reserved,
          keyBindingDigest: "bb".repeat(32),
          replayFenceIds: [],
        },
        macKey,
        self.crypto
      );
      await backend.writeSlotAtomicFlush("A", rA.frame);
      await backend.writeSlotAtomicFlush("B", rB.frame);
      self.postMessage({ ok: true, type: "wal_inject_divergent_equal_gen_result" });
      return;
    }

    if (msg.type === "wal_hold_lock_contention") {
      const wal = makeBrowserWal(msg.vaultId, msg.lockTimeoutMs ?? 5000);
      const startedAt = performance.now();
      const result = await wal.withExclusiveVaultLock(async () => {
        const acquiredAt = performance.now();
        await new Promise((r) => setTimeout(r, msg.holdMs ?? 120));
        const releasedAt = performance.now();
        return { startedAt, acquiredAt, releasedAt, tag: msg.tag };
      });
      self.postMessage({ ok: true, type: "wal_hold_lock_contention_result", result });
      return;
    }

    if (msg.type === "sign_once") {
      if (attemptConsumed) {
        throw new SigningError(
          ErrorCode.ERR_SINGLE_ATTEMPT_VIOLATION,
          "Dedicated signing worker refuses second signing request (single-attempt lifetime enforced)",
          { requestId: msg.requestId ?? null }
        );
      }
      attemptConsumed = true;
      if (msg.workerId) workerId = String(msg.workerId);

      const custodyMode = msg.custodyMode ?? CustodyMode.PersistentOpfs;
      const isPersistent = custodyMode === CustodyMode.PersistentOpfs;

      const wal = isPersistent ? makeBrowserWal(msg.vaultId) : null;
      const p256HandleStore = isPersistent ? new IndexedDbP256HandleStore(self.indexedDB) : null;
      const canonicalInputBytes =
        msg.canonicalInputBytes instanceof Uint8Array
          ? msg.canonicalInputBytes
          : msg.canonicalInputHex
            ? hexToBytes(msg.canonicalInputHex, "canonicalInputHex")
            : new Uint8Array(msg.canonicalInputBytes ?? []);

      const res = await executeSingleSigningAttempt({
        workerId,
        requestId: msg.requestId,
        inputDigestHex: msg.inputDigestHex,
        custodyMode,
        profile: msg.profile,
        canonicalInputBytes,
        prehashAuthorized: Boolean(msg.prehashAuthorized),
        keyId: msg.keyId,
        keyEpoch: msg.keyEpoch,
        vaultId: msg.vaultId ?? null,
        publicKeyHex: msg.publicKeyHex ?? null,
        keyBindingDigest: msg.keyBindingDigest ?? null,
        p256HandleStore,
        secp256k1Envelope: msg.secp256k1Envelope ?? null,
        wrappingKey: msg.wrappingKey ?? null,
        wal,
        testFaultInjection: msg.testFaultInjection ?? null,
        injectedEntropy256: msg.injectedEntropy256 ? new Uint8Array(msg.injectedEntropy256) : null,
        onSimulateDeath: () => {
          // Immediately die without posting signature or cleanup receipt (WASM-SIGN-044)
          self.close();
        },
        cryptoObj: self.crypto,
      });

      self.postMessage({
        ok: true,
        type: "sign_once_result",
        requestId: res.requestId,
        signatureHex: res.signatureHex,
        signature: Array.from(res.signature),
        publicKeyHex: res.publicKeyHex,
        cleanupReceipt: res.cleanupReceipt,
        artifactKind: res.artifactKind,
        custodyMode: res.custodyMode,
        ephemeralReport: res.ephemeralReport,
        walCommit: res.walCommit,
      });
      return;
    }

    throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, `Unknown worker message type: ${String(msg.type)}`);
  } catch (err) {
    self.postMessage({
      ok: false,
      type: "worker_error",
      requestId: msg.requestId ?? null,
      code: err?.code ?? ErrorCode.ERR_WORKER_DIED,
      message: String(err?.message ?? err),
      details: err?.details ?? null,
    });
  }
});
