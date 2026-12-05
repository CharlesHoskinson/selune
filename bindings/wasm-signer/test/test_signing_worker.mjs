// TEST-ONLY Dedicated Worker for Playwright E2E WAL fault injection, contention tests,
// and omitted-wipe mutant negative controls.
// Strictly excluded from production src/ and dist/ runtime modules.

import {
  CustodyMode,
  ErrorCode,
  SigningError,
  hexToBytes,
} from "../src/types.mjs";
import { executeSingleSigningAttempt } from "../src/signing_core.mjs";
import { generateRandomId128 } from "../src/framing.mjs";
import {
  IndexedDbJournalKeyStore,
  OpfsDualSlotWal,
  OpfsSyncSlotBackend,
  WalRecordState,
  encodeAuthenticatedWalRecord,
} from "../src/opfs_wal.mjs";
import { IndexedDbP256HandleStore } from "../src/p256_custody.mjs";
import { instantiateTestWasmSigner } from "./test_wasm_loader.mjs";

let attemptConsumed = false;
let workerId = `test-worker-${generateRandomId128(self.crypto).slice(0, 16)}`;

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
    if (msg.type === "wal_init") {
      const wal = makeBrowserWal(msg.vaultId);
      const res = await wal.initializeVault({
        keyId: msg.keyId,
        epoch: msg.epoch ?? 1,
        keyBindingDigest: msg.keyBindingDigest,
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

    if (msg.type === "sign_once_fault") {
      if (attemptConsumed) {
        throw new SigningError(
          ErrorCode.ERR_SINGLE_ATTEMPT_VIOLATION,
          "Test worker refuses second signing request",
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

      const useOmittedWipeMutant = msg.testFaultInjection === "omitted_wipe_mutant";
      const simulateDeathBeforeCleanup = msg.testFaultInjection === "die_before_cleanup";
      const baseCrypto = self.crypto;
      const effectiveCrypto = msg.injectedEntropy256
        ? {
            subtle: baseCrypto.subtle,
            getRandomValues(arr) {
              if (arr.byteLength === 256) {
                arr.set(new Uint8Array(msg.injectedEntropy256));
                return arr;
              }
              return baseCrypto.getRandomValues(arr);
            },
          }
        : baseCrypto;
      const effectiveWasmLoader = async (opts) => {
        const inst = await instantiateTestWasmSigner({ ...opts, useOmittedWipeMutant });
        if (!simulateDeathBeforeCleanup) return inst;
        return {
          ...inst,
          exports: {
            ...inst.exports,
            ws_clear() {
              self.close();
              throw new SigningError(
                ErrorCode.ERR_WORKER_DIED,
                "Simulated worker death before cleanup acknowledgment",
                { requestId: msg.requestId ?? null }
              );
            },
          },
        };
      };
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
        wasmLoader: effectiveWasmLoader,
        cryptoObj: effectiveCrypto,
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

    throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, `Unknown test worker message type: ${String(msg.type)}`);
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
