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
  NON_UPGRADABLE_BOUNDARIES,
  SigningError,
  bytesToHex,
  hexToBytes,
  isAllZero,
  zeroAndVerifyBuffer,
} from "./types.mjs";
import { executeSingleSigningAttempt } from "./signing_core.mjs";
import { generateRandomId128, sha256 } from "./framing.mjs";
import { compilePinnedWasmModule } from "./wasm_loader.mjs";
import { WASM_SHA256 } from "../dist/wasm_bytes.mjs";
import {
  ATTESTED_WASM_SHA256,
  ATTESTED_WORKER_BUNDLE_SHA256,
} from "../dist/worker_bundle_pin.mjs";
import {
  ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF,
  sealSecp256k1DirectPrfEnvelope,
} from "./envelope.mjs";
import {
  IndexedDbJournalKeyStore,
  OpfsDualSlotWal,
  OpfsEnvelopeStore,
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
  "rawPrfOutput",
  "verifiedPrfAssertion",
  "prfEvalInput",
  "prfEvalInputHex",
  "keySlot",
  "allowLegacyV1Migration",
  "legacyMigrationConsent",
  "v1OpenerCutoffEnforced",
  "committedEnvelopeRef",
  "legacyEnvelopeRef",
  "compiledModule",
  "compiledWasmSha256",
  "wasmBytes",
]);

const ALLOWED_ENROLL_DIRECT_PRF_MSG_KEYS = new Set([
  "type",
  "workerId",
  "requestId",
  "vaultId",
  "keyId",
  "epoch",
  "keySlot",
  "signingProfile",
  "curve",
  "algorithm",
  "publicKeyHex",
  "secretScalar32",
  "rawPrfOutput",
  "verifiedPrfAssertion",
  "prfEvalInput",
  "prfEvalInputHex",
  "committedEnvelopeRef",
  "recoveryRoutes",
]);

function extractRawSecretViewForCleanup(value) {
  if (value instanceof ArrayBuffer) {
    return value.byteLength > 0 ? new Uint8Array(value) : null;
  }
  if (value instanceof Uint8Array) {
    return value.buffer.byteLength > 0 ? value : null;
  }
  return null;
}

function adoptSingleOwnedSecret32(value, label, requestId = null) {
  if (typeof SharedArrayBuffer !== "undefined") {
    if (value instanceof SharedArrayBuffer || (ArrayBuffer.isView(value) && value.buffer instanceof SharedArrayBuffer)) {
      throw new SigningError(
        ErrorCode.ERR_WEBAUTHN_PRF_INVALID,
        `${label} refuses SharedArrayBuffer; requires a single owned 32-byte ArrayBuffer transfer`,
        { requestId }
      );
    }
  }
  let view = null;
  if (value instanceof ArrayBuffer) {
    if (value.byteLength !== 32) {
      throw new SigningError(
        ErrorCode.ERR_WEBAUTHN_PRF_INVALID,
        `${label} ArrayBuffer must be exactly 32 bytes, got ${value.byteLength}`,
        { requestId }
      );
    }
    view = new Uint8Array(value);
  } else if (value instanceof Uint8Array) {
    if (value.buffer.byteLength !== 32 || value.byteOffset !== 0 || value.byteLength !== 32) {
      throw new SigningError(
        ErrorCode.ERR_WEBAUTHN_PRF_INVALID,
        `${label} Uint8Array must exclusively own a 32-byte ArrayBuffer (zero-slice, zero-clone transfer)`,
        { requestId }
      );
    }
    view = value;
  } else {
    throw new SigningError(
      ErrorCode.ERR_WEBAUTHN_PRF_INVALID,
      `${label} requires a single owned 32-byte ArrayBuffer or Uint8Array`,
      { requestId }
    );
  }
  if (isAllZero(view)) {
    throw new SigningError(
      ErrorCode.ERR_WEBAUTHN_PRF_INVALID,
      `${label} must be 32 non-zero bytes`,
      { requestId }
    );
  }
  return view;
}

function assertWorkerVerifiedPrfAssertion(assertion, requestId = null) {
  if (!assertion || typeof assertion !== "object" || Array.isArray(assertion)) {
    throw new SigningError(
      ErrorCode.ERR_WEBAUTHN_FAILED,
      "Worker Direct-PRF delegation requires a verified WebAuthn assertion metadata object",
      { requestId }
    );
  }
  if (Object.prototype.hasOwnProperty.call(assertion, "prfOutput") && assertion.prfOutput !== undefined) {
    throw new SigningError(
      ErrorCode.ERR_WEBAUTHN_PRF_INVALID,
      "Worker Direct-PRF verifiedPrfAssertion must not embed raw prfOutput; use single owned rawPrfOutput transfer",
      { requestId }
    );
  }
  if (assertion.verified !== true || assertion.userPresent !== true || assertion.userVerified !== true) {
    throw new SigningError(
      ErrorCode.ERR_WEBAUTHN_FAILED,
      "Worker Direct-PRF delegation requires verified UP+UV WebAuthn assertion",
      { requestId }
    );
  }
  if (assertion.authenticatorKind === "physical" && assertion.signatureVerified !== true) {
    throw new SigningError(
      ErrorCode.ERR_WEBAUTHN_FAILED,
      "Worker physical Direct-PRF delegation requires signatureVerified=true",
      { requestId }
    );
  }
  return assertion;
}

function decodeOptionalPrfEvalInput(msg) {
  if (msg.prfEvalInput instanceof Uint8Array) {
    return msg.prfEvalInput;
  }
  if (msg.prfEvalInput instanceof ArrayBuffer) {
    return new Uint8Array(msg.prfEvalInput);
  }
  if (typeof msg.prfEvalInputHex === "string" && msg.prfEvalInputHex.length > 0) {
    return hexToBytes(msg.prfEvalInputHex, "prfEvalInputHex");
  }
  return null;
}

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

function makeBrowserWal(vaultId, lockTimeoutMs = 5000, envelopeStore = null) {
  const effectiveStore = envelopeStore ?? new OpfsEnvelopeStore(vaultId, self.navigator.storage);
  return new OpfsDualSlotWal({
    vaultId,
    slotBackend: new OpfsSyncSlotBackend(vaultId, self.navigator.storage),
    keyStore: new IndexedDbJournalKeyStore(self.indexedDB, self.crypto),
    locksManager: self.navigator.locks,
    envelopeStore: effectiveStore,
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

    if (msg.type === "enroll_direct_prf_once") {
      const prfCleanupView = extractRawSecretViewForCleanup(msg.rawPrfOutput);
      const scalarCleanupView = extractRawSecretViewForCleanup(msg.secretScalar32);
      try {
        for (const key of Object.keys(msg)) {
          if (!ALLOWED_ENROLL_DIRECT_PRF_MSG_KEYS.has(key)) {
            throw new SigningError(
              ErrorCode.ERR_INVALID_REQUEST,
              `Unsupported enroll_direct_prf_once worker field: ${key}`,
              { requestId: msg.requestId ?? null, details: { unknownKey: key } }
            );
          }
        }
        if (attemptConsumed) {
          throw new SigningError(
            ErrorCode.ERR_SINGLE_ATTEMPT_VIOLATION,
            "Dedicated signing worker refuses second operation (single-attempt lifetime enforced)",
            { requestId: msg.requestId ?? null }
          );
        }
        attemptConsumed = true;
        if (msg.workerId) workerId = String(msg.workerId);
        preloadedWasmModule = null;
        preloadedWasmSha256 = null;

        const rawPrfBytes = adoptSingleOwnedSecret32(msg.rawPrfOutput, "rawPrfOutput", msg.requestId ?? null);
        const secretScalarBytes = adoptSingleOwnedSecret32(
          msg.secretScalar32,
          "secretScalar32",
          msg.requestId ?? null
        );
        const verifiedAssertion = assertWorkerVerifiedPrfAssertion(
          msg.verifiedPrfAssertion,
          msg.requestId ?? null
        );
        const prfEvalInput = decodeOptionalPrfEvalInput(msg);
        const targetRef =
          typeof msg.committedEnvelopeRef === "string" && msg.committedEnvelopeRef.length > 0
            ? msg.committedEnvelopeRef
            : "envelope-v3.json";

        let sealed;
        let secretScalarWipeReceipt;
        try {
          sealed = await sealSecp256k1DirectPrfEnvelope({
            secretScalar32: secretScalarBytes,
            verifiedAssertion,
            prfOutput: rawPrfBytes,
            prfEvalInput,
            vaultId: msg.vaultId,
            keyId: msg.keyId,
            epoch: msg.epoch ?? 1,
            keySlot: msg.keySlot,
            signingProfile: msg.signingProfile,
            curve: msg.curve ?? "secp256k1",
            algorithm: msg.algorithm,
            publicKeyHex: msg.publicKeyHex,
            retainedSalts: new Set(),
            retainedIvs: new Set(),
            recoveryRoutes: msg.recoveryRoutes ?? null,
            cryptoObj: self.crypto,
          });
        } finally {
          secretScalarWipeReceipt = zeroAndVerifyBuffer(secretScalarBytes, "worker_enroll_direct_prf_scalar");
          if (rawPrfBytes.buffer.byteLength > 0) {
            zeroAndVerifyBuffer(rawPrfBytes, "worker_enroll_direct_prf_raw");
          }
        }

        const envelopeStore = new OpfsEnvelopeStore(sealed.envelope.vaultId, self.navigator.storage);
        const pubBytes = hexToBytes(sealed.envelope.publicKeyHex, "sealed.envelope.publicKeyHex");
        const keyBindingDigest = bytesToHex(await sha256(pubBytes, self.crypto));
        const wal = makeBrowserWal(sealed.envelope.vaultId, 5000, envelopeStore);
        // Inspect existing WAL state under the exclusive vault lock BEFORE staging any bytes!
        const walInit = await wal.initializeVault({
          keyId: sealed.envelope.keyId,
          epoch: sealed.envelope.epoch,
          keyBindingDigest,
          minEnvelopeVersion: ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF,
          committedEnvelope: sealed.envelope,
          committedEnvelopeDigest: sealed.envelopeDigest,
          committedEnvelopeRef: targetRef,
          envelopeStore,
        });

        self.postMessage({
          ok: true,
          type: "enroll_direct_prf_result",
          requestId: msg.requestId ?? null,
          vaultId: sealed.envelope.vaultId,
          keyId: sealed.envelope.keyId,
          epoch: sealed.envelope.epoch,
          keySlot: sealed.envelope.keySlot,
          committedEnvelopeRef: walInit.record.committedEnvelopeRef,
          envelope: sealed.envelope,
          envelopeDigest: sealed.envelopeDigest,
          keyBindingDigest,
          prfDerivationReceipt: sealed.prfDerivationReceipt,
          secretScalarWipeReceipt,
          walGeneration: walInit.record.generation.toString(),
          rawPrfTransitedJs: true,
          keyEquivalentDekTransitedJs: true,
          closesWasmSign048: false,
          erasureBoundary: NON_UPGRADABLE_BOUNDARIES.erasure_beyond_observed_memory,
          workerAttestation: buildWorkerAttestation(),
        });
        return;
      } finally {
        if (prfCleanupView && prfCleanupView.buffer.byteLength > 0) {
          prfCleanupView.fill(0);
        }
        if (scalarCleanupView && scalarCleanupView.buffer.byteLength > 0) {
          scalarCleanupView.fill(0);
        }
      }
    }

    if (msg.type === "sign_once") {
      const prfCleanupView = extractRawSecretViewForCleanup(msg.rawPrfOutput);
      try {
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

        const isDirectPrf =
          msg.secp256k1Envelope?.schemaVersion === ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF;
        let rawPrfBytes = null;
        let verifiedPrfAssertion = null;
        let prfEvalInput = null;
        if (isDirectPrf) {
          if (msg.wrappingKey !== undefined && msg.wrappingKey !== null) {
            throw new SigningError(
              ErrorCode.ERR_INVALID_REQUEST,
              "Direct-PRF v3 worker sign_once refuses v2 wrappingKey",
              { requestId: msg.requestId ?? null }
            );
          }
          rawPrfBytes = adoptSingleOwnedSecret32(msg.rawPrfOutput, "rawPrfOutput", msg.requestId ?? null);
          verifiedPrfAssertion = assertWorkerVerifiedPrfAssertion(
            msg.verifiedPrfAssertion,
            msg.requestId ?? null
          );
          prfEvalInput = decodeOptionalPrfEvalInput(msg);
        } else if (
          (msg.rawPrfOutput !== undefined && msg.rawPrfOutput !== null) ||
          (msg.verifiedPrfAssertion !== undefined && msg.verifiedPrfAssertion !== null)
        ) {
          throw new SigningError(
            ErrorCode.ERR_INVALID_REQUEST,
            "Direct-PRF delegation fields are permitted only for schemaVersion=3 envelopes",
            { requestId: msg.requestId ?? null }
          );
        }

        const envelopeStore = isPersistent ? new OpfsEnvelopeStore(msg.vaultId, self.navigator.storage) : null;
        const wal = isPersistent ? makeBrowserWal(msg.vaultId, 5000, envelopeStore) : null;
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
          rawPrfOutput: rawPrfBytes,
          verifiedPrfAssertion,
          prfEvalInput,
          keySlot: msg.keySlot ?? null,
          allowLegacyV1Migration: Boolean(msg.allowLegacyV1Migration),
          legacyMigrationConsent: msg.legacyMigrationConsent ?? null,
          v1OpenerCutoffEnforced: Boolean(msg.v1OpenerCutoffEnforced),
          envelopeStore,
          committedEnvelopeRef: msg.committedEnvelopeRef ?? null,
          legacyEnvelopeRef: msg.legacyEnvelopeRef ?? null,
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
          walMigrationRetirement: res.walMigrationRetirement ?? null,
          artifactKind: res.artifactKind,
          custodyMode: res.custodyMode,
          ephemeralReport: res.ephemeralReport,
          walCommit: res.walCommit,
          nonUpgradableBoundaries: res.nonUpgradableBoundaries,
          workerAttestation: buildWorkerAttestation(),
        });
        return;
      } finally {
        if (prfCleanupView && prfCleanupView.buffer.byteLength > 0) {
          prfCleanupView.fill(0);
        }
      }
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
