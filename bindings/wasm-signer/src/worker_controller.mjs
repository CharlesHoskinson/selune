// Signer Window Worker Orchestrator (`R1-11`, `B-10`, `V032-H-035`):
// - Enforces mandatory verified 256-bit content-addressed worker closure
//   (`/v/<64-hex-sha256>/src/...`) for EVERY secret-capable operation
//   (`executeSigningAttempt`, `enrollPersistentP256`, `revokePersistentP256`).
// - Requires `https:` or loopback (`localhost`/`127.0.0.1`/`[::1]`) origins,
//   refuses `null`/opaque base origins, and verifies worker-attested
//   `workerBundleSha256` + `wasmSha256` + `workerScriptUrl` in every handshake.
// - Splits non-hardened posture probing into a separate `BrowserStaticPostureProbe`
//   capability that strictly refuses signing, enrollment, and revocation.
// - Unconditionally terminates every one-shot signing worker BEFORE releasing any
//   signature and fences any attempt whose worker dies, times out, or fails cleanup.

import {
  CustodyMode,
  ErrorCode,
  NON_UPGRADABLE_BOUNDARIES,
  SigningError,
  bytesToHex,
  hexToBytes,
  isAllZero,
} from "./types.mjs";
import { ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF } from "./envelope.mjs";
import { verifyCleanupReceipt } from "./signing_core.mjs";
import { verifyP256SignatureWithWebCrypto } from "./p256_custody.mjs";
import { probeIsolationPosture, assertIsolatedSigningAdmitted } from "./posture.mjs";
import { generateRandomId128 } from "./framing.mjs";
import { PRODUCTION_ARTIFACT_KIND } from "./wasm_loader.mjs";
import { WASM_SHA256 } from "../dist/wasm_bytes.mjs";
import { ATTESTED_WORKER_BUNDLE_SHA256 } from "../dist/worker_bundle_pin.mjs";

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

export const WORKER_ASSET_BUNDLE_SHA256 = ATTESTED_WORKER_BUNDLE_SHA256;
// Full 256-bit (64-hex) content-addressed bundle pin (`B-10`).
export const WORKER_ASSET_BUNDLE_TAG = WORKER_ASSET_BUNDLE_SHA256;

const FULL_SHA256_HEX_RE = /^[0-9a-f]{64}$/;
const PLAIN_SIGNING_WORKER_URL = new URL("./signing_worker.mjs", import.meta.url);

function isLoopbackHostname(hostname) {
  return (
    hostname === "localhost" ||
    hostname === "127.0.0.1" ||
    hostname === "[::1]" ||
    hostname === "::1"
  );
}

function isAllowedTransportUrl(parsed) {
  if (!parsed || !(parsed instanceof URL)) return false;
  if (parsed.protocol === "https:") return true;
  if (parsed.protocol === "http:" && isLoopbackHostname(parsed.hostname)) return true;
  return false;
}

function parseValidatedBaseOrigin(originCandidate) {
  if (typeof originCandidate !== "string" || originCandidate.length === 0 || originCandidate === "null") {
    return null;
  }
  let parsed;
  try {
    parsed = new URL(originCandidate);
  } catch {
    return null;
  }
  if (!isAllowedTransportUrl(parsed) || parsed.origin === "null") {
    return null;
  }
  return parsed.origin;
}

function resolveImportMetaBaseOrigin() {
  try {
    const base = new URL(import.meta.url);
    if (isAllowedTransportUrl(base) && base.origin !== "null") {
      return base.origin;
    }
  } catch {
    // Non-HTTP context
  }
  return null;
}

export function validatePinnedWorkerUrl(
  url,
  expectedRelPath,
  {
    expectedBundleTag = WORKER_ASSET_BUNDLE_TAG,
    baseOrigin = null,
  } = {}
) {
  if (!WORKER_CLOSURE_ASSETS.includes(expectedRelPath)) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `Worker asset '${String(expectedRelPath)}' is outside declared WORKER_CLOSURE_ASSETS`
    );
  }
  if (typeof expectedBundleTag !== "string" || !FULL_SHA256_HEX_RE.test(expectedBundleTag)) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      "Hardened worker pin requires a full 64-hex SHA-256 bundle digest"
    );
  }
  const validatedBaseOrigin = parseValidatedBaseOrigin(baseOrigin);
  if (!validatedBaseOrigin) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `Hardened worker pin refuses null, opaque, or insecure baseOrigin: ${String(baseOrigin)}`
    );
  }

  let parsed;
  try {
    parsed = url instanceof URL ? url : new URL(String(url), validatedBaseOrigin);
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
  if (!isAllowedTransportUrl(parsed)) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `Hardened worker URL requires https: or loopback http:, got '${parsed.href}'`
    );
  }
  if (parsed.origin !== validatedBaseOrigin) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `Cross-origin worker URL refused: expected ${validatedBaseOrigin}, got ${parsed.origin}`
    );
  }
  const expectedPath = `/v/${expectedBundleTag}/${expectedRelPath}`;
  if (parsed.pathname !== expectedPath || parsed.search !== "" || parsed.hash !== "") {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `Hardened profile refuses unpinned worker URL '${parsed.pathname}${parsed.search}': expected '${expectedPath}'`
    );
  }
  return parsed;
}

function validateProbeOnlyWorkerUrl(url, baseOrigin) {
  const validatedBaseOrigin = parseValidatedBaseOrigin(baseOrigin);
  if (!validatedBaseOrigin) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `Probe-only worker refuses null, opaque, or insecure baseOrigin: ${String(baseOrigin)}`
    );
  }
  let parsed;
  try {
    parsed = url instanceof URL ? url : new URL(String(url), validatedBaseOrigin);
  } catch {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `Invalid probe worker URL: ${String(url)}`
    );
  }
  if (parsed.protocol === "blob:" || parsed.protocol === "data:" || !isAllowedTransportUrl(parsed)) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `Probe worker URL protocol '${parsed.protocol}' is forbidden`
    );
  }
  if (parsed.origin !== validatedBaseOrigin) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `Cross-origin probe worker URL refused: expected ${validatedBaseOrigin}, got ${parsed.origin}`
    );
  }
  return parsed;
}

function verifyWorkerAttestationPayload(
  res,
  { expectedBundleSha256, expectedWasmSha256 = null, expectedScriptUrl = null, requestId = null }
) {
  const att = res?.workerAttestation;
  if (!att || typeof att !== "object") {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      "Worker handshake missing mandatory workerAttestation payload",
      { requestId }
    );
  }
  if (
    typeof att.workerBundleSha256 !== "string" ||
    att.workerBundleSha256 !== expectedBundleSha256
  ) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `Worker attested bundle SHA-256 mismatch: expected ${expectedBundleSha256}, got ${String(att.workerBundleSha256)}`,
      { requestId }
    );
  }
  if (
    expectedWasmSha256 !== null &&
    (typeof att.wasmSha256 !== "string" || att.wasmSha256 !== expectedWasmSha256)
  ) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `Worker attested Wasm SHA-256 mismatch: expected ${expectedWasmSha256}, got ${String(att.wasmSha256)}`,
      { requestId }
    );
  }
  if (
    expectedScriptUrl !== null &&
    (typeof att.workerScriptUrl !== "string" || att.workerScriptUrl !== expectedScriptUrl)
  ) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `Worker attested script URL mismatch: expected ${expectedScriptUrl}, got ${String(att.workerScriptUrl)}`,
      { requestId }
    );
  }
  return att;
}

function prepareSingleOwnedBufferTransfer32(value, label, requestId = null) {
  if (!(value instanceof Uint8Array)) {
    throw new SigningError(
      ErrorCode.ERR_WEBAUTHN_PRF_INVALID,
      `${label} requires a live 32-byte Uint8Array backed by an exclusively owned ArrayBuffer`,
      { requestId }
    );
  }
  if (typeof SharedArrayBuffer !== "undefined" && value.buffer instanceof SharedArrayBuffer) {
    throw new SigningError(
      ErrorCode.ERR_WEBAUTHN_PRF_INVALID,
      `${label} refuses SharedArrayBuffer; requires a single owned transferable ArrayBuffer`,
      { requestId }
    );
  }
  if (value.buffer.byteLength === 0) {
    throw new SigningError(
      ErrorCode.ERR_WEBAUTHN_PRF_INVALID,
      `${label} ArrayBuffer is already detached (one-use transfer already consumed)`,
      { requestId }
    );
  }
  if (value.byteOffset !== 0 || value.byteLength !== 32 || value.buffer.byteLength !== 32) {
    throw new SigningError(
      ErrorCode.ERR_WEBAUTHN_PRF_INVALID,
      `${label} must exclusively own a 32-byte ArrayBuffer (zero-slice, zero-clone transfer)`,
      { requestId }
    );
  }
  if (isAllZero(value)) {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_PRF_INVALID, `${label} must be 32 non-zero bytes`, {
      requestId,
    });
  }
  return value.buffer;
}

function prepareVerifiedDirectPrfDelegation({
  rawPrfOutput,
  verifiedPrfAssertion,
  prfEvalInput = null,
  keySlot = null,
  requestId = null,
}) {
  const zeroIfLive = () => {
    if (rawPrfOutput instanceof Uint8Array && rawPrfOutput.buffer.byteLength > 0) {
      rawPrfOutput.fill(0);
    }
  };
  try {
    const prfBuffer = prepareSingleOwnedBufferTransfer32(rawPrfOutput, "rawPrfOutput", requestId);
    if (!verifiedPrfAssertion || typeof verifiedPrfAssertion !== "object" || Array.isArray(verifiedPrfAssertion)) {
      throw new SigningError(
        ErrorCode.ERR_WEBAUTHN_FAILED,
        "Direct-PRF v3 worker delegation requires verifiedPrfAssertion",
        { requestId }
      );
    }
    if (
      verifiedPrfAssertion.verified !== true ||
      verifiedPrfAssertion.userPresent !== true ||
      verifiedPrfAssertion.userVerified !== true
    ) {
      throw new SigningError(
        ErrorCode.ERR_WEBAUTHN_FAILED,
        "Direct-PRF v3 worker delegation requires verified UP+UV WebAuthn assertion",
        { requestId }
      );
    }
    if (
      verifiedPrfAssertion.authenticatorKind === "physical" &&
      verifiedPrfAssertion.signatureVerified !== true
    ) {
      throw new SigningError(
        ErrorCode.ERR_WEBAUTHN_FAILED,
        "Physical Direct-PRF v3 worker delegation requires signatureVerified=true",
        { requestId }
      );
    }
    if (
      Object.prototype.hasOwnProperty.call(verifiedPrfAssertion, "prfOutput") &&
      verifiedPrfAssertion.prfOutput !== undefined &&
      verifiedPrfAssertion.prfOutput !== null
    ) {
      const embedded = verifiedPrfAssertion.prfOutput;
      if (!(embedded instanceof Uint8Array) || embedded.buffer !== prfBuffer) {
        throw new SigningError(
          ErrorCode.ERR_WEBAUTHN_PRF_INVALID,
          "Direct-PRF delegation refuses duplicate live prfOutput buffer on verifiedPrfAssertion",
          { requestId }
        );
      }
    }
    if (
      keySlot !== null &&
      keySlot !== undefined &&
      (typeof keySlot !== "string" || !/^[A-Za-z0-9._-]{1,64}$/.test(keySlot))
    ) {
      throw new SigningError(
        ErrorCode.ERR_ENVELOPE_MALFORMED,
        `Direct-PRF keySlot must be a canonical string, got ${typeof keySlot}`,
        { requestId }
      );
    }
    const prfEvalInputHex =
      prfEvalInput === null || prfEvalInput === undefined
        ? null
        : prfEvalInput instanceof Uint8Array
          ? bytesToHex(prfEvalInput)
          : prfEvalInput instanceof ArrayBuffer
            ? bytesToHex(new Uint8Array(prfEvalInput))
            : typeof prfEvalInput === "string"
              ? prfEvalInput
              : bytesToHex(new Uint8Array(prfEvalInput));

    // Strictly metadata-only assertion payload (ZERO secret bytes; rawPrfOutput moves via one owned transfer).
    const sanitizedAssertion = {
      verified: true,
      authenticatorKind: verifiedPrfAssertion.authenticatorKind ?? "simulated",
      signatureVerified: Boolean(verifiedPrfAssertion.signatureVerified),
      userPresent: true,
      userVerified: true,
      rpId: verifiedPrfAssertion.rpId,
      origin: verifiedPrfAssertion.origin,
      credentialIdHex: verifiedPrfAssertion.credentialIdHex,
    };
    return {
      prfBuffer,
      sanitizedAssertion,
      prfEvalInputHex,
      transferables: [prfBuffer],
    };
  } catch (err) {
    zeroIfLive();
    throw err;
  }
}

// Separate probe-only capability for headerless/non-hardened static clients (`R1-11`).
// Strictly refuses every secret-capable operation (`sign`, `enroll`, `revoke`).
export class BrowserStaticPostureProbe {
  #baseOrigin;
  #probeWorkerUrl;
  #workerTimeoutMs;
  #disposed = false;

  constructor(options = {}) {
    const runtimeOrigin = resolveImportMetaBaseOrigin();
    const explicitOrigin = options.expectedOrigin !== undefined ? parseValidatedBaseOrigin(options.expectedOrigin) : null;
    if (runtimeOrigin) {
      if (options.expectedOrigin !== undefined && explicitOrigin !== runtimeOrigin) {
        throw new SigningError(
          ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
          `expectedOrigin '${String(options.expectedOrigin)}' does not match runtime origin '${runtimeOrigin}'`
        );
      }
      this.#baseOrigin = runtimeOrigin;
    } else if (typeof Worker !== "function" && explicitOrigin) {
      this.#baseOrigin = explicitOrigin;
    } else {
      throw new SigningError(
        ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
        "BrowserStaticPostureProbe requires a non-null https: or loopback http: origin"
      );
    }
    const defaultProbeUrl = new URL("/src/signing_worker.mjs", this.#baseOrigin);
    this.#probeWorkerUrl = validateProbeOnlyWorkerUrl(
      options.probeWorkerUrl ?? defaultProbeUrl,
      this.#baseOrigin
    );
    this.#workerTimeoutMs = options.workerTimeoutMs ?? 8000;
    this.probeOnly = true;
    this.probeWorkerUrl = this.#probeWorkerUrl;
  }

  dispose() {
    this.#disposed = true;
  }

  async probePosture(options = {}) {
    if (this.#disposed) {
      throw new SigningError(ErrorCode.ERR_INVALID_STATE, "BrowserStaticPostureProbe is disposed");
    }
    const skipOpfsProbe = Boolean(
      options.skipOpfsProbe || options.custodyMode === CustodyMode.EphemeralSessionMode
    );
    return probeIsolationPosture({
      ...options,
      runWorkerProbe: async () => {
        const worker = new Worker(this.#probeWorkerUrl, { type: "module" });
        return new Promise((resolve, reject) => {
          let settled = false;
          const finish = (err, probe) => {
            if (settled) return;
            settled = true;
            clearTimeout(timer);
            try {
              worker.terminate();
            } catch {
              // Ignore
            }
            if (err) reject(err);
            else resolve(probe);
          };
          const timer = setTimeout(() => {
            finish(new SigningError(ErrorCode.ERR_WORKER_TIMEOUT, "Probe worker timed out"));
          }, this.#workerTimeoutMs);
          worker.addEventListener("message", (ev) => {
            const res = ev.data;
            if (!res || res.ok !== true || !res.probe) {
              finish(new SigningError(res?.code ?? ErrorCode.ERR_WORKER_DIED, res?.message ?? "Probe worker failed"));
              return;
            }
            finish(null, res.probe);
          });
          worker.addEventListener("error", (ev) => {
            finish(new SigningError(ErrorCode.ERR_WORKER_DIED, String(ev?.message ?? "Probe worker error")));
          });
          worker.postMessage({ type: "probe", skipOpfsProbe });
        });
      },
    });
  }

  async enrollPersistentP256() {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      "Probe-only posture capability strictly refuses enrollPersistentP256; use pinned BrowserHardenedWasmSignerController"
    );
  }

  async enrollPersistentDirectPrfSecp256k1() {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      "Probe-only posture capability strictly refuses enrollPersistentDirectPrfSecp256k1; use pinned BrowserHardenedWasmSignerController"
    );
  }

  async revokePersistentP256() {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      "Probe-only posture capability strictly refuses revokePersistentP256; use pinned BrowserHardenedWasmSignerController"
    );
  }

  async executeSigningAttempt() {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      "Probe-only posture capability strictly refuses executeSigningAttempt; use pinned BrowserHardenedWasmSignerController"
    );
  }
}

export class BrowserHardenedWasmSignerController {
  #baseOrigin;
  #signingWorkerUrl;
  #p256EnrollWorkerUrl;

  constructor(options = {}) {
    if (options.requirePinnedWorkerUrls === false) {
      throw new SigningError(
        ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
        "BrowserHardenedWasmSignerController requires verified pinned worker closure; use BrowserStaticPostureProbe for non-hardened probing"
      );
    }
    if (options.useImmutableWorkerUrl === false) {
      throw new SigningError(
        ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
        "Hardened signer profile refuses useImmutableWorkerUrl=false (unpinned worker fallback forbidden)"
      );
    }

    const runtimeOrigin = resolveImportMetaBaseOrigin();
    const explicitOrigin =
      options.expectedOrigin !== undefined ? parseValidatedBaseOrigin(options.expectedOrigin) : null;
    if (runtimeOrigin) {
      if (options.expectedOrigin !== undefined && explicitOrigin !== runtimeOrigin) {
        throw new SigningError(
          ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
          `expectedOrigin '${String(options.expectedOrigin)}' does not match runtime origin '${runtimeOrigin}'`
        );
      }
      this.#baseOrigin = runtimeOrigin;
    } else if (typeof Worker !== "function" && explicitOrigin) {
      this.#baseOrigin = explicitOrigin;
    } else {
      throw new SigningError(
        ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
        "BrowserHardenedWasmSignerController refuses null, opaque, or insecure base origin"
      );
    }

    const defaultSignUrl = new URL(`/v/${WORKER_ASSET_BUNDLE_TAG}/src/signing_worker.mjs`, this.#baseOrigin);
    const defaultEnrollUrl = new URL(
      `/v/${WORKER_ASSET_BUNDLE_TAG}/src/p256_enrollment_worker.mjs`,
      this.#baseOrigin
    );

    this.#signingWorkerUrl = validatePinnedWorkerUrl(
      options.signingWorkerUrl ?? defaultSignUrl,
      "src/signing_worker.mjs",
      {
        expectedBundleTag: WORKER_ASSET_BUNDLE_TAG,
        baseOrigin: this.#baseOrigin,
      }
    );
    this.#p256EnrollWorkerUrl = validatePinnedWorkerUrl(
      options.p256EnrollWorkerUrl ?? defaultEnrollUrl,
      "src/p256_enrollment_worker.mjs",
      {
        expectedBundleTag: WORKER_ASSET_BUNDLE_TAG,
        baseOrigin: this.#baseOrigin,
      }
    );

    this.requirePinnedWorkerUrls = true;
    this.useImmutableWorkerUrl = true;
    this.signingWorkerUrl = this.#signingWorkerUrl;
    this.p256EnrollWorkerUrl = this.#p256EnrollWorkerUrl;
    this.workerTimeoutMs = options.workerTimeoutMs ?? 15000;
    this.enableStandbyWorker = options.enableStandbyWorker !== false;
    this.expectedWasmSha256 = WASM_SHA256;
    this.expectedArtifactKind = PRODUCTION_ARTIFACT_KIND;
    this.expectedWorkerBundleSha256 = WORKER_ASSET_BUNDLE_SHA256;
    this.fencedRequestIds = new Set();
    this.terminatedWorkerIds = new Set();
    this._lastPosture = null;
    this._standby = null;
    this._disposed = false;
  }

  #assertPinnedClosureVerified() {
    if (
      this.requirePinnedWorkerUrls !== true ||
      this.useImmutableWorkerUrl !== true ||
      this.expectedWorkerBundleSha256 !== WORKER_ASSET_BUNDLE_SHA256 ||
      this.expectedWasmSha256 !== WASM_SHA256
    ) {
      throw new SigningError(
        ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
        "Hardened controller pinned closure invariant violated"
      );
    }
    const signUrl = validatePinnedWorkerUrl(this.#signingWorkerUrl, "src/signing_worker.mjs", {
      expectedBundleTag: WORKER_ASSET_BUNDLE_TAG,
      baseOrigin: this.#baseOrigin,
    });
    const enrollUrl = validatePinnedWorkerUrl(this.#p256EnrollWorkerUrl, "src/p256_enrollment_worker.mjs", {
      expectedBundleTag: WORKER_ASSET_BUNDLE_TAG,
      baseOrigin: this.#baseOrigin,
    });
    return { signUrl, enrollUrl };
  }

  _activeSigningWorkerUrl() {
    return this.#assertPinnedClosureVerified().signUrl;
  }

  _activeP256EnrollWorkerUrl() {
    return this.#assertPinnedClosureVerified().enrollUrl;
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
      url,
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
          let attOk = false;
          try {
            verifyWorkerAttestationPayload(res, {
              expectedBundleSha256: WORKER_ASSET_BUNDLE_SHA256,
              expectedWasmSha256: WASM_SHA256,
              expectedScriptUrl: url.href,
            });
            attOk = true;
          } catch {
            attOk = false;
          }
          finish(
            attOk &&
              res.ok === true &&
              res.hasSecretState === false &&
              res.attemptConsumed === false &&
              res.hasCompiledModule === true
          );
        }
      };
      const onErr = () => {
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
    return entry.readyPromise;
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
    const expectedUrl = this._activeSigningWorkerUrl();
    if (this._standby && !this._standby.failed && this._standby.url?.href === expectedUrl.href) {
      const entry = this._standby;
      this._standby = null;
      entry.cleanup?.();
      return {
        worker: entry.worker,
        workerUrl: expectedUrl,
        fromStandby: true,
        standbyWasReady: entry.ready,
      };
    }
    const worker = new Worker(expectedUrl, { type: "module" });
    return {
      worker,
      workerUrl: expectedUrl,
      fromStandby: false,
      standbyWasReady: false,
    };
  }

  _runOneShotWorker(
    workerUrl,
    payload,
    {
      timeoutMs = this.workerTimeoutMs,
      existingWorker = null,
      expectedResultType = null,
      signal = null,
      requireWasmSha = true,
      transferables = [],
    } = {}
  ) {
    const scrubLiveTransferables = () => {
      if (!Array.isArray(transferables)) return;
      for (const buf of transferables) {
        if (buf instanceof ArrayBuffer && buf.byteLength > 0) {
          new Uint8Array(buf).fill(0);
        }
      }
    };
    if (signal?.aborted) {
      scrubLiveTransferables();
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
        scrubLiveTransferables();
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
          return;
        }
        try {
          verifyWorkerAttestationPayload(res, {
            expectedBundleSha256: WORKER_ASSET_BUNDLE_SHA256,
            expectedWasmSha256: requireWasmSha ? WASM_SHA256 : null,
            expectedScriptUrl: workerUrl.href,
            requestId: res?.requestId ?? payload?.requestId ?? null,
          });
        } catch (attErr) {
          finish(attErr);
          return;
        }
        finish(null, res);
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

      try {
        if (Array.isArray(transferables) && transferables.length > 0) {
          worker.postMessage(payload, transferables);
        } else {
          worker.postMessage(payload);
        }
      } catch (postErr) {
        finish(
          new SigningError(
            ErrorCode.ERR_WORKER_DIED,
            `Worker postMessage transfer failed: ${String(postErr?.message ?? postErr)}`,
            { requestId: payload?.requestId ?? null }
          )
        );
      }
    });
  }

  async probePosture(options = {}) {
    const skipOpfsProbe = Boolean(
      options.skipOpfsProbe || options.custodyMode === CustodyMode.EphemeralSessionMode
    );
    const signUrl = this._activeSigningWorkerUrl();
    const posture = await probeIsolationPosture({
      ...options,
      runWorkerProbe: async () => {
        const { data } = await this._runOneShotWorker(
          signUrl,
          { type: "probe", skipOpfsProbe },
          { timeoutMs: 8000, requireWasmSha: true }
        );
        return data.probe;
      },
    });
    this._lastPosture = posture;
    if (this.enableStandbyWorker && posture.workerCrossOriginIsolated && !this._disposed) {
      this._scheduleStandbyReplenish();
    }
    return posture;
  }

  // Persistent P-256 enrollment using THREE separate fresh dedicated workers (WASM-SIGN-003, 004, V032-H-035, R1-11)
  async enrollPersistentP256({ vaultId, keyId, epoch = 1 }) {
    const enrollUrl = this._activeP256EnrollWorkerUrl();
    const { data: genRes } = await this._runOneShotWorker(
      enrollUrl,
      {
        action: "generate_and_persist_inactive",
        vaultId,
        keyId,
        epoch,
      },
      { requireWasmSha: true }
    );

    const { data: reopenRes } = await this._runOneShotWorker(
      enrollUrl,
      {
        action: "reopen_and_verify_challenge",
        vaultId,
        keyId,
        epoch,
        expectedPublicKeyHex: genRes.publicKeyHex,
        expectedPublicKeyDigestHex: genRes.publicKeyDigestHex,
      },
      { requireWasmSha: true }
    );

    if (!reopenRes.reopenResult?.verified) {
      throw new SigningError(ErrorCode.ERR_KEY_NOT_ACTIVE, "Fresh worker reopen challenge failed");
    }

    const { data: actRes } = await this._runOneShotWorker(
      enrollUrl,
      {
        action: "activate_enrollment",
        vaultId,
        keyId,
        epoch,
        keyBindingDigest: genRes.publicKeyDigestHex,
      },
      { requireWasmSha: true }
    );

    return {
      vaultId,
      keyId,
      epoch,
      publicKeyHex: genRes.publicKeyHex,
      publicKeyDigestHex: genRes.publicKeyDigestHex,
      nonExtractableCheck: genRes.nonExtractableCheck,
      reopenResult: reopenRes.reopenResult,
      walActivationGeneration: actRes.generation,
      workerAttestation: actRes.workerAttestation,
    };
  }

  // Revoke persistent P-256 identity: flush journal revocation BEFORE deleting IDB handle (WASM-SIGN-046, R1-11)
  async revokePersistentP256({ vaultId, keyId, epoch = 1, simulateCrashAfterJournalFlush = false }) {
    const enrollUrl = this._activeP256EnrollWorkerUrl();
    const { data } = await this._runOneShotWorker(
      enrollUrl,
      {
        action: "revoke_before_delete",
        vaultId,
        keyId,
        epoch,
        simulateCrashAfterJournalFlush,
      },
      { requireWasmSha: true }
    );
    return data;
  }

  // One-shot persistent Direct-PRF v3 secp256k1 enrollment via pinned Dedicated Worker:
  // Transfers owned `rawPrfOutput` and `secretScalar32` once (zero clones), seals v3 envelope
  // inside worker using fixed-memory Wasm HKDF, stages durably into OPFS, initializes WAL with
  // authenticated `(committedEnvelopeRef, committedEnvelopeDigest, minEnvelopeVersion=3)`, and
  // unconditionally terminates the worker before returning.
  async enrollPersistentDirectPrfSecp256k1(params = {}) {
    if (!params || typeof params !== "object" || Array.isArray(params)) {
      throw new SigningError(
        ErrorCode.ERR_INVALID_REQUEST,
        "enrollPersistentDirectPrfSecp256k1 requires an options object"
      );
    }
    const allowedEnrollKeys = new Set([
      "posture",
      "requireStrictTopLevel",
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
      "committedEnvelopeRef",
      "recoveryRoutes",
      "timeoutMs",
      "signal",
    ]);
    for (const key of Object.keys(params)) {
      if (!allowedEnrollKeys.has(key)) {
        throw new SigningError(
          ErrorCode.ERR_INVALID_REQUEST,
          `Unsupported controller Direct-PRF enrollment option: ${key}`,
          { requestId: params.requestId ?? null, details: { unknownKey: key } }
        );
      }
    }
    const {
      posture = null,
      requireStrictTopLevel = true,
      requestId = generateRandomId128(),
      vaultId,
      keyId,
      epoch = 1,
      keySlot,
      signingProfile,
      curve = "secp256k1",
      algorithm,
      publicKeyHex,
      secretScalar32,
      rawPrfOutput,
      verifiedPrfAssertion,
      prfEvalInput = null,
      committedEnvelopeRef = "envelope-v3.json",
      recoveryRoutes = null,
      timeoutMs = this.workerTimeoutMs,
      signal = null,
    } = params;

    const zeroAllLiveInputs = () => {
      if (rawPrfOutput instanceof Uint8Array && rawPrfOutput.buffer.byteLength > 0) rawPrfOutput.fill(0);
      if (secretScalar32 instanceof Uint8Array && secretScalar32.buffer.byteLength > 0) secretScalar32.fill(0);
    };

    try {
      const { signUrl } = this.#assertPinnedClosureVerified();
      const activePosture = posture ?? (await this.probePosture({ custodyMode: CustodyMode.PersistentOpfs }));
      if (requireStrictTopLevel) {
        assertIsolatedSigningAdmitted(activePosture, {
          allowFramedPublicOnly: false,
          custodyMode: CustodyMode.PersistentOpfs,
        });
      }

      const delegation = prepareVerifiedDirectPrfDelegation({
        rawPrfOutput,
        verifiedPrfAssertion,
        prfEvalInput,
        keySlot,
        requestId,
      });
      const scalarBuffer = prepareSingleOwnedBufferTransfer32(secretScalar32, "secretScalar32", requestId);
      if (scalarBuffer === delegation.prfBuffer) {
        throw new SigningError(
          ErrorCode.ERR_WEBAUTHN_PRF_INVALID,
          "secretScalar32 and rawPrfOutput must occupy distinct owned ArrayBuffers",
          { requestId }
        );
      }

      const workerId = `w-enroll-${generateRandomId128().slice(0, 12)}`;
      const payload = {
        type: "enroll_direct_prf_once",
        workerId,
        requestId,
        vaultId,
        keyId,
        epoch,
        keySlot,
        signingProfile,
        curve,
        algorithm,
        publicKeyHex,
        secretScalar32: scalarBuffer,
        rawPrfOutput: delegation.prfBuffer,
        verifiedPrfAssertion: delegation.sanitizedAssertion,
        prfEvalInputHex: delegation.prfEvalInputHex,
        committedEnvelopeRef,
        recoveryRoutes,
      };
      const transferables = [delegation.prfBuffer, scalarBuffer];

      const { data, terminatedBeforeRelease } = await this._runOneShotWorker(signUrl, payload, {
        timeoutMs,
        expectedResultType: "enroll_direct_prf_result",
        signal,
        requireWasmSha: true,
        transferables,
      });
      if (!terminatedBeforeRelease) {
        throw new SigningError(
          ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
          "Direct-PRF enrollment worker was not terminated before release",
          { requestId }
        );
      }
      this.terminatedWorkerIds.add(workerId);

      return {
        ok: true,
        requestId,
        vaultId: data.vaultId,
        keyId: data.keyId,
        epoch: data.epoch,
        keySlot: data.keySlot,
        committedEnvelopeRef: data.committedEnvelopeRef,
        envelope: data.envelope,
        envelopeDigest: data.envelopeDigest,
        keyBindingDigest: data.keyBindingDigest,
        prfDerivationReceipt: data.prfDerivationReceipt,
        secretScalarWipeReceipt: data.secretScalarWipeReceipt,
        walGeneration: data.walGeneration,
        directPrfWorkerDelegation: Object.freeze({
          transferredToWorkerCount: 1,
          senderBufferDetached: rawPrfOutput.buffer.byteLength === 0,
          scalarBufferDetached: secretScalar32.buffer.byteLength === 0,
          cloneCount: 0,
          rawPrfTransitedJs: true,
          closesWasmSign048: false,
          erasureBoundary: NON_UPGRADABLE_BOUNDARIES.erasure_beyond_observed_memory,
        }),
        rawPrfTransitedJs: true,
        keyEquivalentDekTransitedJs: true,
        closesWasmSign048: false,
        erasureBoundary: NON_UPGRADABLE_BOUNDARIES.erasure_beyond_observed_memory,
        workerAttestation: data.workerAttestation,
        terminatedBeforeRelease: true,
      };
    } catch (err) {
      zeroAllLiveInputs();
      throw err;
    }
  }

  // Execute one-shot signing in a fresh dedicated worker; verify pinned closure + worker attestation + receipt & terminate BEFORE releasing signature!
  async executeSigningAttempt(params = {}) {
    if (!params || typeof params !== "object" || Array.isArray(params)) {
      throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, "executeSigningAttempt requires an options object");
    }
    const allowedControllerKeys = new Set([
      "posture",
      "requireStrictTopLevel",
      "requestId",
      "inputDigestHex",
      "custodyMode",
      "profile",
      "canonicalInputBytes",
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
      "keySlot",
      "allowLegacyV1Migration",
      "legacyMigrationConsent",
      "v1OpenerCutoffEnforced",
      "committedEnvelopeRef",
      "legacyEnvelopeRef",
      "timeoutMs",
      "signal",
    ]);
    for (const key of Object.keys(params)) {
      if (!allowedControllerKeys.has(key)) {
        if (params.rawPrfOutput instanceof Uint8Array && params.rawPrfOutput.buffer.byteLength > 0) {
          params.rawPrfOutput.fill(0);
        }
        throw new SigningError(
          ErrorCode.ERR_INVALID_REQUEST,
          `Unsupported or removed controller signing option: ${key}`,
          { requestId: params.requestId ?? null, details: { unknownKey: key } }
        );
      }
    }
    const {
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
      rawPrfOutput = null,
      verifiedPrfAssertion = null,
      prfEvalInput = null,
      keySlot = null,
      allowLegacyV1Migration = false,
      legacyMigrationConsent = null,
      v1OpenerCutoffEnforced = false,
      committedEnvelopeRef = null,
      legacyEnvelopeRef = null,
      timeoutMs = this.workerTimeoutMs,
      signal = null,
    } = params;
    const zeroRawPrfIfLive = () => {
      if (rawPrfOutput instanceof Uint8Array && rawPrfOutput.buffer.byteLength > 0) {
        rawPrfOutput.fill(0);
      }
    };

    // Mandatory pinned closure precondition before ANY secret-capable signing attempt (`R1-11`).
    let signUrl;
    let activePosture;
    let directPrfDelegation = null;
    try {
      ({ signUrl } = this.#assertPinnedClosureVerified());

      if (this.fencedRequestIds.has(requestId)) {
        throw new SigningError(ErrorCode.ERR_REPLAY_DETECTED, `Attempt ${requestId} was previously fenced`, {
          requestId,
        });
      }

      const isDirectPrf = secp256k1Envelope?.schemaVersion === ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF;
      if (isDirectPrf) {
        if (wrappingKey !== null) {
          throw new SigningError(
            ErrorCode.ERR_INVALID_REQUEST,
            "Direct-PRF v3 controller signing refuses v2 wrappingKey",
            { requestId }
          );
        }
        directPrfDelegation = prepareVerifiedDirectPrfDelegation({
          rawPrfOutput,
          verifiedPrfAssertion,
          prfEvalInput,
          keySlot: keySlot ?? secp256k1Envelope?.keySlot ?? null,
          requestId,
        });
      } else if (rawPrfOutput !== null || verifiedPrfAssertion !== null) {
        throw new SigningError(
          ErrorCode.ERR_INVALID_REQUEST,
          "Direct-PRF delegation options require a schemaVersion=3 envelope",
          { requestId }
        );
      }

      activePosture = posture ?? (await this.probePosture({ custodyMode }));
      if (requireStrictTopLevel) {
        assertIsolatedSigningAdmitted(activePosture, {
          allowFramedPublicOnly: false,
          custodyMode,
        });
      }
    } catch (err) {
      zeroRawPrfIfLive();
      throw err;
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
        ...(directPrfDelegation
          ? {
              rawPrfOutput: directPrfDelegation.prfBuffer,
              verifiedPrfAssertion: directPrfDelegation.sanitizedAssertion,
              prfEvalInputHex: directPrfDelegation.prfEvalInputHex,
              keySlot: keySlot ?? secp256k1Envelope.keySlot,
            }
          : {}),
        ...(allowLegacyV1Migration ? { allowLegacyV1Migration: true } : {}),
        ...(legacyMigrationConsent !== null ? { legacyMigrationConsent } : {}),
        ...(v1OpenerCutoffEnforced ? { v1OpenerCutoffEnforced: true } : {}),
        ...(committedEnvelopeRef !== null ? { committedEnvelopeRef } : {}),
        ...(legacyEnvelopeRef !== null ? { legacyEnvelopeRef } : {}),
      };

      const outcome = await this._runOneShotWorker(signUrl, payload, {
        timeoutMs,
        existingWorker: assignedWorker,
        expectedResultType: "sign_once_result",
        signal,
        requireWasmSha: true,
        transferables: directPrfDelegation ? directPrfDelegation.transferables : [],
      });
      res = outcome.data;
      terminatedBeforeRelease = outcome.terminatedBeforeRelease === true;
    } catch (err) {
      zeroRawPrfIfLive();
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
      migratedEnvelope: res.migratedEnvelope ?? null,
      walMigrationRetirement: res.walMigrationRetirement ?? null,
      workerAttestation: res.workerAttestation,
      isolation_posture: activePosture.isolation_posture,
      posture: activePosture,
      artifactKind: res.artifactKind,
      custodyMode: res.custodyMode,
      ephemeralReport: res.ephemeralReport,
      walCommit: res.walCommit,
      ...(directPrfDelegation
        ? {
            directPrfWorkerDelegation: Object.freeze({
              transferredToWorkerCount: 1,
              senderBufferDetached: rawPrfOutput.buffer.byteLength === 0,
              cloneCount: 0,
              rawPrfTransitedJs: true,
              closesWasmSign048: false,
              erasureBoundary: NON_UPGRADABLE_BOUNDARIES.erasure_beyond_observed_memory,
            }),
          }
        : {}),
      terminatedBeforeRelease: true,
      usedStandbyWorker: fromStandby,
    };
  }
}

export { PLAIN_SIGNING_WORKER_URL };
