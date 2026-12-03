// Production One-Shot Dedicated Signing Worker (type="module").
// Loads ONLY pinned embedded MoonBit production Wasm bytes (zero network requests under
// connect-src 'none'), enforces single-attempt worker lifetime, runs live capability probes
// (skipping OPFS completely for EphemeralSessionMode), and executes OPFS A/B WAL +
// Web Locks + WebCrypto P-256 + linear-memory Wasm signing + wipe checks.
//
// Strictly excludes ALL test/fault-injection, raw WAL slot mutation, and mutant-loader hooks.

import {
  CustodyMode,
  ErrorCode,
  SigningError,
  hexToBytes,
} from "./types.mjs";
import { executeSingleSigningAttempt } from "./signing_core.mjs";
import { generateRandomId128 } from "./framing.mjs";
import { compilePinnedWasmModule } from "./wasm_loader.mjs";
import { WASM_SHA256 } from "../dist/wasm_bytes.mjs";
import {
  ATTESTED_WASM_SHA256,
  ATTESTED_WORKER_BUNDLE_SHA256,
} from "../dist/worker_bundle_pin.mjs";
import {
  IndexedDbJournalKeyStore,
  OpfsDualSlotWal,
  OpfsSyncSlotBackend,
} from "./opfs_wal.mjs";
import { IndexedDbP256HandleStore } from "./p256_custody.mjs";

const ALLOWED_SIGN_ONCE_MSG_KEYS = new Set([
  "type",
  "workerId",
  "requestId",
  "inputDigestHex",
  "custodyMode",
  "profile",
  "canonicalInputBytes",
  "canonicalInputHex",
  "prehashAuthorized",
  "keyId",
  "keyEpoch",
  "vaultId",
  "publicKeyHex",
  "keyBindingDigest",
  "secp256k1Envelope",
  "wrappingKey",
  "compiledModule",
  "compiledWasmSha256",
  "wasmBytes",
]);

let attemptConsumed = false;
// Worker identifier uses CSPRNG (`self.crypto.getRandomValues` via generateRandomId128,
// rejecting all-zero/all-ff), kept strictly separate from request/attempt tokens (`W-04`).
let workerId = `worker-${generateRandomId128(self.crypto).slice(0, 16)}`;
// Zero-secret standby cache: holds ONLY the immutable compiled WebAssembly.Module
// (zero linear memory, zero WebAssembly.Instance, zero key material or secret state).
let preloadedWasmModule = null;
let preloadedWasmSha256 = null;

function buildWorkerAttestation() {
  if (ATTESTED_WASM_SHA256 !== WASM_SHA256) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `Worker bundle pin Wasm SHA-256 mismatch: pin=${ATTESTED_WASM_SHA256}, embedded=${WASM_SHA256}`
    );
  }
  return Object.freeze({
    workerBundleSha256: ATTESTED_WORKER_BUNDLE_SHA256,
    wasmSha256: WASM_SHA256,
    workerScriptUrl: String(self.location?.href ?? ""),
  });
}

async function runWorkerCapabilityProbe({ skipOpfsProbe = false } = {}) {
  let opfsSyncAccessHandle = false;
  if (!skipOpfsProbe) {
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

  return {
    available: true,
    workerId,
    isSecureContext: Boolean(self.isSecureContext),
    crossOriginIsolated: Boolean(self.crossOriginIsolated),
    opfsSyncAccessHandle,
    opfsProbed: !skipOpfsProbe,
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
    if (msg.type === "warmup") {
      if (attemptConsumed) {
        throw new SigningError(
          ErrorCode.ERR_SINGLE_ATTEMPT_VIOLATION,
          "Dedicated signing worker refuses warmup after attempt consumption"
        );
      }
      if (msg.compiledModule !== undefined && msg.compiledModule !== null) {
        throw new SigningError(
          ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
          "Standby warmup refuses caller-supplied compiledModule; worker must verify pinned bytes locally"
        );
      }
      if (
        msg.compiledWasmSha256 !== undefined &&
        msg.compiledWasmSha256 !== null &&
        msg.compiledWasmSha256 !== WASM_SHA256
      ) {
        throw new SigningError(
          ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
          `Standby warmup Wasm SHA-256 mismatch: expected ${WASM_SHA256}, got ${String(msg.compiledWasmSha256)}`
        );
      }
      // Worker-owned byte-bound compilation: hash pinned bytes locally via WebCrypto
      // inside this worker and compile our own WebAssembly.Module before sign_once.
      const compiled = await compilePinnedWasmModule({
        wasmBytes: msg.wasmBytes ?? null,
        cryptoObj: self.crypto,
      });
      if (!attemptConsumed) {
        preloadedWasmModule = compiled.module;
        preloadedWasmSha256 = compiled.wasmSha256;
      }
      self.postMessage({
        ok: true,
        type: "warmup_result",
        ready: !attemptConsumed,
        hasSecretState: false,
        attemptConsumed,
        hasCompiledModule: preloadedWasmModule instanceof WebAssembly.Module,
        workerAttestation: buildWorkerAttestation(),
      });
      return;
    }

    if (msg.type === "probe") {
      const probe = await runWorkerCapabilityProbe({
        skipOpfsProbe: Boolean(msg.skipOpfsProbe || msg.custodyMode === CustodyMode.EphemeralSessionMode),
      });
      self.postMessage({
        ok: true,
        type: "probe_result",
        probe,
        workerAttestation: buildWorkerAttestation(),
      });
      return;
    }

    if (msg.type === "sign_once") {
      for (const key of Object.keys(msg)) {
        if (!ALLOWED_SIGN_ONCE_MSG_KEYS.has(key)) {
          throw new SigningError(
            ErrorCode.ERR_INVALID_REQUEST,
            `Unsupported or removed sign_once worker field: ${key}`,
            { requestId: msg.requestId ?? null, details: { unknownKey: key } }
          );
        }
      }
      if (attemptConsumed) {
        throw new SigningError(
          ErrorCode.ERR_SINGLE_ATTEMPT_VIOLATION,
          "Dedicated signing worker refuses second signing request (single-attempt lifetime enforced)",
          { requestId: msg.requestId ?? null }
        );
      }
      attemptConsumed = true;
      if (msg.workerId) workerId = String(msg.workerId);

      // Strictly reject any caller-supplied compiledModule or raw wasmBytes on sign_once;
      // only the worker's own locally SHA-256-verified preloaded module (or fresh local
      // verification of embedded pinned bytes) is admitted.
      if (msg.compiledModule !== undefined && msg.compiledModule !== null) {
        preloadedWasmModule = null;
        preloadedWasmSha256 = null;
        throw new SigningError(
          ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
          "Worker sign_once refuses caller-supplied compiledModule without worker-local byte verification",
          { requestId: msg.requestId ?? null }
        );
      }
      if (
        msg.compiledWasmSha256 !== undefined &&
        msg.compiledWasmSha256 !== null &&
        msg.compiledWasmSha256 !== WASM_SHA256
      ) {
        preloadedWasmModule = null;
        preloadedWasmSha256 = null;
        throw new SigningError(
          ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
          `Worker sign_once Wasm SHA-256 mismatch: expected ${WASM_SHA256}, got ${String(msg.compiledWasmSha256)}`,
          { requestId: msg.requestId ?? null }
        );
      }
      if (msg.wasmBytes !== undefined && msg.wasmBytes !== null) {
        preloadedWasmModule = null;
        preloadedWasmSha256 = null;
        throw new SigningError(
          ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
          "Worker sign_once refuses caller-supplied wasmBytes",
          { requestId: msg.requestId ?? null }
        );
      }

      const compiledModule = preloadedWasmModule;
      const compiledWasmSha256 = preloadedWasmSha256;
      preloadedWasmModule = null;
      preloadedWasmSha256 = null;
      if (compiledModule !== null) {
        if (
          !(compiledModule instanceof WebAssembly.Module) ||
          typeof compiledWasmSha256 !== "string" ||
          compiledWasmSha256 !== WASM_SHA256
        ) {
          throw new SigningError(
            ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
            "Worker preloaded Wasm module failed provenance verification",
            { requestId: msg.requestId ?? null }
          );
        }
      }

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
        compiledModule,
        compiledWasmSha256,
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
        migratedEnvelope: res.migratedEnvelope ?? null,
        artifactKind: res.artifactKind,
        custodyMode: res.custodyMode,
        ephemeralReport: res.ephemeralReport,
        walCommit: res.walCommit,
        workerAttestation: buildWorkerAttestation(),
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
