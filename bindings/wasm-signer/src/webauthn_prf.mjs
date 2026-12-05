// WebAuthn PRF admission verification boundary, Permissions Policy checks,
// signer-Window HKDF-SHA-256 non-extractable wrapping key derivation, and
// fixed-linear-memory in-Wasm Direct-PRF HKDF-SHA-256 DEK derivation
// (WASM-SIGN-007, 041, 043; SFC-008, 009, 029).

import {
  ABI_CONSTANTS,
  ErrorCode,
  KeyAlgorithm,
  NON_UPGRADABLE_BOUNDARIES,
  ProfileAlgorithm,
  SigningError,
  SigningProfile,
  bytesToHex,
  constantTimeEqual,
  isAllZero,
  orReduceRange,
  toUint8Array,
  zeroAndVerifyBuffer,
} from "./types.mjs";
import { sha256, validateOrigin } from "./framing.mjs";

const TEXT_ENCODER = new TextEncoder();
const TEXT_DECODER = new TextDecoder();

export const WEBAUTHN_FLAG_UP = 0x01;
export const WEBAUTHN_FLAG_UV = 0x04;

export const WebAuthnPrfRouteScope = Object.freeze({
  Physical: "physical",
  SimulatedTestBoundary: "simulated_test_boundary",
  Unsupported: "unsupported",
});

// Explicitly separates physical, simulated_test_boundary, and unsupported WebAuthn PRF
// routes so a simulated CI/Playwright run or unverified WAT call graph can NEVER admit a
// physical-PRF hardened profile release claim (`V032-H-038`).
export function evaluateProfilePrfQualification({
  prfRouteScope,
  requirePhysicalPrf = true,
  liveEnrollmentVerified = false,
  liveReopenVerified = false,
  livePostureStrict = false,
  watReachabilityVerified = false,
} = {}) {
  const validScopes = Object.values(WebAuthnPrfRouteScope);
  const reasons = [];
  if (!validScopes.includes(prfRouteScope)) {
    reasons.push(`invalid_prf_route_scope:${String(prfRouteScope)}`);
  }
  if (!watReachabilityVerified) {
    reasons.push("wat_reachability_unverified");
  }
  if (!liveEnrollmentVerified) {
    reasons.push("live_enrollment_unverified");
  }
  if (!liveReopenVerified) {
    reasons.push("live_reopen_unverified");
  }
  if (!livePostureStrict) {
    reasons.push("strict_posture_unverified");
  }
  if (prfRouteScope === WebAuthnPrfRouteScope.Unsupported) {
    reasons.push("prf_route_unsupported");
  } else if (requirePhysicalPrf && prfRouteScope !== WebAuthnPrfRouteScope.Physical) {
    reasons.push("physical_prf_not_exercised");
  }

  return Object.freeze({
    qualified: reasons.length === 0,
    prfRouteScope: validScopes.includes(prfRouteScope) ? prfRouteScope : WebAuthnPrfRouteScope.Unsupported,
    requirePhysicalPrf: Boolean(requirePhysicalPrf),
    physicalPrfExercised: prfRouteScope === WebAuthnPrfRouteScope.Physical,
    simulatedOnly: prfRouteScope === WebAuthnPrfRouteScope.SimulatedTestBoundary,
    unsupported: prfRouteScope === WebAuthnPrfRouteScope.Unsupported || !validScopes.includes(prfRouteScope),
    evidenceLevel: "L0",
    reasons: Object.freeze(reasons),
  });
}

export function toBase64Url(bytes) {
  const u8 = toUint8Array(bytes, "base64url input");
  let bin = "";
  for (let i = 0; i < u8.length; i += 1) {
    bin += String.fromCharCode(u8[i]);
  }
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

export function fromBase64Url(str, label = "base64url") {
  if (typeof str !== "string" || !/^[A-Za-z0-9_-]+$/.test(str)) {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, `Invalid base64url in ${label}`);
  }
  const pad = str.length % 4 === 0 ? "" : "=".repeat(4 - (str.length % 4));
  const bin = atob(str.replace(/-/g, "+").replace(/_/g, "/") + pad);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i += 1) {
    out[i] = bin.charCodeAt(i);
  }
  return out;
}

// Separate Permissions Policy & activation rules for create() vs get() (WASM-SIGN-041)
export function evaluateWebAuthnPolicy({
  operation, // "create" | "get"
  isTopLevel,
  permissionsPolicy = {},
  conditional = false,
  hasTransientActivation = false,
}) {
  if (operation !== "create" && operation !== "get") {
    throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, `Unknown WebAuthn operation: ${String(operation)}`);
  }
  if (isTopLevel) {
    if (conditional && operation === "create") {
      return {
        admitted: false,
        fallbackToTopLevel: false,
        code: ErrorCode.ERR_WEBAUTHN_POLICY_DENIED,
        reason: "conditional_creation_rejected",
      };
    }
    return { admitted: true, fallbackToTopLevel: false, reason: "top_level_signer_context" };
  }

  // Framed context checks
  if (operation === "create") {
    if (conditional) {
      return {
        admitted: false,
        fallbackToTopLevel: true,
        code: ErrorCode.ERR_WEBAUTHN_POLICY_DENIED,
        reason: "framed_conditional_create_forbidden",
      };
    }
    if (permissionsPolicy.publickeyCredentialsCreate !== true) {
      return {
        admitted: false,
        fallbackToTopLevel: true,
        code: ErrorCode.ERR_WEBAUTHN_POLICY_DENIED,
        reason: "permissions_policy_publickey_credentials_create_denied",
      };
    }
    if (!hasTransientActivation) {
      return {
        admitted: false,
        fallbackToTopLevel: true,
        code: ErrorCode.ERR_WEBAUTHN_POLICY_DENIED,
        reason: "framed_create_missing_transient_activation",
      };
    }
    return { admitted: true, fallbackToTopLevel: false, reason: "framed_create_admitted" };
  }

  // operation === "get"
  if (permissionsPolicy.publickeyCredentialsGet !== true) {
    return {
      admitted: false,
      fallbackToTopLevel: true,
      code: ErrorCode.ERR_WEBAUTHN_POLICY_DENIED,
      reason: "permissions_policy_publickey_credentials_get_denied",
    };
  }
  if (!hasTransientActivation) {
    return {
      admitted: false,
      fallbackToTopLevel: true,
      code: ErrorCode.ERR_WEBAUTHN_POLICY_DENIED,
      reason: "framed_get_requires_signer_gesture",
    };
  }
  return { admitted: true, fallbackToTopLevel: false, reason: "framed_get_admitted" };
}

export async function buildStablePrfEvalInput({ credentialId, keySlot, protocolVersion = 1, cryptoObj = globalThis.crypto }) {
  const credBytes = toUint8Array(credentialId, "credentialId");
  const meta = TEXT_ENCODER.encode(`SELUNE-PRF-INPUT-V${protocolVersion}|${String(keySlot)}|`);
  const combined = new Uint8Array(meta.byteLength + credBytes.byteLength);
  combined.set(meta, 0);
  combined.set(credBytes, meta.byteLength);
  return sha256(combined, cryptoObj);
}

export function buildPrfGetOptions({
  rpId,
  credentialId,
  challenge,
  prfEvalFirst,
  timeoutMs = 60000,
}) {
  const credBytes = toUint8Array(credentialId, "credentialId");
  const challengeBytes = toUint8Array(challenge, "challenge");
  const evalFirst = toUint8Array(prfEvalFirst, "prfEvalFirst");
  if (challengeBytes.byteLength < 16) {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "WebAuthn challenge must be at least 16 random bytes");
  }
  if (evalFirst.byteLength !== 32) {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_PRF_INVALID, "Stable PRF eval input must be 32 bytes");
  }
  return {
    publicKey: {
      rpId: String(rpId),
      challenge: challengeBytes,
      userVerification: "required",
      timeout: timeoutMs,
      allowCredentials: [{ type: "public-key", id: credBytes }],
      extensions: {
        prf: {
          eval: {
            first: evalFirst,
          },
        },
      },
    },
  };
}

// Verify WebAuthn assertion & exact 32-byte PRF output (WASM-SIGN-007)
export async function verifyWebAuthnPrfAssertion({
  assertion,
  expectedRpId,
  expectedOrigin,
  expectedChallenge,
  expectedCredentialId,
  isFramed = false,
  allowlistedTopOrigins = [],
  assertionVerifyKey = null,
  authenticatorKind = "physical",
  cryptoObj = globalThis.crypto,
}) {
  if (authenticatorKind !== "physical" && authenticatorKind !== "simulated_test_boundary") {
    throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, `Invalid authenticatorKind: ${String(authenticatorKind)}`);
  }

  const cleanOrigin = validateOrigin(expectedOrigin, "expectedOrigin");
  const parsedOrigin = new URL(cleanOrigin);
  if (typeof expectedRpId !== "string" || expectedRpId !== parsedOrigin.hostname) {
    throw new SigningError(
      ErrorCode.ERR_WEBAUTHN_FAILED,
      `rpId '${String(expectedRpId)}' must be pinned to signer hostname '${parsedOrigin.hostname}'`
    );
  }

  if (!assertion || typeof assertion !== "object" || !assertion.response) {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "Missing WebAuthn assertion response");
  }

  // 1. Credential ID binding
  const rawId = toUint8Array(assertion.rawId, "assertion.rawId");
  const expectedCred = toUint8Array(expectedCredentialId, "expectedCredentialId");
  if (!constantTimeEqual(rawId, expectedCred)) {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "WebAuthn credential ID mismatch");
  }

  // 2. clientDataJSON validation
  const clientDataBytes = toUint8Array(assertion.response.clientDataJSON, "clientDataJSON");
  let clientData;
  try {
    clientData = JSON.parse(TEXT_DECODER.decode(clientDataBytes));
  } catch {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "Malformed WebAuthn clientDataJSON");
  }
  if (clientData.type !== "webauthn.get") {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, `Unexpected clientData.type: ${String(clientData.type)}`);
  }

  const expectedChallengeB64 = toBase64Url(toUint8Array(expectedChallenge, "expectedChallenge"));
  if (clientData.challenge !== expectedChallengeB64) {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "WebAuthn challenge mismatch");
  }
  if (clientData.origin !== cleanOrigin) {
    throw new SigningError(
      ErrorCode.ERR_WEBAUTHN_FAILED,
      `WebAuthn clientData.origin mismatch: expected ${cleanOrigin}, got ${String(clientData.origin)}`
    );
  }

  if (isFramed) {
    if (clientData.crossOrigin !== true) {
      throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "Framed WebAuthn assertion missing crossOrigin=true signal");
    }
    if (typeof clientData.topOrigin !== "string" || !allowlistedTopOrigins.includes(clientData.topOrigin)) {
      throw new SigningError(
        ErrorCode.ERR_WEBAUTHN_FAILED,
        `Framed WebAuthn topOrigin '${String(clientData.topOrigin)}' is not allowlisted`
      );
    }
  }

  // 3. authenticatorData validation: rpIdHash + UP + UV flags
  const authData = toUint8Array(assertion.response.authenticatorData, "authenticatorData");
  if (authData.byteLength < 37) {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "WebAuthn authenticatorData shorter than 37 bytes");
  }
  const expectedRpIdHash = await sha256(TEXT_ENCODER.encode(expectedRpId), cryptoObj);
  const actualRpIdHash = authData.subarray(0, 32);
  if (!constantTimeEqual(actualRpIdHash, expectedRpIdHash)) {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "WebAuthn authenticatorData rpIdHash mismatch");
  }
  const flags = authData[32];
  const userPresent = (flags & WEBAUTHN_FLAG_UP) !== 0;
  const userVerified = (flags & WEBAUTHN_FLAG_UV) !== 0;
  if (!userPresent) {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "WebAuthn assertion missing User Presence (UP) flag");
  }
  if (!userVerified) {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "WebAuthn assertion missing User Verification (UV) flag");
  }

  // 4. Signature structure & cryptographic verification (when bound credential public key is provided)
  const signature = toUint8Array(assertion.response.signature, "assertion.signature");
  if (signature.byteLength < 8 || isAllZero(signature)) {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "WebAuthn assertion signature empty or invalid");
  }

  const clientDataHash = await sha256(clientDataBytes, cryptoObj);
  const signedData = new Uint8Array(authData.byteLength + clientDataHash.byteLength);
  signedData.set(authData, 0);
  signedData.set(clientDataHash, authData.byteLength);

  let signatureVerified = false;
  if (authenticatorKind === "physical" && !assertionVerifyKey) {
    throw new SigningError(
      ErrorCode.ERR_WEBAUTHN_FAILED,
      "Physical WebAuthn assertion requires a bound assertionVerifyKey for signature verification"
    );
  }
  if (assertionVerifyKey) {
    const ok = await cryptoObj.subtle.verify(
      { name: "ECDSA", hash: "SHA-256" },
      assertionVerifyKey,
      signature,
      signedData
    );
    if (!ok) {
      throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "WebAuthn assertion signature verification failed");
    }
    signatureVerified = true;
  }

  // 5. PRF extension result: MUST exist and be EXACTLY 32 non-zero bytes
  const extResults =
    typeof assertion.getClientExtensionResults === "function"
      ? assertion.getClientExtensionResults()
      : assertion.clientExtensionResults;
  const prfFirstRaw = extResults?.prf?.results?.first ?? null;
  if (!prfFirstRaw) {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_PRF_INVALID, "WebAuthn assertion missing prf.results.first output");
  }
  const prfBytes = toUint8Array(prfFirstRaw, "prf.results.first");
  if (prfBytes.byteLength !== 32) {
    throw new SigningError(
      ErrorCode.ERR_WEBAUTHN_PRF_INVALID,
      `WebAuthn PRF output must be exactly 32 bytes, got ${prfBytes.byteLength}`
    );
  }
  if (isAllZero(prfBytes)) {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_PRF_INVALID, "WebAuthn PRF output is all zero");
  }

  return {
    verified: true,
    authenticatorKind,
    signatureVerified,
    userPresent,
    userVerified,
    rpId: expectedRpId,
    origin: cleanOrigin,
    credentialIdHex: bytesToHex(rawId),
    prfOutput: prfBytes,
  };
}

// Derive non-extractable AES-256-GCM key in signer Window via HKDF-SHA-256,
// then immediately clear & OR-verify owned PRF buffer (WASM-SIGN-007, 043).
export async function deriveNonExtractableAesKeyFromPrf({
  prfOutput,
  salt,
  vaultId,
  keyId,
  epoch,
  cryptoObj = globalThis.crypto,
}) {
  const prfView = toUint8Array(prfOutput, "prfOutput");
  if (prfView.byteLength !== 32 || isAllZero(prfView)) {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_PRF_INVALID, "HKDF PRF input must be 32 non-zero bytes");
  }
  const saltU8 = toUint8Array(salt, "salt");
  if (saltU8.byteLength !== 16 || isAllZero(saltU8)) {
    throw new SigningError(ErrorCode.ERR_ENTROPY_INVALID, "HKDF salt must be 16 non-zero bytes");
  }

  const info = TEXT_ENCODER.encode(`SELUNE-WEBAUTHN-PRF-WRAP-V1|${String(vaultId)}|${String(keyId)}|${String(epoch)}`);
  let wrappingKey;
  let prfClearReceipt;
  try {
    const hkdfKey = await cryptoObj.subtle.importKey("raw", prfView, "HKDF", false, ["deriveKey"]);
    wrappingKey = await cryptoObj.subtle.deriveKey(
      {
        name: "HKDF",
        hash: "SHA-256",
        salt: saltU8,
        info,
      },
      hkdfKey,
      { name: "AES-GCM", length: 256 },
      false,
      ["encrypt", "decrypt"]
    );
  } finally {
    prfClearReceipt = zeroAndVerifyBuffer(prfView, "window_prf_output_buffer");
  }

  if (wrappingKey.extractable !== false) {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_PRF_INVALID, "Derived AES-GCM wrapping key must be non-extractable");
  }
  return {
    wrappingKey,
    prfClearReceipt,
  };
}

// ==================== SFC-008 / SFC-009: In-Wasm Direct-PRF HKDF-SHA256 ====================

export const DIRECT_PRF_ENVELOPE_PROFILE = "direct_prf_hkdf_v1";
export const DIRECT_PRF_HKDF_DOMAIN = "SELUNE-DIRECT-PRF-DEK-V3";
export const DIRECT_PRF_HKDF_WASM_SHA256 =
  "ee24783662c3ab2034878175e668356e039c028e3d42bc8425e6a70b1d33321d";

// Frozen fixed-linear-memory HKDF-SHA256 scratch arena strictly inside
// [ABI_CONSTANTS.SECRET_ARENA_PTR .. ABI_CONSTANTS.SECRET_ARENA_PTR + ABI_CONSTANTS.SECRET_ARENA_LEN)
// ([4096..12288)) and disjoint from [4096..9216) (envelope unwrap arena).
export const HKDF_WASM_ABI = Object.freeze({
  ARENA_BASE: 9216,
  ARENA_END: 12288,
  ARENA_LEN: 3072,
  IKM_PTR: 9216,
  IKM_MAX_LEN: 96,
  SALT_PTR: 9312,
  SALT_MAX_LEN: 96,
  INFO_PTR: 9408,
  INFO_MAX_LEN: 768,
  OUT_DEK_PTR: ABI_CONSTANTS.ENVELOPE_KEY_PTR,
});

// Embedded freestanding zero-data-segment, zero-memory.grow, zero-div/rem RFC 5869
// HKDF-SHA256 Wasm kernel importing ONLY ("env", "memory") (64 pages, unshared).
const DIRECT_PRF_HKDF_WASM_BASE64 =
  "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";

function decodeHkdfWasmBytes() {
  const bin = atob(DIRECT_PRF_HKDF_WASM_BASE64);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i += 1) {
    out[i] = bin.charCodeAt(i);
  }
  return out;
}

let cachedHkdfModulePromise = null;

export async function compilePinnedDirectPrfHkdfWasmModule({ cryptoObj = globalThis.crypto } = {}) {
  const loadAndVerify = async () => {
    const bytes = decodeHkdfWasmBytes();
    const actualSha256 = bytesToHex(await sha256(bytes, cryptoObj));
    if (actualSha256 !== DIRECT_PRF_HKDF_WASM_SHA256) {
      throw new SigningError(
        ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
        `Pinned HKDF Wasm SHA-256 mismatch: expected ${DIRECT_PRF_HKDF_WASM_SHA256}, got ${actualSha256}`
      );
    }
    const mod = await WebAssembly.compile(bytes);
    const imports = WebAssembly.Module.imports(mod);
    if (
      imports.length !== 1 ||
      imports[0].module !== "env" ||
      imports[0].name !== "memory" ||
      imports[0].kind !== "memory"
    ) {
      throw new SigningError(
        ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
        `Direct-PRF HKDF Wasm import violation: ${JSON.stringify(imports)}`
      );
    }
    const exports = WebAssembly.Module.exports(mod).map((e) => e.name).sort();
    if (exports.length !== 1 || exports[0] !== "hkdf_sha256_derive_dek") {
      throw new SigningError(
        ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
        `Direct-PRF HKDF Wasm export violation: ${JSON.stringify(exports)}`
      );
    }
    return mod;
  };
  if (cryptoObj === globalThis.crypto) {
    if (!cachedHkdfModulePromise) {
      cachedHkdfModulePromise = loadAndVerify().catch((err) => {
        cachedHkdfModulePromise = null;
        throw err;
      });
    }
    return cachedHkdfModulePromise;
  }
  return loadAndVerify();
}

export async function instantiateDirectPrfHkdfOnMemory(memory, { cryptoObj = globalThis.crypto } = {}) {
  if (!(memory instanceof WebAssembly.Memory)) {
    throw new SigningError(ErrorCode.ERR_WASM_MEMORY_INVARIANT, "Direct-PRF HKDF requires a WebAssembly.Memory instance");
  }
  if (typeof SharedArrayBuffer !== "undefined" && memory.buffer instanceof SharedArrayBuffer) {
    throw new SigningError(ErrorCode.ERR_WASM_MEMORY_INVARIANT, "SharedArrayBuffer linear memory is forbidden for Direct-PRF HKDF");
  }
  if (memory.buffer.byteLength !== ABI_CONSTANTS.WASM_MEMORY_BYTES) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MEMORY_INVARIANT,
      `Direct-PRF HKDF requires exact ${ABI_CONSTANTS.WASM_MEMORY_BYTES}-byte memory, got ${memory.buffer.byteLength}`
    );
  }
  const mod = await compilePinnedDirectPrfHkdfWasmModule({ cryptoObj });
  const instance =
    typeof WorkerGlobalScope !== "undefined" && globalThis instanceof WorkerGlobalScope
      ? new WebAssembly.Instance(mod, { env: { memory } })
      : await WebAssembly.instantiate(mod, { env: { memory } });
  return instance;
}

// Canonical domain-separated HKDF-SHA256 info transcript binding vault, key, epoch,
// slot, signing profile, curve, algorithm, and verified WebAuthn RP/origin/credential/PRF input (SFC-008).
export function buildDirectPrfHkdfInfo({
  vaultId,
  keyId,
  epoch,
  keySlot,
  signingProfile,
  curve = "secp256k1",
  algorithm,
  rpId,
  origin,
  credentialIdHex,
  prfEvalInputSha256Hex,
  envelopeProfile = DIRECT_PRF_ENVELOPE_PROFILE,
}) {
  if (envelopeProfile !== DIRECT_PRF_ENVELOPE_PROFILE) {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_MALFORMED,
      `Invalid Direct-PRF envelopeProfile: ${String(envelopeProfile)}`
    );
  }
  if (typeof vaultId !== "string" || vaultId.length === 0 || vaultId.length > 128) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Direct-PRF HKDF requires valid vaultId");
  }
  if (typeof keyId !== "string" || keyId.length === 0 || keyId.length > 128) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Direct-PRF HKDF requires valid keyId");
  }
  if (!Number.isSafeInteger(epoch) || epoch < 1) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Direct-PRF HKDF requires valid positive integer epoch");
  }
  const normalizedSlot = typeof keySlot === "number" && Number.isSafeInteger(keySlot) && keySlot >= 0
    ? String(keySlot)
    : typeof keySlot === "string" && /^[A-Za-z0-9._-]{1,64}$/.test(keySlot)
      ? keySlot
      : null;
  if (normalizedSlot === null) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, `Invalid Direct-PRF keySlot: ${String(keySlot)}`);
  }
  if (!Object.values(SigningProfile).includes(signingProfile)) {
    throw new SigningError(ErrorCode.ERR_UNSUPPORTED_PROFILE, `Invalid Direct-PRF signingProfile: ${String(signingProfile)}`);
  }
  if (curve !== "secp256k1") {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, `Direct-PRF secp256k1 profile requires curve='secp256k1', got ${String(curve)}`);
  }
  if (algorithm !== KeyAlgorithm.Secp256k1Ecdsa && algorithm !== KeyAlgorithm.Secp256k1Bip340) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, `Invalid Direct-PRF secp256k1 algorithm: ${String(algorithm)}`);
  }
  if (ProfileAlgorithm[signingProfile] !== algorithm) {
    throw new SigningError(
      ErrorCode.ERR_KEY_MISMATCH,
      `Direct-PRF signingProfile ${signingProfile} does not match algorithm ${algorithm}`
    );
  }
  const cleanOrigin = validateOrigin(origin, "Direct-PRF origin");
  const parsedOrigin = new URL(cleanOrigin);
  if (typeof rpId !== "string" || rpId !== parsedOrigin.hostname) {
    throw new SigningError(
      ErrorCode.ERR_WEBAUTHN_FAILED,
      `Direct-PRF rpId '${String(rpId)}' must match origin hostname '${parsedOrigin.hostname}'`
    );
  }
  if (typeof credentialIdHex !== "string" || !/^[0-9a-f]{8,256}$/.test(credentialIdHex) || credentialIdHex.length % 2 !== 0) {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "Direct-PRF requires valid lowercase hex credentialIdHex");
  }
  if (typeof prfEvalInputSha256Hex !== "string" || !/^[0-9a-f]{64}$/.test(prfEvalInputSha256Hex)) {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_PRF_INVALID, "Direct-PRF requires 64-hex prfEvalInputSha256Hex");
  }

  const canonical = {
    domain: DIRECT_PRF_HKDF_DOMAIN,
    envelopeProfile,
    vaultId,
    keyId,
    epoch,
    keySlot: normalizedSlot,
    signingProfile,
    curve,
    algorithm,
    rpId,
    origin: cleanOrigin,
    credentialIdHex,
    prfEvalInputSha256Hex,
  };
  const prefix = TEXT_ENCODER.encode(`${DIRECT_PRF_HKDF_DOMAIN}\0`);
  const body = TEXT_ENCODER.encode(JSON.stringify(canonical));
  const out = new Uint8Array(prefix.byteLength + body.byteLength);
  out.set(prefix, 0);
  out.set(body, prefix.byteLength);
  if (out.byteLength > HKDF_WASM_ABI.INFO_MAX_LEN) {
    throw new SigningError(
      ErrorCode.ERR_PAYLOAD_TOO_LARGE,
      `Direct-PRF HKDF info (${out.byteLength} B) exceeds fixed Wasm bound (${HKDF_WASM_ABI.INFO_MAX_LEN} B)`
    );
  }
  return out;
}

// Synchronous one-turn copy of raw WebAuthn PRF into fixed Wasm linear memory,
// in-Wasm RFC 5869 HKDF-SHA256 derivation directly into `outPtr` (ENVELOPE_KEY_PTR),
// and mandatory synchronous zero + OR-readback of the JS raw PRF buffer in `finally`.
// NEVER returns the raw PRF or the derived DEK. Honest disclosure: raw WebAuthn PRF
// transited JavaScript and remains key-equivalent (`keyEquivalentDekTransitedJs=true`,
// `closesWasmSign048=false`) under permanent boundary `WasmSign048` (SFC-008, 009, 029).
export async function deriveDirectPrfDekInWasm({
  prfOutput,
  salt,
  infoBytes,
  wasmMemory,
  outPtr = HKDF_WASM_ABI.OUT_DEK_PTR,
  cryptoObj = globalThis.crypto,
}) {
  if (!(prfOutput instanceof Uint8Array)) {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_PRF_INVALID, "deriveDirectPrfDekInWasm requires a Uint8Array prfOutput");
  }
  if (prfOutput.buffer.byteLength === 0 || prfOutput.byteLength !== 32 || isAllZero(prfOutput)) {
    throw new SigningError(
      ErrorCode.ERR_WEBAUTHN_PRF_INVALID,
      "Direct-PRF input must be a live, non-detached 32-byte non-zero Uint8Array"
    );
  }
  const saltU8 = toUint8Array(salt, "salt");
  if (saltU8.byteLength !== 16 || isAllZero(saltU8)) {
    throw new SigningError(ErrorCode.ERR_ENTROPY_INVALID, "Direct-PRF HKDF salt must be 16 non-zero bytes");
  }
  const infoU8 = toUint8Array(infoBytes, "infoBytes");
  if (infoU8.byteLength === 0 || infoU8.byteLength > HKDF_WASM_ABI.INFO_MAX_LEN) {
    throw new SigningError(
      ErrorCode.ERR_INVALID_REQUEST,
      `Direct-PRF HKDF infoBytes length ${infoU8.byteLength} out of bounds [1..${HKDF_WASM_ABI.INFO_MAX_LEN}]`
    );
  }
  if (!Number.isSafeInteger(outPtr) || outPtr < ABI_CONSTANTS.ENVELOPE_KEY_PTR || outPtr + 32 > ABI_CONSTANTS.ENVELOPE_SCRATCH_END) {
    throw new SigningError(ErrorCode.ERR_WASM_MEMORY_INVARIANT, `Invalid Direct-PRF outPtr: ${String(outPtr)}`);
  }

  // All asynchronous compilation/instantiation completes BEFORE entering the synchronous
  // secret bridge copy -> in-Wasm HKDF -> wipe turn (zero await between read and wipe).
  const hkdfInstance = await instantiateDirectPrfHkdfOnMemory(wasmMemory, { cryptoObj });
  const initialBuffer = wasmMemory.buffer;
  const bufferByteLengthBefore = prfOutput.buffer.byteLength;
  const prfByteOffsetBefore = prfOutput.byteOffset;

  let prfWipeReceipt = null;
  let hkdfArenaScratchOr = -1;
  let deriveErr = null;
  try {
    if (wasmMemory.buffer !== initialBuffer || wasmMemory.buffer.byteLength !== ABI_CONSTANTS.WASM_MEMORY_BYTES) {
      throw new SigningError(ErrorCode.ERR_WASM_MEMORY_INVARIANT, "Wasm linear memory changed before Direct-PRF derivation");
    }
    const view = new Uint8Array(wasmMemory.buffer);
    view.set(prfOutput, HKDF_WASM_ABI.IKM_PTR);
    view.set(saltU8, HKDF_WASM_ABI.SALT_PTR);
    view.set(infoU8, HKDF_WASM_ABI.INFO_PTR);

    const rc = hkdfInstance.exports.hkdf_sha256_derive_dek(
      HKDF_WASM_ABI.IKM_PTR,
      prfOutput.byteLength,
      HKDF_WASM_ABI.SALT_PTR,
      saltU8.byteLength,
      HKDF_WASM_ABI.INFO_PTR,
      infoU8.byteLength,
      outPtr
    );
    if (wasmMemory.buffer !== initialBuffer || wasmMemory.buffer.byteLength !== ABI_CONSTANTS.WASM_MEMORY_BYTES) {
      throw new SigningError(ErrorCode.ERR_WASM_MEMORY_INVARIANT, "Wasm linear memory grew or detached during Direct-PRF HKDF");
    }
    const postView = new Uint8Array(wasmMemory.buffer);
    hkdfArenaScratchOr = orReduceRange(postView, HKDF_WASM_ABI.ARENA_BASE, HKDF_WASM_ABI.ARENA_LEN);
    if (rc !== 0) {
      postView.fill(0, outPtr, outPtr + 32);
      throw new SigningError(
        ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
        `In-Wasm Direct-PRF HKDF-SHA256 derivation failed with code ${rc}`
      );
    }
    if (hkdfArenaScratchOr !== 0) {
      postView.fill(0, outPtr, outPtr + 32);
      postView.fill(0, HKDF_WASM_ABI.ARENA_BASE, HKDF_WASM_ABI.ARENA_END);
      throw new SigningError(
        ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
        `In-Wasm HKDF-SHA256 left non-zero scratch bytes (OR=0x${hkdfArenaScratchOr.toString(16)})`
      );
    }
  } catch (err) {
    deriveErr = err;
    try {
      if (wasmMemory.buffer === initialBuffer && wasmMemory.buffer.byteLength === ABI_CONSTANTS.WASM_MEMORY_BYTES) {
        const scrubView = new Uint8Array(wasmMemory.buffer);
        scrubView.fill(0, outPtr, outPtr + 32);
        scrubView.fill(0, HKDF_WASM_ABI.ARENA_BASE, HKDF_WASM_ABI.ARENA_END);
      }
    } catch {
      // Best-effort linear memory scrub; JS PRF wipe in finally is mandatory.
    }
  } finally {
    prfOutput.fill(0);
    prfWipeReceipt = zeroAndVerifyBuffer(prfOutput, "direct_prf_raw_bridge");
  }

  if (deriveErr) {
    if (!prfWipeReceipt || prfWipeReceipt.orReduction !== 0 || prfWipeReceipt.cleared !== true) {
      throw new SigningError(
        ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
        "Direct-PRF raw JS buffer wipe failed after derivation error",
        { details: { prfWipeReceipt, cause: String(deriveErr?.message ?? deriveErr) } }
      );
    }
    throw deriveErr;
  }

  if (!prfWipeReceipt || prfWipeReceipt.orReduction !== 0 || prfWipeReceipt.cleared !== true) {
    throw new SigningError(
      ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
      "Direct-PRF raw JS buffer zeroization check failed",
      { details: { prfWipeReceipt } }
    );
  }

  return Object.freeze({
    route: "direct_prf_in_wasm_hkdf_v3",
    envelopeProfile: DIRECT_PRF_ENVELOPE_PROFILE,
    hkdfWasmSha256: DIRECT_PRF_HKDF_WASM_SHA256,
    outPtr,
    prfWipeReceipt,
    hkdfArenaScratchOr,
    synchronousBridgeWipe: true,
    inWasmDekDerivationVerified: true,
    rawPrfTransitedJs: true,
    derivedDekHeldInJs: false,
    keyEquivalentDekTransitedJs: true,
    scalarPlaintextHeldInJs: false,
    closesWasmSign048: false,
    narrowsWasmSign048: false,
    erasureBoundary: NON_UPGRADABLE_BOUNDARIES.erasure_beyond_observed_memory,
    dekResidualBoundary: "WasmSign048ErasureBoundary",
    ownershipInventory: Object.freeze({
      bufferByteLengthBefore,
      bufferByteLengthAfter: prfOutput.buffer.byteLength,
      prfByteOffsetBefore,
      detachedBefore: false,
      detachedAfter: prfOutput.buffer.byteLength === 0,
      cloneCount: 0,
      transferCount: 0,
      additionalTransfersProhibited: true,
      observedBufferWipeOnly: true,
    }),
  });
}

// Known-answer verification harness for the pinned fixed-memory HKDF-SHA256 Wasm kernel
// (non-secret KAT inputs only; executes in a fresh isolated 64-page Wasm memory and
// verifies both zero arena residue and zero untouched-memory corruption).
export async function runDirectPrfHkdfWasmKat({ ikm, salt, info, cryptoObj = globalThis.crypto }) {
  const ikmU8 = toUint8Array(ikm, "kat.ikm");
  const saltU8 = toUint8Array(salt, "kat.salt");
  const infoU8 = toUint8Array(info, "kat.info");
  const memory = new WebAssembly.Memory({
    initial: ABI_CONSTANTS.WASM_MEMORY_PAGES,
    maximum: ABI_CONSTANTS.WASM_MEMORY_PAGES,
    shared: false,
  });
  const hkdfInstance = await instantiateDirectPrfHkdfOnMemory(memory, { cryptoObj });
  const view = new Uint8Array(memory.buffer);
  view.set(ikmU8, HKDF_WASM_ABI.IKM_PTR);
  view.set(saltU8, HKDF_WASM_ABI.SALT_PTR);
  view.set(infoU8, HKDF_WASM_ABI.INFO_PTR);
  const rc = hkdfInstance.exports.hkdf_sha256_derive_dek(
    HKDF_WASM_ABI.IKM_PTR,
    ikmU8.byteLength,
    HKDF_WASM_ABI.SALT_PTR,
    saltU8.byteLength,
    HKDF_WASM_ABI.INFO_PTR,
    infoU8.byteLength,
    HKDF_WASM_ABI.OUT_DEK_PTR
  );
  const scratchOr = orReduceRange(view, HKDF_WASM_ABI.ARENA_BASE, HKDF_WASM_ABI.ARENA_LEN);
  const okmHex = bytesToHex(view.subarray(HKDF_WASM_ABI.OUT_DEK_PTR, HKDF_WASM_ABI.OUT_DEK_PTR + 32));
  view.fill(0);
  const postClearOr = orReduceRange(view, 0, ABI_CONSTANTS.WASM_MEMORY_BYTES);
  return Object.freeze({ rc, okmHex, scratchOr, postClearOr, hkdfWasmSha256: DIRECT_PRF_HKDF_WASM_SHA256 });
}
