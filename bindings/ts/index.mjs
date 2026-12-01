// @silverfire/crypto — Zero-Dependency Typed Public Verification & Safe Multicore ESM SDK
// Self-contained package bundling compiled Silverfire ECDSA (`./runtime/ecdsa_mbt.mjs`)
// and the WasmGC/JS safe multicore pool (`./runtime/mt_web/host/mt_pool.mjs`).
// Public verification ONLY: `SF_CAP_CUSTODY_SIGN` is statically omitted on Web/JS.

import { ecdsa_verify_profile } from "./runtime/ecdsa_mbt.mjs";
import {
  HostToWorkerMsgType,
  MtBatchError,
  MtOpKind,
  MtWebPool,
  VERDICT_INVALID_ITEM,
  WorkerToHostMsgType,
  bytesToHex,
  decodeHostToWorker,
  decodeWorkerToHost,
  loadMoonBitKernel,
  normalizeCustomVerdict,
} from "./runtime/mt_web/host/mt_pool.mjs";

export const SF_ABI_MAJOR = 1;
export const SF_ABI_MINOR = 0;
export const SF_ABI_VERSION = 0x00010000;

export const SF_CAP_SHA256 = 1n << 0n;
export const SF_CAP_ECDSA_VERIFY = 1n << 1n;
export const SF_CAP_MT_POOL = 1n << 2n;
export const SF_CAP_CUSTODY_SIGN = 1n << 3n;
export const SF_CAP_PROVISIONED_HMAC = 1n << 4n;
export const SF_WEB_CAPABILITIES =
  SF_CAP_SHA256 | SF_CAP_ECDSA_VERIFY | SF_CAP_MT_POOL;

export const SfStatus = Object.freeze({
  OK: 0,
  ERR_BAD_ABI: -1,
  ERR_BAD_ARG: -2,
  ERR_BUFFER_TOO_SMALL: -3,
  ERR_CLOSED: -4,
  ERR_DEADLINE: -5,
  ERR_WORKER_FAULT: -6,
  ERR_UNSUPPORTED: -7,
  ERR_SPAWN_FAILED: -8,
  ERR_HANDSHAKE_MISMATCH: -9,
  ERR_CANCELLED: -10,
});

export const SfVerifyOutcome = Object.freeze({
  VALID: 0,
  INVALID_SIGNATURE: 1,
  MALFORMED_INPUT: 2,
});

export const SfProfile = Object.freeze({
  SECP256K1_CIP49: 1,
  SECP256K1_BITCOIN_DER: 2,
  P256_DER: 3,
});

export {
  HostToWorkerMsgType,
  MtOpKind,
  VERDICT_INVALID_ITEM,
  WorkerToHostMsgType,
  bytesToHex,
  decodeHostToWorker,
  decodeWorkerToHost,
  normalizeCustomVerdict,
};

const UTF8_ENCODER = new TextEncoder();

export class SilverfireError extends Error {
  constructor(status, kind, message, details = null) {
    super(message);
    this.name = "SilverfireError";
    this.status = status;
    this.kind = kind;
    this.details = details;
  }
}

function mapMtError(err) {
  if (err instanceof SilverfireError) return err;
  if (err instanceof MtBatchError) {
    const map = {
      InvalidConfig: SfStatus.ERR_BAD_ARG,
      SpawnFailed: SfStatus.ERR_SPAWN_FAILED,
      HandshakeMismatch: SfStatus.ERR_HANDSHAKE_MISMATCH,
      WorkerLost: SfStatus.ERR_WORKER_FAULT,
      DeadlineExceeded: SfStatus.ERR_DEADLINE,
      ProtocolError: SfStatus.ERR_WORKER_FAULT,
      Cancelled: SfStatus.ERR_CANCELLED,
    };
    const status = map[err.kind] ?? SfStatus.ERR_WORKER_FAULT;
    return new SilverfireError(status, err.kind, err.message, err.details);
  }
  return new SilverfireError(
    SfStatus.ERR_WORKER_FAULT,
    "InternalError",
    String(err?.message ?? err),
  );
}

export function getAbiVersion() {
  return SF_ABI_VERSION;
}

export function getWebCapabilities() {
  return SF_WEB_CAPABILITIES;
}

const STRICT_HEX_RE = /^[0-9a-fA-F]*$/;

export function hexToBytes(hex) {
  if (typeof hex !== "string") {
    throw new SilverfireError(SfStatus.ERR_BAD_ARG, "InvalidHex", "hex input must be a string");
  }
  const clean = hex.startsWith("0x") || hex.startsWith("0X") ? hex.slice(2) : hex;
  if (clean.length % 2 !== 0 || !STRICT_HEX_RE.test(clean)) {
    throw new SilverfireError(
      SfStatus.ERR_BAD_ARG,
      "InvalidHex",
      "hex string must contain only even-length hexadecimal characters",
    );
  }
  const out = new Uint8Array(clean.length / 2);
  for (let i = 0; i < out.length; i++) {
    out[i] = Number.parseInt(clean.slice(i * 2, i * 2 + 2), 16);
  }
  return out;
}

function normalizeHexArg(value) {
  if (typeof value === "string") {
    return value.startsWith("0x") || value.startsWith("0X") ? value.slice(2) : value;
  }
  if (value instanceof Uint8Array) {
    return bytesToHex(value);
  }
  if (value instanceof ArrayBuffer) {
    return bytesToHex(new Uint8Array(value));
  }
  throw new SilverfireError(
    SfStatus.ERR_BAD_ARG,
    "InvalidArgument",
    "expected Uint8Array or hex string",
  );
}

function normalizeByteArg(value) {
  if (value instanceof Uint8Array) return value;
  if (value instanceof ArrayBuffer) return new Uint8Array(value);
  if (typeof value === "string") return hexToBytes(value);
  throw new SilverfireError(
    SfStatus.ERR_BAD_ARG,
    "InvalidArgument",
    "expected Uint8Array, ArrayBuffer, or hex string",
  );
}

function normalizeMessageBytes(message) {
  if (message instanceof Uint8Array) return message;
  if (message instanceof ArrayBuffer) return new Uint8Array(message);
  if (typeof message === "string") return UTF8_ENCODER.encode(message);
  throw new SilverfireError(
    SfStatus.ERR_BAD_ARG,
    "InvalidArgument",
    "message must be Uint8Array, ArrayBuffer, or UTF-8 string",
  );
}

function parseProfileResult(jsonStr) {
  const parsed = JSON.parse(jsonStr);
  if (parsed.outcome === "Valid") {
    return Object.freeze({
      outcome: "Valid",
      outcomeCode: SfVerifyOutcome.VALID,
      protocolCode: parsed.code ?? 0,
      reason: String(parsed.reason ?? "Valid"),
      valid: true,
    });
  }
  if (parsed.outcome === "InvalidSignature") {
    return Object.freeze({
      outcome: "InvalidSignature",
      outcomeCode: SfVerifyOutcome.INVALID_SIGNATURE,
      protocolCode: parsed.code ?? 4003,
      reason: String(parsed.reason ?? "InvalidSignature"),
      valid: false,
    });
  }
  return Object.freeze({
    outcome: "MalformedInput",
    outcomeCode: SfVerifyOutcome.MALFORMED_INPUT,
    protocolCode: parsed.code ?? 1001,
    reason: String(parsed.reason ?? "MalformedInput"),
    valid: false,
  });
}

let cachedShaKernelPromise = null;

async function getDefaultShaKernel() {
  if (!cachedShaKernelPromise) {
    cachedShaKernelPromise = loadMoonBitKernel({ backend: "wasm-gc" });
  }
  return cachedShaKernelPromise;
}

export async function sha256(message) {
  // Snapshot caller buffer before awaiting async kernel load (D3-16).
  const snapshot = normalizeMessageBytes(message).slice();
  const kernel = await getDefaultShaKernel();
  return kernel.sha256Item(snapshot);
}

export async function sha256Hex(message) {
  return bytesToHex(await sha256(message));
}

export function verifyEcdsaCip49(publicKey33, digest32, signature64) {
  return parseProfileResult(
    ecdsa_verify_profile(
      "Secp256k1Cip49",
      normalizeHexArg(publicKey33),
      normalizeHexArg(digest32),
      normalizeHexArg(signature64),
    ),
  );
}

export function verifyEcdsaBitcoinDer(publicKey, digest32, derSignature) {
  return parseProfileResult(
    ecdsa_verify_profile(
      "Secp256k1BitcoinDer",
      normalizeHexArg(publicKey),
      normalizeHexArg(digest32),
      normalizeHexArg(derSignature),
    ),
  );
}

export function verifyEcdsaSecp256k1Der(publicKey, digest32, derSignature) {
  return parseProfileResult(
    ecdsa_verify_profile(
      "Secp256k1BitcoinDer",
      normalizeHexArg(publicKey),
      normalizeHexArg(digest32),
      normalizeHexArg(derSignature),
    ),
  );
}

export function verifyEcdsaP256Der(publicKey, digest32, derSignature) {
  return parseProfileResult(
    ecdsa_verify_profile(
      "P256Der",
      normalizeHexArg(publicKey),
      normalizeHexArg(digest32),
      normalizeHexArg(derSignature),
    ),
  );
}

export function verifyEcdsa(profile, publicKey, digest32, signature) {
  if (profile === SfProfile.SECP256K1_CIP49) {
    return verifyEcdsaCip49(publicKey, digest32, signature);
  }
  if (profile === SfProfile.SECP256K1_BITCOIN_DER) {
    return verifyEcdsaBitcoinDer(publicKey, digest32, signature);
  }
  if (profile === SfProfile.P256_DER) {
    return verifyEcdsaP256Der(publicKey, digest32, signature);
  }
  throw new SilverfireError(
    SfStatus.ERR_BAD_ARG,
    "InvalidProfile",
    `unsupported SfProfile code: ${profile}`,
  );
}

export function encodeEcdsaBatchItem(profile, publicKey, digest32, signature) {
  if (
    profile !== SfProfile.SECP256K1_CIP49 &&
    profile !== SfProfile.SECP256K1_BITCOIN_DER &&
    profile !== SfProfile.P256_DER
  ) {
    throw new SilverfireError(
      SfStatus.ERR_BAD_ARG,
      "InvalidProfile",
      `unsupported SfProfile code: ${profile}`,
    );
  }
  const pub = normalizeByteArg(publicKey);
  const digest = normalizeByteArg(digest32);
  const sig = normalizeByteArg(signature);
  const total = 16 + pub.byteLength + digest.byteLength + sig.byteLength;
  const buf = new ArrayBuffer(total);
  const out = new Uint8Array(buf);
  const view = new DataView(buf);
  let pos = 0;
  view.setUint32(pos, profile >>> 0, true);
  pos += 4;
  view.setUint32(pos, pub.byteLength >>> 0, true);
  pos += 4;
  out.set(pub, pos);
  pos += pub.byteLength;
  view.setUint32(pos, digest.byteLength >>> 0, true);
  pos += 4;
  out.set(digest, pos);
  pos += digest.byteLength;
  view.setUint32(pos, sig.byteLength >>> 0, true);
  pos += 4;
  out.set(sig, pos);
  return out;
}

const ECDSA_WORKER_VERIFIER_URL = new URL(
  "./ecdsa_worker_verifier.mjs",
  import.meta.url,
).href;

export async function openMtPool(config = {}) {
  try {
    const verifyModuleUrl =
      config.verifyModuleUrl ??
      (config.mode === "ecdsa" ? ECDSA_WORKER_VERIFIER_URL : null);
    const inner = await MtWebPool.open({
      workers: config.workers ?? 1,
      chunkSize: config.chunkSize ?? 16,
      deadlineMs: config.deadlineMs ?? 30_000,
      backend: config.backend ?? "wasm-gc",
      runtime: config.runtime,
      wasmUrl: config.wasmUrl,
      jsModuleUrl: config.jsModuleUrl,
      expectedBuildDigest: config.expectedBuildDigest,
      expectedTableDigest: config.expectedTableDigest,
      expectedArtifactDigest: config.expectedArtifactDigest,
      expectedVerifierDigest: config.expectedVerifierDigest,
      verifyModuleUrl,
      verifyExportName: config.verifyExportName ?? "verifyItem",
    });

    return {
      get workers() {
        return inner.workers;
      },
      get activeWorkers() {
        return inner.activeWorkers;
      },
      get backend() {
        return inner.backend;
      },
      get runtime() {
        return inner.runtime;
      },
      get closed() {
        return inner.closed;
      },
      get buildDigest() {
        return inner.buildDigest;
      },
      get artifactDigest() {
        return inner.artifactDigest;
      },
      get tableDigest() {
        return inner.tableDigest;
      },
      get verifierDigest() {
        return inner.verifierDigest;
      },
      async runBatch(opKind, items, options = {}) {
        try {
          return await inner.runBatch(opKind, items, options);
        } catch (err) {
          throw mapMtError(err);
        }
      },
      async runSha256Batch(items, options = {}) {
        try {
          return await inner.runBatch(MtOpKind.Sha256, items, options);
        } catch (err) {
          throw mapMtError(err);
        }
      },
      async runEcdsaBatch(opKind, encodedItems, options = {}) {
        try {
          return await inner.runBatch(opKind, encodedItems, options);
        } catch (err) {
          throw mapMtError(err);
        }
      },
      async cancelActiveBatch() {
        try {
          await inner.cancelActiveBatch();
        } catch (err) {
          throw mapMtError(err);
        }
      },
      async close() {
        await inner.close();
      },
    };
  } catch (err) {
    throw mapMtError(err);
  }
}
