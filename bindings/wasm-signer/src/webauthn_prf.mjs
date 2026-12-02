// WebAuthn PRF admission verification boundary, Permissions Policy checks,
// and signer-Window HKDF-SHA-256 non-extractable wrapping key derivation (WASM-SIGN-007, 041, 043).

import {
  ErrorCode,
  SigningError,
  bytesToHex,
  constantTimeEqual,
  isAllZero,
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
