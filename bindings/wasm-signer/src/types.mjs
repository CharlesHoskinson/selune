// Closed types, frozen ABI layout constants, stable error codes, and
// non-upgradable trust boundary declarations for @selune/wasm-signer (v0.3.1).

export const PROTOCOL_VERSION = 1;
export const ENVELOPE_SCHEMA_VERSION_V1 = 1;
export const ENVELOPE_SCHEMA_VERSION_V2 = 2;
export const ENVELOPE_SCHEMA_VERSION = ENVELOPE_SCHEMA_VERSION_V2;
export const ENVELOPE_VERSION = ENVELOPE_SCHEMA_VERSION_V2;
export const WAL_FORMAT_VERSION = 1;
export const CLEANUP_INVENTORY_VERSION = 1;

export const CustodyMode = Object.freeze({
  PersistentOpfs: "PersistentOpfs",
  EphemeralSessionMode: "EphemeralSessionMode",
});

export const IsolationPosture = Object.freeze({
  StrictTopLevelSigner: "StrictTopLevelSigner",
  CrossOriginIsolatedFrame: "CrossOriginIsolatedFrame",
  StaticPublicClient: "StaticPublicClient",
  Unavailable: "Unavailable",
});

export const KeyAlgorithm = Object.freeze({
  P256Ecdsa: "P256Ecdsa",
  Secp256k1Ecdsa: "Secp256k1Ecdsa",
  Secp256k1Bip340: "Secp256k1Bip340",
});

export const SigningProfile = Object.freeze({
  P256TranscriptP1363: "P256TranscriptP1363",
  P256TranscriptStrictDer: "P256TranscriptStrictDer",
  Secp256k1TranscriptP1363: "Secp256k1TranscriptP1363",
  Secp256k1TranscriptStrictDer: "Secp256k1TranscriptStrictDer",
  Secp256k1Cip49Digest: "Secp256k1Cip49Digest",
  Bip340Message32: "Bip340Message32",
});

export const ProfileId = Object.freeze({
  [SigningProfile.P256TranscriptP1363]: 1,
  [SigningProfile.P256TranscriptStrictDer]: 2,
  [SigningProfile.Secp256k1TranscriptP1363]: 3,
  [SigningProfile.Secp256k1TranscriptStrictDer]: 4,
  [SigningProfile.Secp256k1Cip49Digest]: 5,
  [SigningProfile.Bip340Message32]: 6,
});

export const ProfileById = Object.freeze({
  1: SigningProfile.P256TranscriptP1363,
  2: SigningProfile.P256TranscriptStrictDer,
  3: SigningProfile.Secp256k1TranscriptP1363,
  4: SigningProfile.Secp256k1TranscriptStrictDer,
  5: SigningProfile.Secp256k1Cip49Digest,
  6: SigningProfile.Bip340Message32,
});

export const ProfileAlgorithm = Object.freeze({
  [SigningProfile.P256TranscriptP1363]: KeyAlgorithm.P256Ecdsa,
  [SigningProfile.P256TranscriptStrictDer]: KeyAlgorithm.P256Ecdsa,
  [SigningProfile.Secp256k1TranscriptP1363]: KeyAlgorithm.Secp256k1Ecdsa,
  [SigningProfile.Secp256k1TranscriptStrictDer]: KeyAlgorithm.Secp256k1Ecdsa,
  [SigningProfile.Secp256k1Cip49Digest]: KeyAlgorithm.Secp256k1Ecdsa,
  [SigningProfile.Bip340Message32]: KeyAlgorithm.Secp256k1Bip340,
});

export const WrappingMethod = Object.freeze({
  WebAuthnPrfV1: "WebAuthnPrfV1",
  Argon2idV1: "Argon2idV1",
  Pbkdf2Sha256V1: "Pbkdf2Sha256V1",
});

export const WasmLifecycleState = Object.freeze({
  IDLE: 0,
  BEGUN: 1,
  SIGNED_VERIFIED: 2,
  CLEARED: 3,
  FAILED: 4,
});

// Exact frozen linear-memory layout (selune-wasm-signer-abi-v1)
export const ABI_CONSTANTS = Object.freeze({
  ABI_VERSION: 1,
  WASM_MEMORY_PAGES: 64,
  WASM_MEMORY_BYTES: 4194304,
  HEAP_START_ADDRESS: 1310720,
  SECRET_ARENA_PTR: 4096,
  SECRET_ARENA_LEN: 8192,
  SECRET_KEY_PTR: 4096,
  SECRET_KEY_LEN: 32,
  ENTROPY_PTR: 4128,
  ENTROPY_LEN: 256,
  SENTINEL_PTR: 4608,
  SENTINEL_LEN: 64,
  ENVELOPE_KEY_PTR: 4736,
  ENVELOPE_KEY_LEN: 32,
  ENVELOPE_IV_PTR: 4800,
  ENVELOPE_IV_LEN: 12,
  ENVELOPE_CT_PTR: 4864,
  ENVELOPE_CT_LEN: 48,
  ENVELOPE_AAD_PTR: 5120,
  ENVELOPE_AAD_MAX: 4096,
  ENVELOPE_SCRATCH_END: 9216,
  PUBKEY_IN_PTR: 12288,
  PUBKEY_IN_MAX_LEN: 65,
  DIGEST_IN_PTR: 12416,
  DIGEST_IN_LEN: 32,
  RAW_SIG_IN_PTR: 12544,
  RAW_SIG_IN_LEN: 64,
  SIG_OUT_PTR: 12672,
  SIG_OUT_MAX_LEN: 128,
  PUBKEY_OUT_PTR: 12800,
  PUBKEY_OUT_MAX_LEN: 65,
  TRANSCRIPT_PTR: 16384,
  MAX_TRANSCRIPT_BYTES: 1048576,
  MAX_ENVELOPE_BYTES: 4096,
  ATTEMPT_FLAG_PREHASH_CAP: 1,
});

export const WasmAbiErrorCode = Object.freeze({
  OK: 0,
  ERR_SINGLE_ATTEMPT_VIOLATION: -10,
  ERR_INVALID_STATE: -11,
  ERR_UNSUPPORTED_PROFILE: -12,
  ERR_INVALID_REQUEST: -13,
  ERR_KEY_MISMATCH: -14,
  ERR_UNAUTHORIZED_PREHASH: -15,
  ERR_ENTROPY_INVALID: -16,
  ERR_ZERO_COMPONENT: -17,
  ERR_VERIFY_FAILED: -18,
  ERR_ENCODING_FAILED: -19,
  ERR_ENVELOPE_AUTH_FAILED: -20,
});

export const ErrorCode = Object.freeze({
  ERR_UNSUPPORTED_TARGET: "ERR_UNSUPPORTED_TARGET",
  ERR_POSTURE_UNAVAILABLE: "ERR_POSTURE_UNAVAILABLE",
  ERR_INSECURE_CONTEXT: "ERR_INSECURE_CONTEXT",
  ERR_INVALID_ORIGIN: "ERR_INVALID_ORIGIN",
  ERR_INVALID_CHANNEL: "ERR_INVALID_CHANNEL",
  ERR_INVALID_REQUEST: "ERR_INVALID_REQUEST",
  ERR_PAYLOAD_TOO_LARGE: "ERR_PAYLOAD_TOO_LARGE",
  ERR_UNSUPPORTED_PROFILE: "ERR_UNSUPPORTED_PROFILE",
  ERR_UNAUTHORIZED_PREHASH: "ERR_UNAUTHORIZED_PREHASH",
  ERR_REPLAY_DETECTED: "ERR_REPLAY_DETECTED",
  ERR_APPROVAL_INVALID: "ERR_APPROVAL_INVALID",
  ERR_APPROVAL_EXPIRED: "ERR_APPROVAL_EXPIRED",
  ERR_APPROVAL_CONSUMED: "ERR_APPROVAL_CONSUMED",
  ERR_KEY_MISMATCH: "ERR_KEY_MISMATCH",
  ERR_EPOCH_MISMATCH: "ERR_EPOCH_MISMATCH",
  ERR_KEY_NOT_ACTIVE: "ERR_KEY_NOT_ACTIVE",
  ERR_KEY_REVOKED: "ERR_KEY_REVOKED",
  ERR_STORAGE_LOCK_FAILED: "ERR_STORAGE_LOCK_FAILED",
  ERR_STORAGE_FAILURE: "ERR_STORAGE_FAILURE",
  ERR_REPLAY_FENCE_FULL: "ERR_REPLAY_FENCE_FULL",
  ERR_WAL_CORRUPT: "ERR_WAL_CORRUPT",
  ERR_WAL_DIVERGENT: "ERR_WAL_DIVERGENT",
  ERR_WAL_REGRESSION: "ERR_WAL_REGRESSION",
  ERR_WAL_COUNTER_WRAP: "ERR_WAL_COUNTER_WRAP",
  ERR_WAL_MISSING_KEY: "ERR_WAL_MISSING_KEY",
  ERR_VAULT_FENCED: "ERR_VAULT_FENCED",
  ERR_ENVELOPE_MALFORMED: "ERR_ENVELOPE_MALFORMED",
  ERR_ENVELOPE_AUTH_FAILED: "ERR_ENVELOPE_AUTH_FAILED",
  ERR_KDF_PARAMS_UNSUPPORTED: "ERR_KDF_PARAMS_UNSUPPORTED",
  ERR_PASSPHRASE_NOT_OPTED_IN: "ERR_PASSPHRASE_NOT_OPTED_IN",
  ERR_WEBAUTHN_FAILED: "ERR_WEBAUTHN_FAILED",
  ERR_WEBAUTHN_PRF_INVALID: "ERR_WEBAUTHN_PRF_INVALID",
  ERR_WEBAUTHN_POLICY_DENIED: "ERR_WEBAUTHN_POLICY_DENIED",
  ERR_ENTROPY_INVALID: "ERR_ENTROPY_INVALID",
  ERR_ZERO_COMPONENT: "ERR_ZERO_COMPONENT",
  ERR_VERIFY_FAILED: "ERR_VERIFY_FAILED",
  ERR_ENCODING_FAILED: "ERR_ENCODING_FAILED",
  ERR_SINGLE_ATTEMPT_VIOLATION: "ERR_SINGLE_ATTEMPT_VIOLATION",
  ERR_INVALID_STATE: "ERR_INVALID_STATE",
  ERR_OMITTED_WIPE_DETECTED: "ERR_OMITTED_WIPE_DETECTED",
  ERR_CLEANUP_VERIFICATION_FAILED: "ERR_CLEANUP_VERIFICATION_FAILED",
  ERR_WORKER_DIED: "ERR_WORKER_DIED",
  ERR_WORKER_TIMEOUT: "ERR_WORKER_TIMEOUT",
  ERR_WASM_MANIFEST_MISMATCH: "ERR_WASM_MANIFEST_MISMATCH",
  ERR_WASM_MEMORY_INVARIANT: "ERR_WASM_MEMORY_INVARIANT",
  ERR_P256_EXTRACTABLE_KEY: "ERR_P256_EXTRACTABLE_KEY",
});

// Permanent trust boundaries (WASM-SIGN-030, 047, 048, 049)
export const NON_UPGRADABLE_BOUNDARIES = Object.freeze({
  process_placement: "NonUpgradableEvidence",
  erasure_beyond_observed_memory: "NonUpgradableEvidence",
  whole_store_freshness: "NonUpgradableEvidence",
  browser_os_integrity: "NonUpgradableEvidence",
  signer_origin_assets: "NonUpgradableEvidence",
  webcrypto_handle_protection: "NonUpgradableEvidence",
  authenticator_semantics: "NonUpgradableEvidence",
  entropy_quality: "NonUpgradableEvidence",
  microarchitectural_leakage: "NonUpgradableEvidence",
});

export class SigningError extends Error {
  constructor(code, message, options = {}) {
    super(message);
    this.name = "SigningError";
    this.code = code;
    this.posture = options.posture ?? null;
    this.requestId = options.requestId ?? null;
    this.details = options.details ?? null;
  }

  toJSON() {
    return {
      ok: false,
      code: this.code,
      message: this.message,
      posture: this.posture,
      requestId: this.requestId,
      details: this.details,
    };
  }
}

export function wasmCodeToSigningError(abiCode, context = "") {
  const prefix = context ? `${context}: ` : "";
  switch (abiCode) {
    case WasmAbiErrorCode.ERR_SINGLE_ATTEMPT_VIOLATION:
      return new SigningError(ErrorCode.ERR_SINGLE_ATTEMPT_VIOLATION, `${prefix}single-attempt violation (${abiCode})`);
    case WasmAbiErrorCode.ERR_INVALID_STATE:
      return new SigningError(ErrorCode.ERR_INVALID_STATE, `${prefix}invalid wasm lifecycle state (${abiCode})`);
    case WasmAbiErrorCode.ERR_UNSUPPORTED_PROFILE:
      return new SigningError(ErrorCode.ERR_UNSUPPORTED_PROFILE, `${prefix}unsupported signing profile (${abiCode})`);
    case WasmAbiErrorCode.ERR_INVALID_REQUEST:
      return new SigningError(ErrorCode.ERR_INVALID_REQUEST, `${prefix}invalid request parameters (${abiCode})`);
    case WasmAbiErrorCode.ERR_KEY_MISMATCH:
      return new SigningError(ErrorCode.ERR_KEY_MISMATCH, `${prefix}secret/public key mismatch (${abiCode})`);
    case WasmAbiErrorCode.ERR_UNAUTHORIZED_PREHASH:
      return new SigningError(ErrorCode.ERR_UNAUTHORIZED_PREHASH, `${prefix}unauthorized prehash request (${abiCode})`);
    case WasmAbiErrorCode.ERR_ENTROPY_INVALID:
      return new SigningError(ErrorCode.ERR_ENTROPY_INVALID, `${prefix}invalid or exhausted entropy (${abiCode})`);
    case WasmAbiErrorCode.ERR_ZERO_COMPONENT:
      return new SigningError(ErrorCode.ERR_ZERO_COMPONENT, `${prefix}zero nonce, component, or blinding factor (${abiCode})`);
    case WasmAbiErrorCode.ERR_VERIFY_FAILED:
      return new SigningError(ErrorCode.ERR_VERIFY_FAILED, `${prefix}post-sign verification failed (${abiCode})`);
    case WasmAbiErrorCode.ERR_ENCODING_FAILED:
      return new SigningError(ErrorCode.ERR_ENCODING_FAILED, `${prefix}strict DER encoding/round-trip failed (${abiCode})`);
    case WasmAbiErrorCode.ERR_ENVELOPE_AUTH_FAILED:
      return new SigningError(ErrorCode.ERR_ENVELOPE_AUTH_FAILED, `${prefix}in-Wasm AES-256-GCM envelope authentication failed (${abiCode})`);
    default:
      return new SigningError(ErrorCode.ERR_INVALID_REQUEST, `${prefix}unexpected wasm ABI error (${abiCode})`);
  }
}

export function assertEnumValue(enumObj, value, label, errorCode = ErrorCode.ERR_INVALID_REQUEST) {
  if (typeof value !== "string" || !Object.values(enumObj).includes(value)) {
    throw new SigningError(errorCode, `Invalid ${label}: ${String(value)}`);
  }
  return value;
}

export function toUint8Array(input, label = "bytes") {
  if (input instanceof Uint8Array) {
    return input;
  }
  if (input instanceof ArrayBuffer) {
    return new Uint8Array(input);
  }
  if (ArrayBuffer.isView(input)) {
    return new Uint8Array(input.buffer, input.byteOffset, input.byteLength);
  }
  throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, `${label} must be a Uint8Array or ArrayBuffer`);
}

export function bytesToHex(bytes) {
  const u8 = toUint8Array(bytes);
  let out = "";
  for (let i = 0; i < u8.length; i += 1) {
    out += u8[i].toString(16).padStart(2, "0");
  }
  return out;
}

export function hexToBytes(hex, label = "hex") {
  if (typeof hex !== "string" || hex.length % 2 !== 0 || !/^[0-9a-fA-F]*$/.test(hex)) {
    throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, `${label} must be an even-length hex string`);
  }
  const out = new Uint8Array(hex.length / 2);
  for (let i = 0; i < out.length; i += 1) {
    out[i] = Number.parseInt(hex.slice(i * 2, i * 2 + 2), 16);
  }
  return out;
}

export function constantTimeEqual(a, b) {
  const ua = toUint8Array(a);
  const ub = toUint8Array(b);
  if (ua.length !== ub.length) {
    return false;
  }
  let diff = 0;
  for (let i = 0; i < ua.length; i += 1) {
    diff |= ua[i] ^ ub[i];
  }
  return diff === 0;
}

// Fixed-length OR reduction across the entire range [offset, offset + length).
// Uses an 8x unrolled BigUint64Array 64-bit word reduction tree with exact head/tail
// byte handling for non-8-byte-aligned views/lengths (zero short-circuiting).
export function orReduceRange(u8, offset = 0, length = u8.byteLength - offset) {
  if (!(u8 instanceof Uint8Array)) {
    throw new SigningError(ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED, "orReduceRange requires Uint8Array");
  }
  if (offset < 0 || length < 0 || offset + length > u8.byteLength) {
    throw new SigningError(ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED, "orReduceRange out of bounds");
  }
  const end = offset + length;
  let pos = offset;
  let acc = 0;

  if (length >= 16 && typeof BigUint64Array === "function") {
    // 1. Reduce unaligned leading head bytes until (byteOffset + pos) is 8-byte aligned.
    const baseOff = u8.byteOffset;
    while (pos < end && ((baseOff + pos) & 7) !== 0) {
      acc |= u8[pos];
      pos += 1;
    }

    // 2. 8x unrolled BigUint64Array 64-bit word OR reduction (BigInt.asUintN keeps V8 unboxed).
    const qwords = (end - pos) >>> 3;
    if (qwords > 0) {
      const u64 = new BigUint64Array(u8.buffer, baseOff + pos, qwords);
      let acc64 = 0n;
      const unrollLimit = qwords & ~7;
      let i = 0;
      for (; i < unrollLimit; i += 8) {
        const g0 = BigInt.asUintN(
          64,
          BigInt.asUintN(64, u64[i] | u64[i + 1]) | BigInt.asUintN(64, u64[i + 2] | u64[i + 3])
        );
        const g1 = BigInt.asUintN(
          64,
          BigInt.asUintN(64, u64[i + 4] | u64[i + 5]) | BigInt.asUintN(64, u64[i + 6] | u64[i + 7])
        );
        acc64 = BigInt.asUintN(64, acc64 | BigInt.asUintN(64, g0 | g1));
      }
      for (; i < qwords; i += 1) {
        acc64 = BigInt.asUintN(64, acc64 | u64[i]);
      }
      const w32 = Number(acc64 & 0xffffffffn) | Number((acc64 >> 32n) & 0xffffffffn);
      acc |= (w32 | (w32 >>> 8) | (w32 >>> 16) | (w32 >>> 24)) & 0xff;
      pos += qwords << 3;
    }
  }

  // 3. Reduce any remaining trailing bytes (< 8 bytes, or short ranges < 16 bytes).
  while (pos < end) {
    acc |= u8[pos];
    pos += 1;
  }
  return acc;
}

export function isAllZero(u8) {
  const view = toUint8Array(u8);
  return orReduceRange(view, 0, view.byteLength) === 0;
}

export function zeroAndVerifyBuffer(buf, label = "secret_buffer") {
  const view = buf instanceof ArrayBuffer ? new Uint8Array(buf) : toUint8Array(buf, label);
  view.fill(0);
  const orReduction = orReduceRange(view, 0, view.byteLength);
  if (orReduction !== 0) {
    throw new SigningError(
      ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
      `Failed to zero ${label} (OR reduction=${orReduction})`
    );
  }
  return {
    label,
    byteLength: view.byteLength,
    orReduction,
    cleared: true,
  };
}
