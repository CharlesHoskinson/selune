// Versioned request framing, canonical domain-separated transcript builder,
// 128-bit session/request IDs, monotonic session sequence, and one-use ApprovedAttempt binding
// (WASM-SIGN-019, 020, 021, 038).

import {
  ABI_CONSTANTS,
  ErrorCode,
  KeyAlgorithm,
  PROTOCOL_VERSION,
  ProfileAlgorithm,
  SigningError,
  SigningProfile,
  assertEnumValue,
  bytesToHex,
  constantTimeEqual,
  toUint8Array,
} from "./types.mjs";

const TEXT_ENCODER = new TextEncoder();
const TRANSCRIPT_DOMAIN_PREFIX = TEXT_ENCODER.encode("SELUNE-TRANSCRIPT-V1\0");
const ZERO_ID_128 = "00000000000000000000000000000000";
const ALL_FF_ID_128 = "ffffffffffffffffffffffffffffffff";

const ALLOWED_REQUEST_FIELDS = new Set([
  "version",
  "sessionId",
  "requestId",
  "sequence",
  "relyingOrigin",
  "keyId",
  "keyEpoch",
  "algorithm",
  "profile",
  "purpose",
  "payload",
  "digest32",
  "prehashAuthorized",
  "deadlineMs",
]);

export function generateRandomId128(cryptoObj = globalThis.crypto) {
  if (!cryptoObj || typeof cryptoObj.getRandomValues !== "function") {
    throw new SigningError(ErrorCode.ERR_ENTROPY_INVALID, "CSPRNG unavailable for 128-bit identifier generation");
  }
  const buf = new Uint8Array(16);
  for (let tries = 0; tries < 8; tries += 1) {
    cryptoObj.getRandomValues(buf);
    const hex = bytesToHex(buf);
    if (hex !== ZERO_ID_128 && hex !== ALL_FF_ID_128) {
      return hex;
    }
  }
  throw new SigningError(ErrorCode.ERR_ENTROPY_INVALID, "CSPRNG failed to generate non-reserved 128-bit identifier");
}

export function validateId128(id, label = "id") {
  if (typeof id !== "string" || !/^[0-9a-f]{32}$/.test(id)) {
    throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, `${label} must be 32 lowercase hex characters (128-bit)`);
  }
  if (id === ZERO_ID_128 || id === ALL_FF_ID_128) {
    throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, `${label} uses a reserved 128-bit value`);
  }
  return id;
}

export function validateOrigin(origin, label = "origin") {
  if (typeof origin !== "string" || origin.length === 0 || origin === "null" || origin === "*") {
    throw new SigningError(ErrorCode.ERR_INVALID_ORIGIN, `${label} must be a concrete non-opaque origin, got ${String(origin)}`);
  }
  let parsed;
  try {
    parsed = new URL(origin);
  } catch {
    throw new SigningError(ErrorCode.ERR_INVALID_ORIGIN, `${label} is not a valid URL origin`);
  }
  if (parsed.origin !== origin || parsed.origin === "null") {
    throw new SigningError(ErrorCode.ERR_INVALID_ORIGIN, `${label} must contain only scheme, host, and port`);
  }
  const isLoopbackHttp =
    parsed.protocol === "http:" &&
    (parsed.hostname === "localhost" || parsed.hostname === "127.0.0.1" || parsed.hostname === "[::1]");
  if (parsed.protocol !== "https:" && !isLoopbackHttp) {
    throw new SigningError(ErrorCode.ERR_INSECURE_CONTEXT, `${label} must use https or secure loopback origin`);
  }
  return origin;
}

export async function sha256(bytes, cryptoObj = globalThis.crypto) {
  const u8 = toUint8Array(bytes, "sha256 input");
  if (!cryptoObj?.subtle || typeof cryptoObj.subtle.digest !== "function") {
    throw new SigningError(ErrorCode.ERR_UNSUPPORTED_TARGET, "WebCrypto SHA-256 unavailable");
  }
  const digestBuf = await cryptoObj.subtle.digest("SHA-256", u8);
  return new Uint8Array(digestBuf);
}

function writeU16BE(view, offset, value) {
  view.setUint16(offset, value, false);
}

function writeU32BE(view, offset, value) {
  view.setUint32(offset, value, false);
}

export function buildCanonicalTranscript({ algorithm, profile, relyingOrigin, purpose, payload }) {
  assertEnumValue(KeyAlgorithm, algorithm, "algorithm");
  assertEnumValue(SigningProfile, profile, "profile", ErrorCode.ERR_UNSUPPORTED_PROFILE);
  if (ProfileAlgorithm[profile] !== algorithm) {
    throw new SigningError(
      ErrorCode.ERR_INVALID_REQUEST,
      `Profile ${profile} requires algorithm ${ProfileAlgorithm[profile]}, got ${algorithm}`
    );
  }
  const cleanOrigin = validateOrigin(relyingOrigin, "relyingOrigin");
  if (typeof purpose !== "string" || purpose.length === 0 || purpose.length > 128 || /[\x00-\x1f\x7f]/.test(purpose)) {
    throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, "purpose must be a printable string of 1..128 bytes");
  }

  const payloadBytes = toUint8Array(payload, "payload");
  if (payloadBytes.byteLength > ABI_CONSTANTS.MAX_TRANSCRIPT_BYTES) {
    throw new SigningError(
      ErrorCode.ERR_PAYLOAD_TOO_LARGE,
      `Transcript payload ${payloadBytes.byteLength} exceeds 1 MiB cap (${ABI_CONSTANTS.MAX_TRANSCRIPT_BYTES})`
    );
  }

  const algBytes = TEXT_ENCODER.encode(algorithm);
  const profBytes = TEXT_ENCODER.encode(profile);
  const origBytes = TEXT_ENCODER.encode(cleanOrigin);
  const purpBytes = TEXT_ENCODER.encode(purpose);

  const totalLen =
    TRANSCRIPT_DOMAIN_PREFIX.byteLength +
    2 + algBytes.byteLength +
    2 + profBytes.byteLength +
    2 + origBytes.byteLength +
    2 + purpBytes.byteLength +
    4 + payloadBytes.byteLength;

  if (totalLen > ABI_CONSTANTS.MAX_TRANSCRIPT_BYTES) {
    throw new SigningError(
      ErrorCode.ERR_PAYLOAD_TOO_LARGE,
      `Canonical transcript (${totalLen} B) exceeds 1 MiB cap (${ABI_CONSTANTS.MAX_TRANSCRIPT_BYTES})`
    );
  }

  const out = new Uint8Array(totalLen);
  const view = new DataView(out.buffer, out.byteOffset, out.byteLength);
  let pos = 0;

  out.set(TRANSCRIPT_DOMAIN_PREFIX, pos);
  pos += TRANSCRIPT_DOMAIN_PREFIX.byteLength;

  for (const field of [algBytes, profBytes, origBytes, purpBytes]) {
    if (field.byteLength > 0xffff) {
      throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, "Canonical header field exceeds u16 length");
    }
    writeU16BE(view, pos, field.byteLength);
    pos += 2;
    out.set(field, pos);
    pos += field.byteLength;
  }

  writeU32BE(view, pos, payloadBytes.byteLength);
  pos += 4;
  out.set(payloadBytes, pos);
  pos += payloadBytes.byteLength;

  return out;
}

export function isDigestOnlyProfile(profile) {
  return profile === SigningProfile.Secp256k1Cip49Digest || profile === SigningProfile.Bip340Message32;
}

export async function validateAndBindSigningRequest(rawReq, options = {}) {
  if (!rawReq || typeof rawReq !== "object" || Array.isArray(rawReq)) {
    throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, "Signing request must be a plain object");
  }
  for (const key of Object.keys(rawReq)) {
    if (!ALLOWED_REQUEST_FIELDS.has(key)) {
      throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, `Unknown request field: ${key}`);
    }
  }
  if (rawReq.version !== PROTOCOL_VERSION) {
    throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, `Unsupported protocol version: ${String(rawReq.version)}`);
  }

  const sessionId = validateId128(rawReq.sessionId, "sessionId");
  const requestId = validateId128(rawReq.requestId, "requestId");
  if (!Number.isSafeInteger(rawReq.sequence) || rawReq.sequence < 1) {
    throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, "sequence must be a positive safe integer");
  }
  const relyingOrigin = validateOrigin(rawReq.relyingOrigin, "relyingOrigin");
  if (typeof rawReq.keyId !== "string" || rawReq.keyId.length === 0 || rawReq.keyId.length > 128) {
    throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, "keyId must be a non-empty string <= 128 chars");
  }
  if (!Number.isSafeInteger(rawReq.keyEpoch) || rawReq.keyEpoch < 1) {
    throw new SigningError(ErrorCode.ERR_EPOCH_MISMATCH, "keyEpoch must be a positive safe integer");
  }

  const profile = assertEnumValue(SigningProfile, rawReq.profile, "profile", ErrorCode.ERR_UNSUPPORTED_PROFILE);
  const algorithm = assertEnumValue(KeyAlgorithm, rawReq.algorithm, "algorithm");
  if (ProfileAlgorithm[profile] !== algorithm) {
    throw new SigningError(
      ErrorCode.ERR_INVALID_REQUEST,
      `Algorithm/profile mismatch: ${algorithm} cannot use profile ${profile}`
    );
  }

  const prehashAuthorized = Boolean(rawReq.prehashAuthorized);
  const nowMs = options.nowMs ?? Date.now();
  const deadlineMs = rawReq.deadlineMs;
  if (!Number.isSafeInteger(deadlineMs) || deadlineMs <= nowMs) {
    throw new SigningError(ErrorCode.ERR_APPROVAL_EXPIRED, "Request deadline missing or already expired", {
      requestId,
    });
  }

  // Enforce strict prehash vs transcript semantics
  if (algorithm === KeyAlgorithm.P256Ecdsa) {
    if (prehashAuthorized || rawReq.digest32 !== undefined) {
      throw new SigningError(
        ErrorCode.ERR_UNAUTHORIZED_PREHASH,
        "P-256 profiles accept canonical message preimages only and reject prehashed/raw-digest requests",
        { requestId }
      );
    }
  }

  let canonicalInputBytes;
  let inputDigestBytes;
  if (profile === SigningProfile.Secp256k1Cip49Digest) {
    if (!prehashAuthorized) {
      throw new SigningError(
        ErrorCode.ERR_UNAUTHORIZED_PREHASH,
        "Secp256k1Cip49Digest requires explicit prehashAuthorized capability",
        { requestId }
      );
    }
    if (rawReq.payload !== undefined) {
      throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, "Secp256k1Cip49Digest accepts digest32 only, not payload", {
        requestId,
      });
    }
    const digest32 = toUint8Array(rawReq.digest32, "digest32");
    if (digest32.byteLength !== 32) {
      throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, "Secp256k1Cip49Digest requires exactly 32 digest bytes", {
        requestId,
      });
    }
    canonicalInputBytes = new Uint8Array(digest32);
    // Bind authorization digest over domain-separated digest metadata so digest32 cannot be reinterpreted across profiles
    const bindPreimage = buildCanonicalTranscript({
      algorithm,
      profile,
      relyingOrigin,
      purpose: rawReq.purpose ?? "cip49-authorized-digest",
      payload: canonicalInputBytes,
    });
    inputDigestBytes = await sha256(bindPreimage, options.cryptoObj);
  } else if (profile === SigningProfile.Bip340Message32) {
    if (rawReq.payload !== undefined) {
      throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, "Bip340Message32 accepts digest32 (32-byte message) only", {
        requestId,
      });
    }
    const msg32 = toUint8Array(rawReq.digest32, "digest32");
    if (msg32.byteLength !== 32) {
      throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, "Bip340Message32 requires exactly 32 message bytes", {
        requestId,
      });
    }
    canonicalInputBytes = new Uint8Array(msg32);
    const bindPreimage = buildCanonicalTranscript({
      algorithm,
      profile,
      relyingOrigin,
      purpose: rawReq.purpose ?? "bip340-message32",
      payload: canonicalInputBytes,
    });
    inputDigestBytes = await sha256(bindPreimage, options.cryptoObj);
  } else {
    if (rawReq.digest32 !== undefined) {
      throw new SigningError(ErrorCode.ERR_UNAUTHORIZED_PREHASH, `Transcript profile ${profile} rejects digest32`, {
        requestId,
      });
    }
    canonicalInputBytes = buildCanonicalTranscript({
      algorithm,
      profile,
      relyingOrigin,
      purpose: rawReq.purpose,
      payload: rawReq.payload,
    });
    inputDigestBytes = await sha256(canonicalInputBytes, options.cryptoObj);
  }

  return Object.freeze({
    version: PROTOCOL_VERSION,
    sessionId,
    requestId,
    sequence: rawReq.sequence,
    relyingOrigin,
    keyId: rawReq.keyId,
    keyEpoch: rawReq.keyEpoch,
    algorithm,
    profile,
    purpose: rawReq.purpose ?? "",
    prehashAuthorized,
    deadlineMs,
    canonicalInputBytes,
    inputDigestBytes,
    inputDigestHex: bytesToHex(inputDigestBytes),
  });
}

// One-use top-level user approval capability registry (WASM-SIGN-021, 038)
export class ApprovalRegistry {
  constructor(cryptoObj = globalThis.crypto) {
    this._crypto = cryptoObj;
    this._approvals = new Map();
    this._consumedRequestIds = new Set();
    this._sessionSequences = new Map();
  }

  recordSessionSequence(sessionId, sequence, requestId) {
    validateId128(sessionId, "sessionId");
    validateId128(requestId, "requestId");
    if (this._consumedRequestIds.has(requestId)) {
      throw new SigningError(ErrorCode.ERR_REPLAY_DETECTED, `Request ID already seen/consumed: ${requestId}`, {
        requestId,
      });
    }
    const prev = this._sessionSequences.get(sessionId) ?? 0;
    if (!Number.isSafeInteger(sequence) || sequence <= prev) {
      throw new SigningError(
        ErrorCode.ERR_REPLAY_DETECTED,
        `Non-monotonic session sequence: got ${sequence}, last was ${prev}`,
        { requestId }
      );
    }
    this._sessionSequences.set(sessionId, sequence);
  }

  issueApproval(boundRequest, registeredKey, options = {}) {
    const nowMs = options.nowMs ?? Date.now();
    if (!registeredKey || typeof registeredKey !== "object") {
      throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "Missing RegisteredKey for approval");
    }
    if (registeredKey.keyId !== boundRequest.keyId) {
      throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "Approval keyId mismatch");
    }
    if (registeredKey.epoch !== boundRequest.keyEpoch) {
      throw new SigningError(ErrorCode.ERR_EPOCH_MISMATCH, "Approval keyEpoch does not match active RegisteredKey epoch");
    }
    if (registeredKey.algorithm !== boundRequest.algorithm) {
      throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "RegisteredKey algorithm mismatch");
    }
    if (!Array.isArray(registeredKey.allowedProfiles) || !registeredKey.allowedProfiles.includes(boundRequest.profile)) {
      throw new SigningError(ErrorCode.ERR_UNSUPPORTED_PROFILE, `Profile ${boundRequest.profile} not permitted for key`);
    }
    if (boundRequest.deadlineMs <= nowMs) {
      throw new SigningError(ErrorCode.ERR_APPROVAL_EXPIRED, "Cannot approve an already-expired request", {
        requestId: boundRequest.requestId,
      });
    }

    this.recordSessionSequence(boundRequest.sessionId, boundRequest.sequence, boundRequest.requestId);

    const approvalId = generateRandomId128(this._crypto);
    const record = {
      approvalId,
      version: PROTOCOL_VERSION,
      sessionId: boundRequest.sessionId,
      requestId: boundRequest.requestId,
      relyingOrigin: boundRequest.relyingOrigin,
      keyId: boundRequest.keyId,
      keyEpoch: boundRequest.keyEpoch,
      algorithm: boundRequest.algorithm,
      profile: boundRequest.profile,
      inputDigestHex: boundRequest.inputDigestHex,
      prehashAuthorized: boundRequest.prehashAuthorized,
      issuedAtMs: nowMs,
      deadlineMs: boundRequest.deadlineMs,
      consumed: false,
    };
    this._approvals.set(approvalId, record);

    return Object.freeze({
      approvalId: record.approvalId,
      version: record.version,
      sessionId: record.sessionId,
      requestId: record.requestId,
      relyingOrigin: record.relyingOrigin,
      keyId: record.keyId,
      keyEpoch: record.keyEpoch,
      algorithm: record.algorithm,
      profile: record.profile,
      inputDigestHex: record.inputDigestHex,
      prehashAuthorized: record.prehashAuthorized,
      deadlineMs: record.deadlineMs,
    });
  }

  consumeApproval(approval, boundRequest, liveKey, options = {}) {
    const nowMs = options.nowMs ?? Date.now();
    if (!approval || typeof approval.approvalId !== "string") {
      throw new SigningError(ErrorCode.ERR_APPROVAL_INVALID, "Missing ApprovedAttempt token");
    }
    const stored = this._approvals.get(approval.approvalId);
    if (!stored) {
      throw new SigningError(ErrorCode.ERR_APPROVAL_INVALID, "Unknown or forged ApprovedAttempt token", {
        requestId: boundRequest?.requestId ?? null,
      });
    }
    if (stored.consumed || this._consumedRequestIds.has(stored.requestId)) {
      throw new SigningError(ErrorCode.ERR_APPROVAL_CONSUMED, "ApprovedAttempt already consumed (one-use only)", {
        requestId: stored.requestId,
      });
    }
    if (nowMs > stored.deadlineMs) {
      stored.consumed = true;
      this._consumedRequestIds.add(stored.requestId);
      throw new SigningError(ErrorCode.ERR_APPROVAL_EXPIRED, "ApprovedAttempt expired", {
        requestId: stored.requestId,
      });
    }

    const digestMatches = constantTimeEqual(
      TEXT_ENCODER.encode(stored.inputDigestHex),
      TEXT_ENCODER.encode(boundRequest.inputDigestHex)
    );

    if (
      stored.sessionId !== boundRequest.sessionId ||
      stored.requestId !== boundRequest.requestId ||
      stored.relyingOrigin !== boundRequest.relyingOrigin ||
      stored.keyId !== boundRequest.keyId ||
      stored.keyEpoch !== boundRequest.keyEpoch ||
      stored.algorithm !== boundRequest.algorithm ||
      stored.profile !== boundRequest.profile ||
      stored.prehashAuthorized !== boundRequest.prehashAuthorized ||
      !digestMatches
    ) {
      throw new SigningError(ErrorCode.ERR_APPROVAL_INVALID, "ApprovedAttempt binding does not match request", {
        requestId: boundRequest.requestId,
      });
    }

    if (
      !liveKey ||
      liveKey.keyId !== stored.keyId ||
      liveKey.epoch !== stored.keyEpoch ||
      liveKey.algorithm !== stored.algorithm ||
      liveKey.revoked === true ||
      liveKey.active === false ||
      !Array.isArray(liveKey.allowedProfiles) ||
      !liveKey.allowedProfiles.includes(stored.profile)
    ) {
      throw new SigningError(
        ErrorCode.ERR_EPOCH_MISMATCH,
        "Live key, epoch, or permission no longer matches ApprovedAttempt",
        { requestId: stored.requestId }
      );
    }

    // Consume atomically before dispatch
    stored.consumed = true;
    this._consumedRequestIds.add(stored.requestId);
    return Object.freeze({ ...stored });
  }
}
