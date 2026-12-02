// Signer Window Worker Orchestrator:
// - Spawns a FRESH Dedicated Worker per signing attempt (`new Worker(..., { type: "module" })`).
// - Verifies pinned Wasm SHA-256 + production artifactKind CleanupReceipt & signature,
//   ALWAYS calls `worker.terminate()` BEFORE releasing any signature!
// - If worker dies or times out before cleanup acknowledgment: withholds signature & fences attempt!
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

const DEFAULT_SIGNING_WORKER_URL = new URL("./signing_worker.mjs", import.meta.url);
const DEFAULT_P256_ENROLL_WORKER_URL = new URL("./p256_enrollment_worker.mjs", import.meta.url);

export class BrowserHardenedWasmSignerController {
  constructor(options = {}) {
    this.signingWorkerUrl = options.signingWorkerUrl ?? DEFAULT_SIGNING_WORKER_URL;
    this.p256EnrollWorkerUrl = options.p256EnrollWorkerUrl ?? DEFAULT_P256_ENROLL_WORKER_URL;
    this.workerTimeoutMs = options.workerTimeoutMs ?? 15000;
    this.expectedWasmSha256 = WASM_SHA256;
    this.expectedArtifactKind = PRODUCTION_ARTIFACT_KIND;
    this.fencedRequestIds = new Set();
    this.terminatedWorkerIds = new Set();
    this._lastPosture = null;
  }

  _runOneShotWorker(workerUrl, payload, { timeoutMs = this.workerTimeoutMs } = {}) {
    const worker = new Worker(workerUrl, { type: "module" });
    return new Promise((resolve, reject) => {
      let settled = false;
      const timer = setTimeout(() => {
        if (settled) return;
        settled = true;
        worker.terminate();
        reject(new SigningError(ErrorCode.ERR_WORKER_TIMEOUT, `Worker timed out after ${timeoutMs}ms before cleanup ack`));
      }, timeoutMs);

      const finish = (err, data) => {
        if (settled) return;
        settled = true;
        clearTimeout(timer);
        // Unconditionally terminate the one-shot worker BEFORE resolving or releasing anything!
        worker.terminate();
        if (err) reject(err);
        else resolve({ data, terminatedBeforeRelease: true });
      };

      worker.addEventListener("message", (ev) => {
        const res = ev.data;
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
        const { data } = await this._runOneShotWorker(
          this.signingWorkerUrl,
          { type: "probe", skipOpfsProbe },
          { timeoutMs: 8000 }
        );
        return data.probe;
      },
    });
    this._lastPosture = posture;
    return posture;
  }

  // Persistent P-256 enrollment using THREE separate fresh dedicated workers (WASM-SIGN-003, 004)
  async enrollPersistentP256({ vaultId, keyId, epoch = 1 }) {
    const { data: genRes } = await this._runOneShotWorker(this.p256EnrollWorkerUrl, {
      action: "generate_and_persist_inactive",
      vaultId,
      keyId,
      epoch,
    });

    const { data: reopenRes } = await this._runOneShotWorker(this.p256EnrollWorkerUrl, {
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

    const { data: actRes } = await this._runOneShotWorker(this.p256EnrollWorkerUrl, {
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
    const { data } = await this._runOneShotWorker(this.p256EnrollWorkerUrl, {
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

    let res;
    let terminatedBeforeRelease = false;
    try {
      const outcome = await this._runOneShotWorker(
        this.signingWorkerUrl,
        {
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
        },
        { timeoutMs }
      );
      res = outcome.data;
      terminatedBeforeRelease = outcome.terminatedBeforeRelease === true;
    } catch (err) {
      // Worker died, timed out, or failed cleanup -> withhold signature and fence attempt (WASM-SIGN-044)
      this.fencedRequestIds.add(requestId);
      throw err;
    }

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
    };
  }
}
