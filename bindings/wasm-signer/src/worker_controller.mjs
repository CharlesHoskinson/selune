// Signer Window Worker Orchestrator:
// - Optionally maintains 1 pre-spawned zero-secret standby Dedicated Worker loaded from the
//   content-hashed same-origin worker URL (/v/<sha256_prefix>/src/signing_worker.mjs, zero Blob: URLs).
//   During standby warmup, the worker independently SHA-256-verifies and compiles its own pinned
//   production WebAssembly.Module locally inside the worker (zero externally transferred compiledModule).
//   The standby worker holds strictly ZERO key material or secret state until an explicit sign command
//   arrives, creates a fresh zero-state WebAssembly.Instance per attempt, is unconditionally
//   terminated (`worker.terminate()`) BEFORE releasing any signature, and is replenished
//   asynchronously by a fresh empty standby worker.
// - If worker dies, aborts, or times out before cleanup acknowledgment: withholds signature & fences attempt!
// - Orchestrates fresh-worker P-256 enrollment & revoke-before-delete.

import {
  CustodyMode,
  ErrorCode,
  SigningError,
  bytesToHex,
  hexToBytes,
} from "./types.mjs";
import { verifyCleanupReceipt } from "./signing_core.mjs";
import { verifyP256SignatureWithWebCrypto } from "./p256_custody.mjs";
import { probeIsolationPosture, assertIsolatedSigningAdmitted } from "./posture.mjs";
import { generateRandomId128 } from "./framing.mjs";
import { PRODUCTION_ARTIFACT_KIND } from "./wasm_loader.mjs";
import { WASM_SHA256 } from "../dist/wasm_bytes.mjs";

export const WORKER_CLOSURE_ASSETS = Object.freeze([
  "src/argon2id.mjs",
  "src/envelope.mjs",
  "src/framing.mjs",
  "src/opfs_wal.mjs",
  "src/p256_custody.mjs",
  "src/p256_enrollment_worker.mjs",
  "src/signing_core.mjs",
  "src/signing_worker.mjs",
  "src/types.mjs",
  "src/wasm_loader.mjs",
  "src/webauthn_prf.mjs",
  "dist/wasm_bytes.mjs",
  "dist/crypto_wasm_signer.wasm",
]);

export const WORKER_ASSET_BUNDLE_SHA256 =
  "03c894e6b59aa493d81007976cebc8f3cc8b89c1ca251a694269f9b32342eba7";
export const WORKER_ASSET_BUNDLE_TAG = WORKER_ASSET_BUNDLE_SHA256.slice(0, 16);

const PLAIN_SIGNING_WORKER_URL = new URL("./signing_worker.mjs", import.meta.url);
const PLAIN_P256_ENROLL_WORKER_URL = new URL("./p256_enrollment_worker.mjs", import.meta.url);

function resolveDefaultHashedWorkerUrl(relPath, fallbackUrl) {
  try {
    const base = new URL(import.meta.url);
    if (base.protocol === "http:" || base.protocol === "https:") {
      return new URL(`/v/${WORKER_ASSET_BUNDLE_TAG}/${relPath}`, base.origin);
    }
  } catch {
    // Non-HTTP context (e.g. Node file:// import)
  }
  return fallbackUrl;
}

const DEFAULT_SIGNING_WORKER_URL = resolveDefaultHashedWorkerUrl(
  "src/signing_worker.mjs",
  PLAIN_SIGNING_WORKER_URL
);
const DEFAULT_P256_ENROLL_WORKER_URL = resolveDefaultHashedWorkerUrl(
  "src/p256_enrollment_worker.mjs",
  PLAIN_P256_ENROLL_WORKER_URL
);

export function validatePinnedWorkerUrl(
  url,
  expectedRelPath,
  {
    requirePinned = true,
    expectedBundleTag = WORKER_ASSET_BUNDLE_TAG,
    baseOrigin = null,
    explicitCallerUrl = false,
  } = {}
) {
  if (!WORKER_CLOSURE_ASSETS.includes(expectedRelPath)) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `Worker asset '${String(expectedRelPath)}' is outside declared WORKER_CLOSURE_ASSETS`
    );
  }
  let parsed;
  try {
    parsed = url instanceof URL ? url : new URL(String(url), import.meta.url);
  } catch {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `Invalid worker URL for ${expectedRelPath}: ${String(url)}`
    );
  }
  if (parsed.protocol === "blob:" || parsed.protocol === "data:") {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `Worker URL protocol '${parsed.protocol}' is forbidden for ${expectedRelPath}`
    );
  }
  if (!requirePinned) {
    return parsed;
  }
  const expectedPath = `/v/${expectedBundleTag}/${expectedRelPath}`;
  if (parsed.protocol === "http:" || parsed.protocol === "https:") {
    if (baseOrigin && parsed.origin !== baseOrigin) {
      throw new SigningError(
        ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
        `Cross-origin worker URL refused: expected ${baseOrigin}, got ${parsed.origin}`
      );
    }
    if (parsed.pathname !== expectedPath || parsed.search !== "" || parsed.hash !== "") {
      throw new SigningError(
        ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
        `Hardened profile refuses unpinned worker URL '${parsed.pathname}${parsed.search}': expected '${expectedPath}'`
      );
    }
    return parsed;
  }
  if (explicitCallerUrl || typeof Worker === "function") {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `Hardened profile requires content-addressed HTTP(S) worker URL '${expectedPath}', got '${parsed.href}'`
    );
  }
  return parsed;
}

export class BrowserHardenedWasmSignerController {
  constructor(options = {}) {
    this.requirePinnedWorkerUrls = options.requirePinnedWorkerUrls !== false;
    this.useImmutableWorkerUrl = options.useImmutableWorkerUrl !== false;
    if (this.requirePinnedWorkerUrls && !this.useImmutableWorkerUrl) {
      throw new SigningError(
        ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
        "Hardened signer profile refuses useImmutableWorkerUrl=false (unpinned worker fallback forbidden)"
      );
    }
    const base = new URL(import.meta.url);
    this._baseOrigin = base.protocol === "http:" || base.protocol === "https:" ? base.origin : null;
    this._customWorkerUrl = options.signingWorkerUrl ?? null;
    this._customP256EnrollWorkerUrl = options.p256EnrollWorkerUrl ?? null;
    this.signingWorkerUrl = validatePinnedWorkerUrl(
      this._customWorkerUrl ??
        (this.useImmutableWorkerUrl ? DEFAULT_SIGNING_WORKER_URL : PLAIN_SIGNING_WORKER_URL),
      "src/signing_worker.mjs",
      {
        requirePinned: this.requirePinnedWorkerUrls,
        baseOrigin: this._baseOrigin,
        explicitCallerUrl: this._customWorkerUrl !== null,
      }
    );
    this.p256EnrollWorkerUrl = validatePinnedWorkerUrl(
      this._customP256EnrollWorkerUrl ??
        (this.useImmutableWorkerUrl ? DEFAULT_P256_ENROLL_WORKER_URL : PLAIN_P256_ENROLL_WORKER_URL),
      "src/p256_enrollment_worker.mjs",
      {
        requirePinned: this.requirePinnedWorkerUrls,
        baseOrigin: this._baseOrigin,
        explicitCallerUrl: this._customP256EnrollWorkerUrl !== null,
      }
    );
    this.workerTimeoutMs = options.workerTimeoutMs ?? 15000;
    this.enableStandbyWorker = options.enableStandbyWorker !== false;
    this.expectedWasmSha256 = WASM_SHA256;
    this.expectedArtifactKind = PRODUCTION_ARTIFACT_KIND;
    this.expectedWorkerBundleSha256 = WORKER_ASSET_BUNDLE_SHA256;
    this.fencedRequestIds = new Set();
    this.terminatedWorkerIds = new Set();
    this._lastPosture = null;
    this._standby = null;
    this._fallbackToPlainUrl = false;
    this._disposed = false;
  }

  _activeSigningWorkerUrl() {
    const candidate = this._customWorkerUrl
      ? this._customWorkerUrl
      : !this.requirePinnedWorkerUrls && (this._fallbackToPlainUrl || !this.useImmutableWorkerUrl)
        ? PLAIN_SIGNING_WORKER_URL
        : DEFAULT_SIGNING_WORKER_URL;
    return validatePinnedWorkerUrl(candidate, "src/signing_worker.mjs", {
      requirePinned: this.requirePinnedWorkerUrls,
      baseOrigin: this._baseOrigin,
      explicitCallerUrl: this._customWorkerUrl !== null,
    });
  }

  _activeP256EnrollWorkerUrl() {
    const candidate = this._customP256EnrollWorkerUrl
      ? this._customP256EnrollWorkerUrl
      : !this.requirePinnedWorkerUrls && !this.useImmutableWorkerUrl
        ? PLAIN_P256_ENROLL_WORKER_URL
        : DEFAULT_P256_ENROLL_WORKER_URL;
    return validatePinnedWorkerUrl(candidate, "src/p256_enrollment_worker.mjs", {
      requirePinned: this.requirePinnedWorkerUrls,
      baseOrigin: this._baseOrigin,
      explicitCallerUrl: this._customP256EnrollWorkerUrl !== null,
    });
  }

  getStandbyStatus() {
    if (!this._standby) {
      return { present: false, ready: false, hasSecretState: false };
    }
    return {
      present: !this._standby.failed,
      ready: Boolean(this._standby.ready && !this._standby.failed),
      hasSecretState: false,
    };
  }

  dispose() {
    this._disposed = true;
    if (this._standby) {
      try {
        this._standby.cleanup?.();
        this._standby.worker.terminate();
      } catch {
        // Ignore termination errors on disposal
      }
      this._standby = null;
    }
  }

  _spawnStandbyWorker() {
    if (this._disposed || !this.enableStandbyWorker || typeof Worker !== "function") {
      return null;
    }
    if (this._standby && !this._standby.failed) {
      return this._standby;
    }

    const url = this._activeSigningWorkerUrl();
    const worker = new Worker(url, { type: "module" });
    const entry = {
      worker,
      ready: false,
      failed: false,
      hasSecretState: false,
      readyPromise: null,
      cleanup: null,
    };

    entry.readyPromise = new Promise((resolve) => {
      let done = false;
      const finish = (ok) => {
        if (done) return;
        done = true;
        entry.cleanup?.();
        if (ok) {
          entry.ready = true;
          resolve(true);
        } else {
          entry.failed = true;
          try {
            worker.terminate();
          } catch {
            // Ignore
          }
          if (this._standby === entry) {
            this._standby = null;
          }
          resolve(false);
        }
      };

      const onMsg = (ev) => {
        const res = ev.data;
        if (res && res.type === "warmup_result") {
          finish(
            res.ok === true &&
              res.hasSecretState === false &&
              res.attemptConsumed === false &&
              res.hasCompiledModule === true
          );
        }
      };
      const onErr = () => {
        if (!this.requirePinnedWorkerUrls && !this._customWorkerUrl && !this._fallbackToPlainUrl) {
          this._fallbackToPlainUrl = true;
          this.signingWorkerUrl = PLAIN_SIGNING_WORKER_URL;
        }
        finish(false);
      };

      worker.addEventListener("message", onMsg);
      worker.addEventListener("error", onErr);
      entry.cleanup = () => {
        worker.removeEventListener("message", onMsg);
        worker.removeEventListener("error", onErr);
      };

      // Trigger worker-local SHA-256 verification and WebAssembly.compile() of pinned bytes
      // inside the standby worker itself (zero caller-supplied compiledModule trust).
      worker.postMessage({ type: "warmup" });
    });

    this._standby = entry;
    return entry;
  }

  async warmStandbyWorker() {
    if (this._disposed || !this.enableStandbyWorker || typeof Worker !== "function") {
      return false;
    }
    const entry = this._spawnStandbyWorker();
    if (!entry) return false;
    const ok = await entry.readyPromise;
    if (!ok && this._fallbackToPlainUrl && !this._disposed && !this._standby) {
      const retryEntry = this._spawnStandbyWorker();
      if (retryEntry) return retryEntry.readyPromise;
    }
    return ok;
  }

  _scheduleStandbyReplenish() {
    if (this._disposed || !this.enableStandbyWorker || typeof Worker !== "function") {
      return;
    }
    if (this._standby && !this._standby.failed) {
      return;
    }
    setTimeout(() => {
      if (!this._disposed && this.enableStandbyWorker && (!this._standby || this._standby.failed)) {
        this._spawnStandbyWorker();
      }
    }, 0);
  }

  _takeStandbyOrFreshWorker() {
    if (this._standby && !this._standby.failed) {
      const entry = this._standby;
      this._standby = null;
      entry.cleanup?.();
      return {
        worker: entry.worker,
        fromStandby: true,
        standbyWasReady: entry.ready,
      };
    }
    const worker = new Worker(this._activeSigningWorkerUrl(), { type: "module" });
    return {
      worker,
      fromStandby: false,
      standbyWasReady: false,
    };
  }

  _runOneShotWorker(
    workerUrl,
    payload,
    { timeoutMs = this.workerTimeoutMs, existingWorker = null, expectedResultType = null, signal = null } = {}
  ) {
    if (signal?.aborted) {
      if (existingWorker) {
        try {
          existingWorker.terminate();
        } catch {
          // Ignore
        }
      }
      return Promise.reject(
        new SigningError(ErrorCode.ERR_WORKER_DIED, "Signing attempt cancelled before worker dispatch", {
          requestId: payload?.requestId ?? null,
        })
      );
    }
    const worker = existingWorker ?? new Worker(workerUrl, { type: "module" });
    return new Promise((resolve, reject) => {
      let settled = false;
      const onAbort = () => {
        finish(
          new SigningError(ErrorCode.ERR_WORKER_DIED, "Signing attempt cancelled via AbortSignal before cleanup ack", {
            requestId: payload?.requestId ?? null,
          })
        );
      };

      const timer = setTimeout(() => {
        if (settled) return;
        finish(
          new SigningError(
            ErrorCode.ERR_WORKER_TIMEOUT,
            `Worker timed out after ${timeoutMs}ms before cleanup ack`,
            { requestId: payload?.requestId ?? null }
          )
        );
      }, timeoutMs);

      const finish = (err, data) => {
        if (settled) return;
        settled = true;
        clearTimeout(timer);
        if (signal) {
          signal.removeEventListener("abort", onAbort);
        }
        // Unconditionally terminate the one-shot worker BEFORE resolving or releasing anything!
        worker.terminate();
        if (err) reject(err);
        else resolve({ data, terminatedBeforeRelease: true });
      };

      if (signal) {
        signal.addEventListener("abort", onAbort, { once: true });
      }

      worker.addEventListener("message", (ev) => {
        const res = ev.data;
        // Ignore a trailing zero-secret warmup ack if a standby worker was dispatched before ack settled
        if (expectedResultType && res?.type === "warmup_result") {
          return;
        }
        if (!res || res.ok !== true) {
          finish(
            new SigningError(
              res?.code ?? ErrorCode.ERR_WORKER_DIED,
              res?.message ?? "Worker returned failure",
              { requestId: res?.requestId ?? payload?.requestId ?? null, details: res?.details ?? null }
            )
          );
        } else {
          finish(null, res);
        }
      });

      worker.addEventListener("error", (ev) => {
        finish(
          new SigningError(
            ErrorCode.ERR_WORKER_DIED,
            `Dedicated worker died before cleanup ack: ${String(ev?.message ?? "worker error")}`,
            { requestId: payload?.requestId ?? null }
          )
        );
      });

      worker.postMessage(payload);
    });
  }

  async probePosture(options = {}) {
    const skipOpfsProbe = Boolean(
      options.skipOpfsProbe || options.custodyMode === CustodyMode.EphemeralSessionMode
    );
    const posture = await probeIsolationPosture({
      ...options,
      runWorkerProbe: async () => {
        try {
          const { data } = await this._runOneShotWorker(
            this._activeSigningWorkerUrl(),
            { type: "probe", skipOpfsProbe },
            { timeoutMs: 8000 }
          );
          return data.probe;
        } catch (err) {
          if (!this.requirePinnedWorkerUrls && !this._customWorkerUrl && !this._fallbackToPlainUrl) {
            this._fallbackToPlainUrl = true;
            this.signingWorkerUrl = PLAIN_SIGNING_WORKER_URL;
            const { data } = await this._runOneShotWorker(
              PLAIN_SIGNING_WORKER_URL,
              { type: "probe", skipOpfsProbe },
              { timeoutMs: 8000 }
            );
            return data.probe;
          }
          throw err;
        }
      },
    });
    this._lastPosture = posture;
    if (this.enableStandbyWorker && posture.workerCrossOriginIsolated && !this._disposed) {
      this._scheduleStandbyReplenish();
    }
    return posture;
  }

  // Persistent P-256 enrollment using THREE separate fresh dedicated workers (WASM-SIGN-003, 004, V032-H-035)
  async enrollPersistentP256({ vaultId, keyId, epoch = 1 }) {
    const enrollUrl = this._activeP256EnrollWorkerUrl();
    const { data: genRes } = await this._runOneShotWorker(enrollUrl, {
      action: "generate_and_persist_inactive",
      vaultId,
      keyId,
      epoch,
    });

    const { data: reopenRes } = await this._runOneShotWorker(enrollUrl, {
      action: "reopen_and_verify_challenge",
      vaultId,
      keyId,
      epoch,
      expectedPublicKeyHex: genRes.publicKeyHex,
      expectedPublicKeyDigestHex: genRes.publicKeyDigestHex,
    });

    if (!reopenRes.reopenResult?.verified) {
      throw new SigningError(ErrorCode.ERR_KEY_NOT_ACTIVE, "Fresh worker reopen challenge failed");
    }

    const { data: actRes } = await this._runOneShotWorker(enrollUrl, {
      action: "activate_enrollment",
      vaultId,
      keyId,
      epoch,
      keyBindingDigest: genRes.publicKeyDigestHex,
    });

    return {
      vaultId,
      keyId,
      epoch,
      publicKeyHex: genRes.publicKeyHex,
      publicKeyDigestHex: genRes.publicKeyDigestHex,
      nonExtractableCheck: genRes.nonExtractableCheck,
      reopenResult: reopenRes.reopenResult,
      walActivationGeneration: actRes.generation,
    };
  }

  // Revoke persistent P-256 identity: flush journal revocation BEFORE deleting IDB handle (WASM-SIGN-046)
  async revokePersistentP256({ vaultId, keyId, epoch = 1, simulateCrashAfterJournalFlush = false }) {
    const enrollUrl = this._activeP256EnrollWorkerUrl();
    const { data } = await this._runOneShotWorker(enrollUrl, {
      action: "revoke_before_delete",
      vaultId,
      keyId,
      epoch,
      simulateCrashAfterJournalFlush,
    });
    return data;
  }

  // Execute one-shot signing in a fresh dedicated worker; verify pinned receipt & terminate BEFORE releasing signature!
  async executeSigningAttempt({
    posture = null,
    requireStrictTopLevel = true,
    requestId,
    inputDigestHex,
    custodyMode = CustodyMode.PersistentOpfs,
    profile,
    canonicalInputBytes,
    prehashAuthorized = false,
    keyId,
    keyEpoch = 1,
    vaultId = null,
    publicKeyHex = null,
    keyBindingDigest = null,
    secp256k1Envelope = null,
    wrappingKey = null,
    timeoutMs = this.workerTimeoutMs,
    signal = null,
  }) {
    if (this.fencedRequestIds.has(requestId)) {
      throw new SigningError(ErrorCode.ERR_REPLAY_DETECTED, `Attempt ${requestId} was previously fenced`, { requestId });
    }

    const activePosture = posture ?? (await this.probePosture({ custodyMode }));
    if (requireStrictTopLevel) {
      assertIsolatedSigningAdmitted(activePosture, {
        allowFramedPublicOnly: false,
        custodyMode,
      });
    }

    const workerId = `w-${generateRandomId128().slice(0, 12)}`;
    const inputHex =
      canonicalInputBytes instanceof Uint8Array
        ? bytesToHex(canonicalInputBytes)
        : typeof canonicalInputBytes === "string"
          ? canonicalInputBytes
          : bytesToHex(new Uint8Array(canonicalInputBytes));

    // Claim warm standby worker (already holding its own worker-verified compiled module)
    // or spawn a fresh worker that verifies and compiles pinned bytes locally inside the worker.
    const { worker: assignedWorker, fromStandby } = this._takeStandbyOrFreshWorker();

    let res;
    let terminatedBeforeRelease = false;
    try {
      const payload = {
        type: "sign_once",
        workerId,
        requestId,
        inputDigestHex,
        custodyMode,
        profile,
        canonicalInputHex: inputHex,
        prehashAuthorized,
        keyId,
        keyEpoch,
        vaultId,
        publicKeyHex,
        keyBindingDigest,
        secp256k1Envelope,
        wrappingKey,
      };

      const outcome = await this._runOneShotWorker(this._activeSigningWorkerUrl(), payload, {
        timeoutMs,
        existingWorker: assignedWorker,
        expectedResultType: "sign_once_result",
        signal,
      });
      res = outcome.data;
      terminatedBeforeRelease = outcome.terminatedBeforeRelease === true;
    } catch (err) {
      // Worker died, timed out, cancelled, or failed cleanup -> withhold signature and fence attempt (WASM-SIGN-044)
      this.fencedRequestIds.add(requestId);
      this._scheduleStandbyReplenish();
      throw err;
    }

    // Asynchronously spawn 1 fresh empty zero-secret standby worker off the critical release path
    this._scheduleStandbyReplenish();

    if (!terminatedBeforeRelease) {
      this.fencedRequestIds.add(requestId);
      throw new SigningError(
        ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
        "Worker was not terminated before signature release",
        { requestId }
      );
    }
    this.terminatedWorkerIds.add(workerId);

    // Verify bound CleanupReceipt against pinned production WASM_SHA256 & artifactKind BEFORE releasing signature!
    try {
      verifyCleanupReceipt(res.cleanupReceipt, {
        requestId,
        workerId,
        wasmSha256: this.expectedWasmSha256,
        artifactKind: this.expectedArtifactKind,
      });
    } catch (err) {
      this.fencedRequestIds.add(requestId);
      throw err;
    }

    const sigBytes = new Uint8Array(res.signature);
    if (profile === "P256TranscriptP1363" && sigBytes.byteLength === 64 && res.publicKeyHex) {
      const ok = await verifyP256SignatureWithWebCrypto({
        publicKeyRaw65: hexToBytes(res.publicKeyHex, "publicKeyHex"),
        p1363Sig64: sigBytes,
        canonicalTranscriptBytes: hexToBytes(inputHex, "canonicalInputHex"),
      });
      if (!ok) {
        this.fencedRequestIds.add(requestId);
        throw new SigningError(ErrorCode.ERR_VERIFY_FAILED, "Window post-release verification of P-256 signature failed", {
          requestId,
        });
      }
    }

    return {
      ok: true,
      requestId,
      signature: sigBytes,
      signatureHex: res.signatureHex,
      publicKeyHex: res.publicKeyHex,
      cleanupReceipt: res.cleanupReceipt,
      isolation_posture: activePosture.isolation_posture,
      posture: activePosture,
      artifactKind: res.artifactKind,
      custodyMode: res.custodyMode,
      ephemeralReport: res.ephemeralReport,
      walCommit: res.walCommit,
      terminatedBeforeRelease: true,
      usedStandbyWorker: fromStandby,
    };
  }
}
