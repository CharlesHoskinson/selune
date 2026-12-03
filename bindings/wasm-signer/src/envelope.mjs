// secp256k1 Authenticated AES-256-GCM Key Envelopes (WASM-SIGN-006, 008, 009; SFC-008, 009, 010, 027, 029).
// Enforces <= 4 KiB envelope size, 128-bit AES-GCM tag, fresh random 128-bit salt + 96-bit IV,
// collision checks against retained metadata, canonical AAD binding, separate ECDSA vs BIP-340
// enrollments, explicit passphrase recovery opt-in, synchronous DEK bridge wipe, explicit v1
// migration consent, and Direct-PRF in-Wasm HKDF-SHA256 derivation profile.

import {
  ABI_CONSTANTS,
  ENVELOPE_SCHEMA_VERSION,
  ENVELOPE_SCHEMA_VERSION_V1,
  ENVELOPE_SCHEMA_VERSION_V2,
  ErrorCode,
  KeyAlgorithm,
  NON_UPGRADABLE_BOUNDARIES,
  ProfileAlgorithm,
  SigningError,
  SigningProfile,
  WrappingMethod,
  assertEnumValue,
  bytesToHex,
  hexToBytes,
  isAllZero,
  orReduceRange,
  toUint8Array,
  zeroAndVerifyBuffer,
} from "./types.mjs";
import { PINNED_ARGON2ID_PARAMS, deriveArgon2idKey, validateArgon2idParams } from "./argon2id.mjs";
import { sha256, validateOrigin } from "./framing.mjs";
import {
  DIRECT_PRF_ENVELOPE_PROFILE,
  DIRECT_PRF_HKDF_DOMAIN,
  HKDF_WASM_ABI,
  buildDirectPrfHkdfInfo,
  buildStablePrfEvalInput,
  deriveDirectPrfDekInWasm,
} from "./webauthn_prf.mjs";

const TEXT_ENCODER = new TextEncoder();

export const ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF = 3;

export const EnvelopeProfile = Object.freeze({
  LegacyV1: "legacy_direct_v1",
  WrappedDekV2: "wrapped_dek_v2",
  DirectPrfHkdfV1: DIRECT_PRF_ENVELOPE_PROFILE,
});

export const PINNED_DIRECT_PRF_KDF_PARAMS = Object.freeze({
  kdf: "HKDF-SHA256",
  hash: "SHA-256",
  saltBytes: 16,
  keyBits: 256,
  domain: DIRECT_PRF_HKDF_DOMAIN,
  execution: "wasm_fixed_linear_memory",
});

export const PINNED_PBKDF2_PARAMS = Object.freeze({
  hash: "SHA-256",
  iterations: 600000,
  saltBytes: 16,
  keyBits: 256,
});

const ALLOWED_ENVELOPE_V1_KEYS = new Set([
  "schemaVersion",
  "wrappingMethod",
  "vaultId",
  "keyId",
  "epoch",
  "algorithm",
  "kdfParams",
  "publicKeyHex",
  "saltHex",
  "ivHex",
  "ciphertextHex",
  "recoveryRoutes",
]);

const ALLOWED_ENVELOPE_V2_KEYS = new Set([
  ...ALLOWED_ENVELOPE_V1_KEYS,
  "wrapIvHex",
  "wrappedKeyHex",
]);

const ALLOWED_ENVELOPE_V3_DIRECT_PRF_KEYS = new Set([
  "schemaVersion",
  "envelopeProfile",
  "wrappingMethod",
  "vaultId",
  "keyId",
  "epoch",
  "keySlot",
  "signingProfile",
  "curve",
  "algorithm",
  "rpId",
  "origin",
  "credentialIdHex",
  "prfEvalInputSha256Hex",
  "kdfParams",
  "publicKeyHex",
  "saltHex",
  "ivHex",
  "ciphertextHex",
  "recoveryRoutes",
]);

function canonicalizeJsonValue(val, pathLabel = "envelope") {
  if (val === undefined) {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_MALFORMED,
      `Envelope canonicalization rejects undefined value at ${pathLabel}`
    );
  }
  if (val === null) {
    return null;
  }
  const valueType = typeof val;
  if (valueType === "number") {
    if (!Number.isFinite(val)) {
      throw new SigningError(
        ErrorCode.ERR_ENVELOPE_MALFORMED,
        `Envelope canonicalization rejects non-finite number (${String(val)}) at ${pathLabel}`
      );
    }
    if (Object.is(val, -0)) {
      throw new SigningError(
        ErrorCode.ERR_ENVELOPE_MALFORMED,
        `Envelope canonicalization rejects negative zero at ${pathLabel}`
      );
    }
    return val;
  }
  if (valueType === "string" || valueType === "boolean") {
    return val;
  }
  if (valueType !== "object") {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_MALFORMED,
      `Envelope canonicalization rejects non-JSON type '${valueType}' at ${pathLabel}`
    );
  }
  if (Array.isArray(val)) {
    const outArr = new Array(val.length);
    for (let i = 0; i < val.length; i += 1) {
      if (!Object.prototype.hasOwnProperty.call(val, i)) {
        throw new SigningError(
          ErrorCode.ERR_ENVELOPE_MALFORMED,
          `Envelope canonicalization rejects sparse array hole at ${pathLabel}[${i}]`
        );
      }
      outArr[i] = canonicalizeJsonValue(val[i], `${pathLabel}[${i}]`);
    }
    return outArr;
  }
  const proto = Object.getPrototypeOf(val);
  if (proto !== Object.prototype && proto !== null) {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_MALFORMED,
      `Envelope canonicalization requires plain JSON objects at ${pathLabel}`
    );
  }
  if (typeof val.toJSON === "function") {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_MALFORMED,
      `Envelope canonicalization rejects custom toJSON property at ${pathLabel}`
    );
  }
  const out = Object.create(null);
  for (const key of Object.keys(val).sort()) {
    Object.defineProperty(out, key, {
      value: canonicalizeJsonValue(val[key], `${pathLabel}.${key}`),
      enumerable: true,
      writable: true,
      configurable: true,
    });
  }
  return out;
}

export async function computeEnvelopeDigest(envelope, cryptoObj = globalThis.crypto) {
  if (!envelope || typeof envelope !== "object" || Array.isArray(envelope)) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Cannot compute digest of non-object envelope");
  }
  const canonical = canonicalizeJsonValue(envelope);
  const payload = TEXT_ENCODER.encode(`SELUNE-ENVELOPE-DIGEST-V1\0${JSON.stringify(canonical)}`);
  return bytesToHex(await sha256(payload, cryptoObj));
}

function validateDirectPrfKdfParams(params) {
  if (!params || typeof params !== "object" || Array.isArray(params)) {
    throw new SigningError(ErrorCode.ERR_KDF_PARAMS_UNSUPPORTED, "Direct-PRF envelope missing kdfParams");
  }
  const keys = Object.keys(params).sort();
  const expectedKeys = Object.keys(PINNED_DIRECT_PRF_KDF_PARAMS).sort();
  if (keys.length !== expectedKeys.length || keys.some((k, i) => k !== expectedKeys[i])) {
    throw new SigningError(ErrorCode.ERR_KDF_PARAMS_UNSUPPORTED, "Direct-PRF kdfParams keys mismatch");
  }
  for (const k of expectedKeys) {
    if (params[k] !== PINNED_DIRECT_PRF_KDF_PARAMS[k]) {
      throw new SigningError(
        ErrorCode.ERR_KDF_PARAMS_UNSUPPORTED,
        `Direct-PRF kdfParams.${k} mismatch: expected ${String(PINNED_DIRECT_PRF_KDF_PARAMS[k])}, got ${String(params[k])}`
      );
    }
  }
  return PINNED_DIRECT_PRF_KDF_PARAMS;
}

function normalizeDirectPrfSlot(keySlot) {
  if (typeof keySlot === "string" && /^[A-Za-z0-9._-]{1,64}$/.test(keySlot)) {
    return keySlot;
  }
  throw new SigningError(
    ErrorCode.ERR_ENVELOPE_MALFORMED,
    `Invalid Direct-PRF keySlot (canonical string required): ${typeof keySlot === "string" ? keySlot : typeof keySlot}`
  );
}

function validateEnvelopeIdentityFields(obj) {
  if (!obj || typeof obj !== "object" || Array.isArray(obj)) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Envelope identity header must be a plain object");
  }
  if (typeof obj.vaultId !== "string" || obj.vaultId.length === 0 || obj.vaultId.length > 128) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Invalid vaultId");
  }
  if (typeof obj.keyId !== "string" || obj.keyId.length === 0 || obj.keyId.length > 128) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Invalid keyId");
  }
  if (typeof obj.epoch !== "number" || !Number.isSafeInteger(obj.epoch) || obj.epoch < 1) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Invalid envelope epoch");
  }
}

function buildEnvelopeDekWrapAad(canonicalAad, ivBytes, ciphertextBytes) {
  const prefix = TEXT_ENCODER.encode("SELUNE-ENVELOPE-DEK-WRAP-V2\0");
  const out = new Uint8Array(prefix.byteLength + canonicalAad.byteLength + ivBytes.byteLength + ciphertextBytes.byteLength);
  let off = 0;
  out.set(prefix, off);
  off += prefix.byteLength;
  out.set(canonicalAad, off);
  off += canonicalAad.byteLength;
  out.set(ivBytes, off);
  off += ivBytes.byteLength;
  out.set(ciphertextBytes, off);
  return out;
}

function assertSecp256k1Algorithm(algorithm) {
  assertEnumValue(KeyAlgorithm, algorithm, "algorithm");
  if (algorithm !== KeyAlgorithm.Secp256k1Ecdsa && algorithm !== KeyAlgorithm.Secp256k1Bip340) {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_MALFORMED,
      `Encrypted envelopes apply only to secp256k1 algorithms, got ${algorithm}`
    );
  }
  return algorithm;
}

function validatePublicKeyForAlgorithm(algorithm, publicKeyHex) {
  if (typeof publicKeyHex !== "string" || !/^[0-9a-f]+$/.test(publicKeyHex)) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "publicKeyHex must be lowercase hex");
  }
  if (algorithm === KeyAlgorithm.Secp256k1Ecdsa) {
    if (publicKeyHex.length !== 66 || (!publicKeyHex.startsWith("02") && !publicKeyHex.startsWith("03"))) {
      throw new SigningError(
        ErrorCode.ERR_ENVELOPE_MALFORMED,
        "Secp256k1Ecdsa requires a 33-byte compressed SEC1 public key (02/03 prefix)"
      );
    }
  } else if (algorithm === KeyAlgorithm.Secp256k1Bip340) {
    if (publicKeyHex.length !== 64) {
      throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Secp256k1Bip340 requires a 32-byte x-only public key");
    }
  }
  return publicKeyHex;
}

export function buildEnvelopeCanonicalAad(header) {
  validateEnvelopeIdentityFields(header);
  const alg = assertSecp256k1Algorithm(header.algorithm);
  const method = assertEnumValue(WrappingMethod, header.wrappingMethod, "wrappingMethod", ErrorCode.ERR_ENVELOPE_MALFORMED);
  const pubHex = validatePublicKeyForAlgorithm(alg, header.publicKeyHex);
  if (
    header.schemaVersion !== ENVELOPE_SCHEMA_VERSION_V1 &&
    header.schemaVersion !== ENVELOPE_SCHEMA_VERSION_V2 &&
    header.schemaVersion !== ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF
  ) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, `Unsupported envelope schemaVersion: ${String(header.schemaVersion)}`);
  }
  const rawRoutes = Array.isArray(header.recoveryRoutes) ? header.recoveryRoutes : [method];
  if (rawRoutes.length === 0 || rawRoutes.length > 8) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Envelope recoveryRoutes must contain 1..8 valid wrapping methods");
  }
  const normalizedRoutes = rawRoutes.map((route) =>
    assertEnumValue(WrappingMethod, route, "recoveryRoutes[]", ErrorCode.ERR_ENVELOPE_MALFORMED)
  );

  if (header.schemaVersion === ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF) {
    if (header.envelopeProfile !== EnvelopeProfile.DirectPrfHkdfV1) {
      throw new SigningError(
        ErrorCode.ERR_ENVELOPE_MALFORMED,
        `Direct-PRF v3 envelope requires envelopeProfile='${EnvelopeProfile.DirectPrfHkdfV1}'`
      );
    }
    if (method !== WrappingMethod.WebAuthnPrfV1) {
      throw new SigningError(
        ErrorCode.ERR_ENVELOPE_MALFORMED,
        `Direct-PRF v3 envelope requires wrappingMethod='${WrappingMethod.WebAuthnPrfV1}'`
      );
    }
    const normalizedSlot = normalizeDirectPrfSlot(header.keySlot);
    if (!Object.values(SigningProfile).includes(header.signingProfile)) {
      throw new SigningError(
        ErrorCode.ERR_UNSUPPORTED_PROFILE,
        `Invalid Direct-PRF signingProfile: ${String(header.signingProfile)}`
      );
    }
    if (ProfileAlgorithm[header.signingProfile] !== alg) {
      throw new SigningError(
        ErrorCode.ERR_KEY_MISMATCH,
        `Direct-PRF signingProfile ${header.signingProfile} incompatible with algorithm ${alg}`
      );
    }
    if (header.curve !== "secp256k1") {
      throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, `Invalid Direct-PRF curve: ${String(header.curve)}`);
    }
    const cleanOrigin = validateOrigin(header.origin, "Direct-PRF envelope origin");
    const parsedOrigin = new URL(cleanOrigin);
    if (typeof header.rpId !== "string" || header.rpId !== parsedOrigin.hostname) {
      throw new SigningError(
        ErrorCode.ERR_WEBAUTHN_FAILED,
        `Direct-PRF rpId '${String(header.rpId)}' must match origin hostname '${parsedOrigin.hostname}'`
      );
    }
    if (
      typeof header.credentialIdHex !== "string" ||
      !/^[0-9a-f]{8,256}$/.test(header.credentialIdHex) ||
      header.credentialIdHex.length % 2 !== 0
    ) {
      throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "Direct-PRF envelope requires valid lowercase hex credentialIdHex");
    }
    if (typeof header.prfEvalInputSha256Hex !== "string" || !/^[0-9a-f]{64}$/.test(header.prfEvalInputSha256Hex)) {
      throw new SigningError(ErrorCode.ERR_WEBAUTHN_PRF_INVALID, "Direct-PRF envelope requires 64-hex prfEvalInputSha256Hex");
    }
    const validatedKdf = validateDirectPrfKdfParams(header.kdfParams);
    const canonicalDirectObj = {
      domain: "SELUNE-ENVELOPE-AAD-DIRECT-PRF-V3",
      schemaVersion: ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF,
      envelopeProfile: EnvelopeProfile.DirectPrfHkdfV1,
      wrappingMethod: method,
      vaultId: header.vaultId,
      keyId: header.keyId,
      epoch: header.epoch,
      keySlot: normalizedSlot,
      signingProfile: header.signingProfile,
      curve: "secp256k1",
      algorithm: alg,
      rpId: header.rpId,
      origin: cleanOrigin,
      credentialIdHex: header.credentialIdHex,
      prfEvalInputSha256Hex: header.prfEvalInputSha256Hex,
      kdfParams: validatedKdf,
      publicKeyHex: pubHex,
      recoveryRoutes: normalizedRoutes,
    };
    return TEXT_ENCODER.encode(JSON.stringify(canonicalDirectObj));
  }

  // Strict domain separation between v0.3.1 v1 direct envelopes and v0.3.2 v2 two-tier in-WASM envelopes (`R2-B01`).
  const domain =
    header.schemaVersion === ENVELOPE_SCHEMA_VERSION_V1
      ? "SELUNE-ENVELOPE-AAD-V1"
      : "SELUNE-ENVELOPE-AAD-V2";
  const canonicalObj = {
    domain,
    schemaVersion: header.schemaVersion,
    wrappingMethod: method,
    vaultId: header.vaultId,
    keyId: header.keyId,
    epoch: header.epoch,
    algorithm: alg,
    kdfParams: header.kdfParams ?? null,
    publicKeyHex: pubHex,
    recoveryRoutes: normalizedRoutes,
  };
  return TEXT_ENCODER.encode(JSON.stringify(canonicalObj));
}

export function validatePbkdf2Params(params) {
  if (!params || typeof params !== "object") {
    throw new SigningError(ErrorCode.ERR_KDF_PARAMS_UNSUPPORTED, "Missing PBKDF2 parameters");
  }
  const { hash, iterations, saltBytes = 16, keyBits = 256 } = params;
  if (hash !== "SHA-256" || saltBytes !== 16 || keyBits !== 256 || !Number.isSafeInteger(iterations)) {
    throw new SigningError(ErrorCode.ERR_KDF_PARAMS_UNSUPPORTED, "Unsupported PBKDF2-SHA256 parameters");
  }
  if (iterations !== PINNED_PBKDF2_PARAMS.iterations) {
    throw new SigningError(
      ErrorCode.ERR_KDF_PARAMS_UNSUPPORTED,
      `Production PBKDF2 requires pinned 600000 iterations, got ${iterations}`
    );
  }
  return Object.freeze({ hash, iterations, saltBytes, keyBits });
}

export function assertExplicitPassphraseConsent(options = {}) {
  if (options.prfFailedAutoFallback === true) {
    throw new SigningError(
      ErrorCode.ERR_PASSPHRASE_NOT_OPTED_IN,
      "Automatic fallback from failed/denied WebAuthn PRF to passphrase recovery is forbidden"
    );
  }
  if (options.passphraseRecoveryOptIn !== true) {
    throw new SigningError(
      ErrorCode.ERR_PASSPHRASE_NOT_OPTED_IN,
      "Passphrase recovery requires explicit user opt-in"
    );
  }
  if (options.managedDomInputExceptionApproved !== true) {
    throw new SigningError(
      ErrorCode.ERR_PASSPHRASE_NOT_OPTED_IN,
      "Passphrase recovery requires separate approval of the managed DOM input exception"
    );
  }
}

export async function derivePassphraseWrappingKey({
  passphraseBytes,
  salt,
  wrappingMethod,
  kdfParams,
  passphraseRecoveryOptIn,
  managedDomInputExceptionApproved,
  prfFailedAutoFallback = false,
  cryptoObj = globalThis.crypto,
}) {
  assertExplicitPassphraseConsent({
    passphraseRecoveryOptIn,
    managedDomInputExceptionApproved,
    prfFailedAutoFallback,
  });

  const pwd = toUint8Array(passphraseBytes, "passphraseBytes");
  if (pwd.byteLength < 8 || pwd.byteLength > 1024) {
    throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, "Passphrase length must be between 8 and 1024 bytes");
  }
  const saltU8 = toUint8Array(salt, "salt");
  if (saltU8.byteLength !== 16 || isAllZero(saltU8)) {
    throw new SigningError(ErrorCode.ERR_ENTROPY_INVALID, "Envelope salt must be 16 non-zero random bytes");
  }

  if (wrappingMethod === WrappingMethod.Pbkdf2Sha256V1) {
    const validated = validatePbkdf2Params(kdfParams ?? PINNED_PBKDF2_PARAMS);
    const baseKey = await cryptoObj.subtle.importKey("raw", pwd, "PBKDF2", false, ["deriveKey"]);
    const aesKey = await cryptoObj.subtle.deriveKey(
      {
        name: "PBKDF2",
        hash: validated.hash,
        salt: saltU8,
        iterations: validated.iterations,
      },
      baseKey,
      { name: "AES-GCM", length: validated.keyBits },
      false,
      ["encrypt", "decrypt"]
    );
    return { wrappingKey: aesKey, kdfParams: validated };
  }

  if (wrappingMethod === WrappingMethod.Argon2idV1) {
    const validated = validateArgon2idParams(kdfParams ?? PINNED_ARGON2ID_PARAMS);
    const rawKey = deriveArgon2idKey(pwd, saltU8, validated);
    try {
      const aesKey = await cryptoObj.subtle.importKey(
        "raw",
        rawKey,
        { name: "AES-GCM", length: 256 },
        false,
        ["encrypt", "decrypt"]
      );
      return { wrappingKey: aesKey, kdfParams: validated };
    } finally {
      zeroAndVerifyBuffer(rawKey, "argon2id_derived_raw_key");
    }
  }

  throw new SigningError(
    ErrorCode.ERR_KDF_PARAMS_UNSUPPORTED,
    `Unsupported passphrase wrappingMethod: ${String(wrappingMethod)}`
  );
}

function drawUniqueFreshBytes(byteLen, retainedHexSet, label, cryptoObj) {
  if (!(retainedHexSet instanceof Set)) {
    throw new SigningError(
      ErrorCode.ERR_INVALID_REQUEST,
      `Missing mandatory retained ${label} Set for collision checking`
    );
  }
  const buf = new Uint8Array(byteLen);
  for (let attempt = 0; attempt < 16; attempt += 1) {
    cryptoObj.getRandomValues(buf);
    if (isAllZero(buf)) continue;
    const hex = bytesToHex(buf);
    if (!retainedHexSet.has(hex)) {
      return { bytes: buf, hex };
    }
  }
  throw new SigningError(
    ErrorCode.ERR_ENTROPY_INVALID,
    `Failed to draw collision-free random ${label} against retained metadata`
  );
}

async function sealSecp256k1EnvelopeV2Internal({
  secretScalar32,
  wrappingKey,
  wrappingMethod,
  vaultId,
  keyId,
  epoch,
  algorithm,
  kdfParams,
  publicKeyHex,
  saltBytes,
  saltHex,
  retainedSalts,
  retainedIvs,
  recoveryRoutes,
  recordSaltInRetained,
  cryptoObj,
}) {
  const { bytes: ivBytes, hex: ivHex } = drawUniqueFreshBytes(12, retainedIvs, "iv", cryptoObj);
  retainedIvs.add(ivHex);
  const { bytes: wrapIvBytes, hex: wrapIvHex } = drawUniqueFreshBytes(12, retainedIvs, "wrap_iv", cryptoObj);

  const normalizedRoutes = Array.isArray(recoveryRoutes) ? [...recoveryRoutes] : [wrappingMethod];
  const header = {
    schemaVersion: ENVELOPE_SCHEMA_VERSION_V2,
    wrappingMethod,
    vaultId,
    keyId,
    epoch,
    algorithm,
    kdfParams: kdfParams ?? null,
    publicKeyHex: validatePublicKeyForAlgorithm(algorithm, publicKeyHex),
    recoveryRoutes: normalizedRoutes,
  };
  const aad = buildEnvelopeCanonicalAad(header);

  // Two-tier authenticated envelope (`R1-14`, `R2-B01`, schemaVersion=2):
  // 1. Fresh 32-byte per-envelope DEK seals `secretScalar32` with AES-256-GCM(iv, canonicalAad),
  //    decrypted strictly inside linear-memory Wasm via `ws_unwrap_secp256k1_envelope`.
  // 2. Non-extractable WebCrypto `wrappingKey` (KEK) authenticates & wraps ONLY the 32-byte DEK
  //    bound to `SELUNE-ENVELOPE-DEK-WRAP-V2\0 || canonicalAad || iv || ciphertext`.
  // Note: the 32-byte per-envelope DEK transits an inventoried JS Uint8Array bridge during seal
  // and unwrap before immediate zeroization + OR-readback verification; residual host/V8 copies
  // remain explicitly classified under permanent non-upgradable boundary WasmSign048.
  const dek = new Uint8Array(32);
  let ciphertext;
  let wrappedKey;
  try {
    do {
      cryptoObj.getRandomValues(dek);
    } while (isAllZero(dek));

    const dekCryptoKey = await cryptoObj.subtle.importKey(
      "raw",
      dek,
      { name: "AES-GCM", length: 256 },
      false,
      ["encrypt"]
    );
    const ciphertextBuf = await cryptoObj.subtle.encrypt(
      { name: "AES-GCM", iv: ivBytes, additionalData: aad, tagLength: 128 },
      dekCryptoKey,
      secretScalar32
    );
    ciphertext = new Uint8Array(ciphertextBuf);
    // 32B scalar + 16B GCM tag = 48B ciphertext
    if (ciphertext.byteLength !== 48) {
      throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Unexpected AES-256-GCM ciphertext length");
    }

    const wrapAad = buildEnvelopeDekWrapAad(aad, ivBytes, ciphertext);
    const wrappedKeyBuf = await cryptoObj.subtle.encrypt(
      { name: "AES-GCM", iv: wrapIvBytes, additionalData: wrapAad, tagLength: 128 },
      wrappingKey,
      dek
    );
    wrappedKey = new Uint8Array(wrappedKeyBuf);
    if (wrappedKey.byteLength !== 48) {
      throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Unexpected wrapped DEK ciphertext length");
    }
  } finally {
    zeroAndVerifyBuffer(dek, "seal_envelope_dek_ephemeral");
  }

  const envelope = Object.freeze({
    ...header,
    saltHex,
    ivHex,
    ciphertextHex: bytesToHex(ciphertext),
    wrapIvHex,
    wrappedKeyHex: bytesToHex(wrappedKey),
    recoveryRoutes: normalizedRoutes,
  });

  const encodedSize = TEXT_ENCODER.encode(JSON.stringify(envelope)).byteLength;
  if (encodedSize > ABI_CONSTANTS.MAX_ENVELOPE_BYTES) {
    throw new SigningError(
      ErrorCode.ERR_PAYLOAD_TOO_LARGE,
      `Serialized envelope (${encodedSize} B) exceeds 4 KiB cap (${ABI_CONSTANTS.MAX_ENVELOPE_BYTES})`
    );
  }

  if (recordSaltInRetained && retainedSalts instanceof Set) {
    retainedSalts.add(saltHex);
  }
  retainedIvs.add(wrapIvHex);

  return envelope;
}

export async function sealSecp256k1Envelope({
  secretScalar32,
  wrappingKey,
  wrappingMethod,
  vaultId,
  keyId,
  epoch,
  algorithm,
  kdfParams,
  publicKeyHex,
  salt = null,
  retainedSalts,
  retainedIvs,
  recoveryRoutes = null,
  cryptoObj = globalThis.crypto,
}) {
  validateEnvelopeIdentityFields({ vaultId, keyId, epoch });
  assertSecp256k1Algorithm(algorithm);
  assertEnumValue(WrappingMethod, wrappingMethod, "wrappingMethod", ErrorCode.ERR_ENVELOPE_MALFORMED);
  if (!(retainedSalts instanceof Set) || !(retainedIvs instanceof Set)) {
    throw new SigningError(
      ErrorCode.ERR_INVALID_REQUEST,
      "sealSecp256k1Envelope requires retainedSalts and retainedIvs Set instances for collision prevention"
    );
  }
  const scalar = toUint8Array(secretScalar32, "secretScalar32");
  if (scalar.byteLength !== 32 || isAllZero(scalar)) {
    throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "secp256k1 secret scalar must be 32 non-zero bytes");
  }
  if (!wrappingKey || wrappingKey.extractable !== false) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Envelope wrappingKey must be a non-extractable AES-GCM CryptoKey");
  }

  let saltBytes;
  let saltHex;
  if (salt !== null) {
    saltBytes = toUint8Array(salt, "salt");
    if (saltBytes.byteLength !== 16 || isAllZero(saltBytes)) {
      throw new SigningError(ErrorCode.ERR_ENTROPY_INVALID, "Envelope salt must be 16 non-zero bytes");
    }
    saltHex = bytesToHex(saltBytes);
    if (retainedSalts.has(saltHex)) {
      throw new SigningError(ErrorCode.ERR_ENTROPY_INVALID, "Salt collision against retained envelope metadata");
    }
  } else {
    const drawn = drawUniqueFreshBytes(16, retainedSalts, "salt", cryptoObj);
    saltBytes = drawn.bytes;
    saltHex = drawn.hex;
  }

  return sealSecp256k1EnvelopeV2Internal({
    secretScalar32: scalar,
    wrappingKey,
    wrappingMethod,
    vaultId,
    keyId,
    epoch,
    algorithm,
    kdfParams,
    publicKeyHex,
    saltBytes,
    saltHex,
    retainedSalts,
    retainedIvs,
    recoveryRoutes,
    recordSaltInRetained: true,
    cryptoObj,
  });
}

// Authenticated Direct-PRF v3 envelope sealer (SFC-008, 009):
// Binds verified WebAuthn origin, rpId, credentialId, stable PRF eval input, vault,
// key, epoch, keySlot, signingProfile, and curve into BOTH the canonical in-Wasm
// HKDF-SHA256 info transcript and the canonical AES-256-GCM AAD.
// Derives the 32-byte DEK via the pinned fixed-linear-memory HKDF-SHA256 Wasm kernel
// and immediately zeros all raw PRF / transient seal buffers.
export async function sealSecp256k1DirectPrfEnvelope({
  secretScalar32,
  verifiedAssertion,
  prfOutput,
  prfEvalInput = null,
  vaultId,
  keyId,
  epoch,
  keySlot,
  signingProfile,
  curve = "secp256k1",
  algorithm,
  publicKeyHex,
  salt = null,
  retainedSalts,
  retainedIvs,
  recoveryRoutes = null,
  cryptoObj = globalThis.crypto,
}) {
  validateEnvelopeIdentityFields({ vaultId, keyId, epoch });
  assertSecp256k1Algorithm(algorithm);
  if (curve !== "secp256k1") {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, `Direct-PRF secp256k1 profile requires curve='secp256k1', got ${String(curve)}`);
  }
  if (!Object.values(SigningProfile).includes(signingProfile) || ProfileAlgorithm[signingProfile] !== algorithm) {
    throw new SigningError(
      ErrorCode.ERR_KEY_MISMATCH,
      `Direct-PRF signingProfile ${String(signingProfile)} incompatible with algorithm ${algorithm}`
    );
  }
  if (!(retainedSalts instanceof Set) || !(retainedIvs instanceof Set)) {
    throw new SigningError(
      ErrorCode.ERR_INVALID_REQUEST,
      "sealSecp256k1DirectPrfEnvelope requires retainedSalts and retainedIvs Set instances"
    );
  }
  const scalar = toUint8Array(secretScalar32, "secretScalar32");
  if (scalar.byteLength !== 32 || isAllZero(scalar)) {
    throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "secp256k1 secret scalar must be 32 non-zero bytes");
  }
  if (
    !verifiedAssertion ||
    typeof verifiedAssertion !== "object" ||
    verifiedAssertion.verified !== true ||
    verifiedAssertion.userPresent !== true ||
    verifiedAssertion.userVerified !== true
  ) {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "Direct-PRF seal requires verified WebAuthn UP+UV assertion");
  }
  if (verifiedAssertion.authenticatorKind === "physical" && verifiedAssertion.signatureVerified !== true) {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "Physical WebAuthn Direct-PRF seal requires signatureVerified=true");
  }
  const cleanOrigin = validateOrigin(verifiedAssertion.origin, "verifiedAssertion.origin");
  const parsedOrigin = new URL(cleanOrigin);
  if (typeof verifiedAssertion.rpId !== "string" || verifiedAssertion.rpId !== parsedOrigin.hostname) {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "verifiedAssertion rpId/origin hostname mismatch");
  }
  const credentialIdHex = verifiedAssertion.credentialIdHex;
  if (typeof credentialIdHex !== "string" || !/^[0-9a-f]{8,256}$/.test(credentialIdHex) || credentialIdHex.length % 2 !== 0) {
    throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "verifiedAssertion missing valid credentialIdHex");
  }
  const normalizedSlot = normalizeDirectPrfSlot(keySlot);
  const expectedStableEvalInput = await buildStablePrfEvalInput({
    credentialId: hexToBytes(credentialIdHex, "credentialIdHex"),
    keySlot: normalizedSlot,
    cryptoObj,
  });
  if (prfEvalInput !== null) {
    const providedEval = toUint8Array(prfEvalInput, "prfEvalInput");
    if (
      providedEval.byteLength !== expectedStableEvalInput.byteLength ||
      bytesToHex(providedEval) !== bytesToHex(expectedStableEvalInput)
    ) {
      throw new SigningError(
        ErrorCode.ERR_WEBAUTHN_PRF_INVALID,
        "Provided prfEvalInput does not match canonical stable PRF eval input for (credentialId, keySlot)"
      );
    }
  }
  const prfEvalInputSha256Hex = bytesToHex(await sha256(expectedStableEvalInput, cryptoObj));

  let saltBytes;
  let saltHex;
  if (salt !== null) {
    saltBytes = toUint8Array(salt, "salt");
    if (saltBytes.byteLength !== 16 || isAllZero(saltBytes)) {
      throw new SigningError(ErrorCode.ERR_ENTROPY_INVALID, "Direct-PRF envelope salt must be 16 non-zero bytes");
    }
    saltHex = bytesToHex(saltBytes);
    if (retainedSalts.has(saltHex)) {
      throw new SigningError(ErrorCode.ERR_ENTROPY_INVALID, "Direct-PRF salt collision against retained metadata");
    }
  } else {
    const drawn = drawUniqueFreshBytes(16, retainedSalts, "salt", cryptoObj);
    saltBytes = drawn.bytes;
    saltHex = drawn.hex;
  }
  const { bytes: ivBytes, hex: ivHex } = drawUniqueFreshBytes(12, retainedIvs, "iv", cryptoObj);

  const normalizedRoutes = Array.isArray(recoveryRoutes) ? [...recoveryRoutes] : [WrappingMethod.WebAuthnPrfV1];
  const header = {
    schemaVersion: ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF,
    envelopeProfile: EnvelopeProfile.DirectPrfHkdfV1,
    wrappingMethod: WrappingMethod.WebAuthnPrfV1,
    vaultId,
    keyId,
    epoch,
    keySlot: normalizedSlot,
    signingProfile,
    curve: "secp256k1",
    algorithm,
    rpId: verifiedAssertion.rpId,
    origin: cleanOrigin,
    credentialIdHex,
    prfEvalInputSha256Hex,
    kdfParams: PINNED_DIRECT_PRF_KDF_PARAMS,
    publicKeyHex: validatePublicKeyForAlgorithm(algorithm, publicKeyHex),
    recoveryRoutes: normalizedRoutes,
  };
  const aad = buildEnvelopeCanonicalAad(header);
  if (aad.byteLength > ABI_CONSTANTS.ENVELOPE_AAD_MAX) {
    throw new SigningError(
      ErrorCode.ERR_PAYLOAD_TOO_LARGE,
      `Direct-PRF canonical AAD (${aad.byteLength} B) exceeds WASM ABI cap (${ABI_CONSTANTS.ENVELOPE_AAD_MAX})`
    );
  }
  const hkdfInfo = buildDirectPrfHkdfInfo({
    vaultId,
    keyId,
    epoch,
    keySlot: normalizedSlot,
    signingProfile,
    curve: "secp256k1",
    algorithm,
    rpId: verifiedAssertion.rpId,
    origin: cleanOrigin,
    credentialIdHex,
    prfEvalInputSha256Hex,
    envelopeProfile: EnvelopeProfile.DirectPrfHkdfV1,
  });

  // Derive the 32-byte DEK via the exact pinned fixed-memory HKDF-SHA256 Wasm kernel
  // (synchronously zeroing `prfOutput` in `finally`), encrypt `scalar`, and zero all memory.
  const sealMem = new WebAssembly.Memory({
    initial: ABI_CONSTANTS.WASM_MEMORY_PAGES,
    maximum: ABI_CONSTANTS.WASM_MEMORY_PAGES,
    shared: false,
  });
  let prfDerivationReceipt;
  let ciphertext;
  try {
    prfDerivationReceipt = await deriveDirectPrfDekInWasm({
      prfOutput,
      salt: saltBytes,
      infoBytes: hkdfInfo,
      wasmMemory: sealMem,
      outPtr: HKDF_WASM_ABI.OUT_DEK_PTR,
      cryptoObj,
    });
    const memView = new Uint8Array(sealMem.buffer);
    const dekSlice = memView.subarray(HKDF_WASM_ABI.OUT_DEK_PTR, HKDF_WASM_ABI.OUT_DEK_PTR + 32);
    const dekCryptoKey = await cryptoObj.subtle.importKey(
      "raw",
      dekSlice,
      { name: "AES-GCM", length: 256 },
      false,
      ["encrypt"]
    );
    const ctBuf = await cryptoObj.subtle.encrypt(
      { name: "AES-GCM", iv: ivBytes, additionalData: aad, tagLength: 128 },
      dekCryptoKey,
      scalar
    );
    ciphertext = new Uint8Array(ctBuf);
    if (ciphertext.byteLength !== 48) {
      throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Unexpected Direct-PRF AES-256-GCM ciphertext length");
    }
  } finally {
    const clearView = new Uint8Array(sealMem.buffer);
    clearView.fill(0);
    const remOr = orReduceRange(clearView, 0, ABI_CONSTANTS.WASM_MEMORY_BYTES);
    if (remOr !== 0) {
      throw new SigningError(ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED, "Direct-PRF seal Wasm memory clear failed");
    }
  }

  const envelope = Object.freeze({
    ...header,
    saltHex,
    ivHex,
    ciphertextHex: bytesToHex(ciphertext),
    recoveryRoutes: normalizedRoutes,
  });

  const encodedSize = TEXT_ENCODER.encode(JSON.stringify(envelope)).byteLength;
  if (encodedSize > ABI_CONSTANTS.MAX_ENVELOPE_BYTES) {
    throw new SigningError(
      ErrorCode.ERR_PAYLOAD_TOO_LARGE,
      `Serialized Direct-PRF envelope (${encodedSize} B) exceeds 4 KiB cap (${ABI_CONSTANTS.MAX_ENVELOPE_BYTES})`
    );
  }

  retainedSalts.add(saltHex);
  retainedIvs.add(ivHex);
  const envelopeDigest = await computeEnvelopeDigest(envelope, cryptoObj);

  return Object.freeze({
    envelope,
    envelopeDigest,
    prfDerivationReceipt,
    rawPrfTransitedJs: true,
    keyEquivalentDekTransitedJs: true,
    closesWasmSign048: false,
    erasureBoundary: NON_UPGRADABLE_BOUNDARIES.erasure_beyond_observed_memory,
  });
}

export function validateEnvelopeStructure(envelope, expected = {}) {
  if (!envelope || typeof envelope !== "object" || Array.isArray(envelope)) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Envelope must be a plain object");
  }
  const envProto = Object.getPrototypeOf(envelope);
  if (envProto !== Object.prototype && envProto !== null) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Envelope must be a plain object");
  }
  if (typeof envelope.toJSON === "function") {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Envelope rejects custom toJSON property");
  }
  const encodedSize = TEXT_ENCODER.encode(JSON.stringify(canonicalizeJsonValue(envelope))).byteLength;
  if (encodedSize > ABI_CONSTANTS.MAX_ENVELOPE_BYTES) {
    throw new SigningError(
      ErrorCode.ERR_PAYLOAD_TOO_LARGE,
      `Envelope (${encodedSize} B) exceeds 4 KiB cap (${ABI_CONSTANTS.MAX_ENVELOPE_BYTES})`
    );
  }
  const version = envelope.schemaVersion;
  if (
    version !== ENVELOPE_SCHEMA_VERSION_V1 &&
    version !== ENVELOPE_SCHEMA_VERSION_V2 &&
    version !== ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF
  ) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, `Unsupported envelope schemaVersion: ${String(version)}`);
  }
  const allowedKeys =
    version === ENVELOPE_SCHEMA_VERSION_V1
      ? ALLOWED_ENVELOPE_V1_KEYS
      : version === ENVELOPE_SCHEMA_VERSION_V2
        ? ALLOWED_ENVELOPE_V2_KEYS
        : ALLOWED_ENVELOPE_V3_DIRECT_PRF_KEYS;
  for (const key of Object.keys(envelope)) {
    if (!allowedKeys.has(key)) {
      throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, `Unknown envelope field for v${version}: ${key}`);
    }
  }
  validateEnvelopeIdentityFields(envelope);
  assertSecp256k1Algorithm(envelope.algorithm);
  assertEnumValue(WrappingMethod, envelope.wrappingMethod, "wrappingMethod", ErrorCode.ERR_ENVELOPE_MALFORMED);
  validatePublicKeyForAlgorithm(envelope.algorithm, envelope.publicKeyHex);
  if (!Array.isArray(envelope.recoveryRoutes) || envelope.recoveryRoutes.length === 0 || envelope.recoveryRoutes.length > 8) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Envelope recoveryRoutes must be a non-empty array of valid wrapping methods");
  }
  for (const route of envelope.recoveryRoutes) {
    assertEnumValue(WrappingMethod, route, "recoveryRoutes[]", ErrorCode.ERR_ENVELOPE_MALFORMED);
  }

  const salt = hexToBytes(envelope.saltHex, "saltHex");
  const iv = hexToBytes(envelope.ivHex, "ivHex");
  const ciphertext = hexToBytes(envelope.ciphertextHex, "ciphertextHex");
  if (salt.byteLength !== 16 || isAllZero(salt)) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Invalid envelope salt length or all-zero salt");
  }
  if (iv.byteLength !== 12 || isAllZero(iv)) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Invalid envelope IV length or all-zero IV");
  }
  if (ciphertext.byteLength !== 48) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Invalid envelope ciphertext length (expected 32B scalar + 16B tag)");
  }

  let wrapIv = null;
  let wrappedKey = null;
  let envelopeProfile = EnvelopeProfile.LegacyV1;
  if (version === ENVELOPE_SCHEMA_VERSION_V2) {
    envelopeProfile = EnvelopeProfile.WrappedDekV2;
    wrapIv = hexToBytes(envelope.wrapIvHex, "wrapIvHex");
    wrappedKey = hexToBytes(envelope.wrappedKeyHex, "wrappedKeyHex");
    if (wrapIv.byteLength !== 12 || isAllZero(wrapIv) || envelope.wrapIvHex === envelope.ivHex) {
      throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Invalid or collided envelope wrapIv");
    }
    if (wrappedKey.byteLength !== 48) {
      throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Invalid wrapped DEK length (expected 32B key + 16B tag)");
    }
  } else if (version === ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF) {
    if (envelope.envelopeProfile !== EnvelopeProfile.DirectPrfHkdfV1) {
      throw new SigningError(
        ErrorCode.ERR_ENVELOPE_MALFORMED,
        `Direct-PRF v3 envelope requires envelopeProfile='${EnvelopeProfile.DirectPrfHkdfV1}'`
      );
    }
    if (envelope.wrappingMethod !== WrappingMethod.WebAuthnPrfV1) {
      throw new SigningError(
        ErrorCode.ERR_ENVELOPE_MALFORMED,
        `Direct-PRF v3 envelope requires wrappingMethod='${WrappingMethod.WebAuthnPrfV1}'`
      );
    }
    envelopeProfile = EnvelopeProfile.DirectPrfHkdfV1;
    normalizeDirectPrfSlot(envelope.keySlot);
    if (!Object.values(SigningProfile).includes(envelope.signingProfile)) {
      throw new SigningError(ErrorCode.ERR_UNSUPPORTED_PROFILE, `Invalid Direct-PRF signingProfile: ${String(envelope.signingProfile)}`);
    }
    if (ProfileAlgorithm[envelope.signingProfile] !== envelope.algorithm) {
      throw new SigningError(
        ErrorCode.ERR_KEY_MISMATCH,
        `Direct-PRF signingProfile ${envelope.signingProfile} incompatible with algorithm ${envelope.algorithm}`
      );
    }
    if (envelope.curve !== "secp256k1") {
      throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, `Invalid Direct-PRF curve: ${String(envelope.curve)}`);
    }
    const cleanOrigin = validateOrigin(envelope.origin, "Direct-PRF envelope origin");
    const parsedOrigin = new URL(cleanOrigin);
    if (typeof envelope.rpId !== "string" || envelope.rpId !== parsedOrigin.hostname) {
      throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "Direct-PRF envelope rpId/origin hostname mismatch");
    }
    if (
      typeof envelope.credentialIdHex !== "string" ||
      !/^[0-9a-f]{8,256}$/.test(envelope.credentialIdHex) ||
      envelope.credentialIdHex.length % 2 !== 0
    ) {
      throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "Direct-PRF envelope invalid credentialIdHex");
    }
    if (typeof envelope.prfEvalInputSha256Hex !== "string" || !/^[0-9a-f]{64}$/.test(envelope.prfEvalInputSha256Hex)) {
      throw new SigningError(ErrorCode.ERR_WEBAUTHN_PRF_INVALID, "Direct-PRF envelope invalid prfEvalInputSha256Hex");
    }
    validateDirectPrfKdfParams(envelope.kdfParams);
  }

  if (expected.vaultId !== undefined && envelope.vaultId !== expected.vaultId) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_AUTH_FAILED, "Envelope vaultId mismatch");
  }
  if (expected.keyId !== undefined && envelope.keyId !== expected.keyId) {
    throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "Envelope keyId mismatch");
  }
  if (expected.epoch !== undefined && envelope.epoch !== expected.epoch) {
    throw new SigningError(ErrorCode.ERR_EPOCH_MISMATCH, "Envelope epoch mismatch");
  }
  if (expected.algorithm !== undefined && envelope.algorithm !== expected.algorithm) {
    throw new SigningError(
      ErrorCode.ERR_KEY_MISMATCH,
      `Algorithm isolation violation: envelope bound to ${envelope.algorithm}, requested ${expected.algorithm}`
    );
  }
  if (expected.publicKeyHex !== undefined && envelope.publicKeyHex !== expected.publicKeyHex) {
    throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "Envelope publicKeyHex mismatch");
  }
  if (expected.envelopeProfile !== undefined && envelopeProfile !== expected.envelopeProfile) {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
      `Envelope profile mismatch: expected ${String(expected.envelopeProfile)}, got ${envelopeProfile}`
    );
  }
  if (version === ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF) {
    if (expected.keySlot !== undefined) {
      const expectedSlot = normalizeDirectPrfSlot(expected.keySlot);
      if (envelope.keySlot !== expectedSlot) {
        throw new SigningError(ErrorCode.ERR_ENVELOPE_AUTH_FAILED, "Direct-PRF envelope keySlot mismatch");
      }
    }
    if (expected.signingProfile !== undefined && envelope.signingProfile !== expected.signingProfile) {
      throw new SigningError(ErrorCode.ERR_UNSUPPORTED_PROFILE, "Direct-PRF envelope signingProfile mismatch");
    }
    if (expected.curve !== undefined && envelope.curve !== expected.curve) {
      throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "Direct-PRF envelope curve mismatch");
    }
    if (expected.rpId !== undefined && envelope.rpId !== expected.rpId) {
      throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "Direct-PRF envelope rpId mismatch");
    }
    if (expected.origin !== undefined && envelope.origin !== expected.origin) {
      throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "Direct-PRF envelope origin mismatch");
    }
    if (expected.credentialIdHex !== undefined && envelope.credentialIdHex !== expected.credentialIdHex) {
      throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "Direct-PRF envelope credentialId mismatch");
    }
    if (expected.prfEvalInputSha256Hex !== undefined && envelope.prfEvalInputSha256Hex !== expected.prfEvalInputSha256Hex) {
      throw new SigningError(ErrorCode.ERR_WEBAUTHN_PRF_INVALID, "Direct-PRF envelope prfEvalInputSha256Hex mismatch");
    }
  }

  return { schemaVersion: version, envelopeProfile, salt, iv, ciphertext, wrapIv, wrappedKey };
}

// Explicit legacy v1 migration consent & WAL version floor guard (SFC-010, SFC-027).
// MUST be called strictly BEFORE any WebCrypto `subtle.decrypt` call so rejected requests
// produce ZERO legacy decryption invocations.
export function assertExplicitLegacyV1MigrationConsent({
  allowLegacyV1Migration = false,
  consent = null,
  vaultId,
  keyId,
  epoch,
  minEnvelopeVersion = ENVELOPE_SCHEMA_VERSION_V1,
  v1OpenerCutoffEnforced = false,
} = {}) {
  if (v1OpenerCutoffEnforced === true) {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
      "Legacy v1 envelope opener has been permanently retired by cutoff policy"
    );
  }
  if (!Number.isSafeInteger(minEnvelopeVersion) || minEnvelopeVersion < ENVELOPE_SCHEMA_VERSION_V1) {
    throw new SigningError(ErrorCode.ERR_WAL_CORRUPT, `Invalid WAL minEnvelopeVersion: ${String(minEnvelopeVersion)}`);
  }
  // SFC-010: Authenticated WAL minimum version floor takes strict precedence even when consent is present!
  if (minEnvelopeVersion > ENVELOPE_SCHEMA_VERSION_V1) {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
      `Envelope schemaVersion=1 rejected below authenticated WAL floor minEnvelopeVersion=${minEnvelopeVersion} (takes precedence over migration consent)`
    );
  }
  // SFC-027: Default allowLegacyV1Migration=false; ordinary signing cannot enter v1 opener.
  if (allowLegacyV1Migration !== true) {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
      "Legacy v1 envelope migration is disabled by default (allowLegacyV1Migration=false)"
    );
  }
  if (!consent || typeof consent !== "object" || Array.isArray(consent)) {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
      "Explicit legacy v1 migration requires a scoped consent object bound to vaultId, keyId, and epoch"
    );
  }
  if (consent.explicitMigration !== true) {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
      "Legacy v1 migration consent must set explicitMigration=true"
    );
  }
  if (typeof consent.vaultId !== "string" || consent.vaultId !== vaultId) {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
      `Legacy v1 migration consent vaultId mismatch: expected '${String(vaultId)}', got '${String(consent.vaultId)}'`
    );
  }
  if (typeof consent.keyId !== "string" || consent.keyId !== keyId) {
    throw new SigningError(
      ErrorCode.ERR_KEY_MISMATCH,
      `Legacy v1 migration consent keyId mismatch: expected '${String(keyId)}', got '${String(consent.keyId)}'`
    );
  }
  if (!Number.isSafeInteger(consent.epoch) || consent.epoch !== epoch) {
    throw new SigningError(
      ErrorCode.ERR_EPOCH_MISMATCH,
      `Legacy v1 migration consent epoch mismatch: expected ${String(epoch)}, got ${String(consent.epoch)}`
    );
  }
  return true;
}

async function decryptV1EnvelopeDirect({ envelope, wrappingKey, iv, ciphertext, cryptoObj }) {
  const aad = buildEnvelopeCanonicalAad(envelope);
  let plaintextBuf;
  try {
    plaintextBuf = await cryptoObj.subtle.decrypt(
      { name: "AES-GCM", iv, additionalData: aad, tagLength: 128 },
      wrappingKey,
      ciphertext
    );
  } catch {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
      "AES-256-GCM v1 envelope authentication failed (wrong wrapping key, tampered AAD, or corrupted tag)"
    );
  }
  const secretScalar = new Uint8Array(plaintextBuf);
  if (secretScalar.byteLength !== 32 || isAllZero(secretScalar)) {
    zeroAndVerifyBuffer(secretScalar, "rejected_v1_envelope_plaintext");
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Decrypted v1 envelope scalar is invalid or zero");
  }
  return secretScalar;
}

// Authenticated v0.3.1 (schemaVersion=1) -> v0.3.2 (schemaVersion=2) envelope migration (`R2-B01`, `SFC-010`, `SFC-027`).
// Checks authenticated WAL version floor, cutoff policy, and optional explicit consent STRICTLY
// BEFORE any WebCrypto `subtle.decrypt` call, then re-seals into schemaVersion=2 with fresh IVs
// and immediately zeros + OR-verifies the transient v1 scalar.
export async function migrateSecp256k1EnvelopeV1ToV2({
  envelope,
  wrappingKey,
  expected = {},
  retainedIvs = null,
  retainedSalts = null,
  newWrappingKey = null,
  newSalt = null,
  minEnvelopeVersion = ENVELOPE_SCHEMA_VERSION_V1,
  v1OpenerCutoffEnforced = false,
  requireExplicitConsent = true,
  allowLegacyV1Migration = false,
  legacyMigrationConsent = null,
  cryptoObj = globalThis.crypto,
}) {
  const parsed = validateEnvelopeStructure(envelope, expected);
  if (parsed.schemaVersion !== ENVELOPE_SCHEMA_VERSION_V1) {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_MALFORMED,
      `migrateSecp256k1EnvelopeV1ToV2 requires schemaVersion=1, got ${parsed.schemaVersion}`
    );
  }
  if (requireExplicitConsent !== true) {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
      "Legacy v1 migration forbids disabling requireExplicitConsent"
    );
  }
  // SFC-010 / SFC-027: Unconditionally check cutoff, authenticated floor, and explicit scoped consent BEFORE subtle.decrypt!
  assertExplicitLegacyV1MigrationConsent({
    allowLegacyV1Migration,
    consent: legacyMigrationConsent,
    vaultId: expected.vaultId ?? envelope.vaultId,
    keyId: expected.keyId ?? envelope.keyId,
    epoch: expected.epoch ?? envelope.epoch,
    minEnvelopeVersion,
    v1OpenerCutoffEnforced,
  });
  if (!wrappingKey || wrappingKey.extractable !== false) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_AUTH_FAILED, "Migration requires a non-extractable AES-GCM CryptoKey");
  }

  const targetWrappingKey = newWrappingKey ?? wrappingKey;
  if (!targetWrappingKey || targetWrappingKey.extractable !== false) {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_MALFORMED,
      "Migration target wrappingKey must be a non-extractable AES-GCM CryptoKey"
    );
  }

  let targetSaltBytes = parsed.salt;
  let targetSaltHex = envelope.saltHex;
  let recordSaltInRetained = false;
  if (newWrappingKey !== null) {
    if (!(retainedSalts instanceof Set)) {
      throw new SigningError(
        ErrorCode.ERR_INVALID_REQUEST,
        "Migration with newWrappingKey requires retainedSalts Set for collision prevention"
      );
    }
    if (newSalt === null) {
      throw new SigningError(
        ErrorCode.ERR_INVALID_REQUEST,
        "Migration with newWrappingKey requires explicit non-colliding newSalt"
      );
    }
    targetSaltBytes = toUint8Array(newSalt, "newSalt");
    if (targetSaltBytes.byteLength !== 16 || isAllZero(targetSaltBytes)) {
      throw new SigningError(ErrorCode.ERR_ENTROPY_INVALID, "Migration newSalt must be 16 non-zero bytes");
    }
    targetSaltHex = bytesToHex(targetSaltBytes);
    if (targetSaltHex === envelope.saltHex || retainedSalts.has(targetSaltHex)) {
      throw new SigningError(ErrorCode.ERR_ENTROPY_INVALID, "Migration newSalt collides with retained or prior v1 salt");
    }
    recordSaltInRetained = true;
  }

  const effectiveRetainedIvs = retainedIvs instanceof Set ? retainedIvs : new Set();
  effectiveRetainedIvs.add(envelope.ivHex);

  const scalar = await decryptV1EnvelopeDirect({
    envelope,
    wrappingKey,
    iv: parsed.iv,
    ciphertext: parsed.ciphertext,
    cryptoObj,
  });
  let migratedEnvelope;
  let migrationWipeReceipt;
  try {
    migratedEnvelope = await sealSecp256k1EnvelopeV2Internal({
      secretScalar32: scalar,
      wrappingKey: targetWrappingKey,
      wrappingMethod: envelope.wrappingMethod,
      vaultId: envelope.vaultId,
      keyId: envelope.keyId,
      epoch: envelope.epoch,
      algorithm: envelope.algorithm,
      kdfParams: envelope.kdfParams ?? null,
      publicKeyHex: envelope.publicKeyHex,
      saltBytes: targetSaltBytes,
      saltHex: targetSaltHex,
      retainedSalts,
      retainedIvs: effectiveRetainedIvs,
      recoveryRoutes: envelope.recoveryRoutes,
      recordSaltInRetained,
      cryptoObj,
    });
  } finally {
    migrationWipeReceipt = zeroAndVerifyBuffer(scalar, "v1_migration_scalar_ephemeral");
  }

  const migratedEnvelopeDigest = await computeEnvelopeDigest(migratedEnvelope, cryptoObj);
  return Object.freeze({
    envelope: migratedEnvelope,
    envelopeDigest: migratedEnvelopeDigest,
    migratedFromVersion: ENVELOPE_SCHEMA_VERSION_V1,
    migratedToVersion: ENVELOPE_SCHEMA_VERSION_V2,
    migrationWipeReceipt,
  });
}

const ALLOWED_UNWRAP_FOR_WASM_KEYS = new Set([
  "envelope",
  "wrappingKey",
  "wasmMemoryView",
  "wasmKeyOffset",
  "wasmIvOffset",
  "wasmCtOffset",
  "wasmAadOffset",
  "expected",
  "cryptoObj",
]);

// Production in-WASM wrapped-DEK unwrap helper (`R1-14`, `R2-B01`, `SFC-029`):
// Awaits WebCrypto KEK decryption inside this function, then in ONE synchronous turn
// (ZERO await, ZERO microtask, ZERO callback, ZERO buffer cloning) copies the 32-byte
// DEK + IV + ciphertext + AAD into fixed Wasm linear memory inside `try` and zeroes +
// volatile OR-readbacks the JS DEK buffer inside `finally` (including on copy failure).
// NEVER returns the live DEK buffer to the caller; returns only route & cleanup metadata.
// Honest disclosure: the transient 32-byte DEK transits JS and remains tracked under
// permanent non-upgradable erasure boundary `WasmSign048` (`closesWasmSign048=false`).
export async function unwrapEnvelopeForWasm(options = {}) {
  if (!options || typeof options !== "object" || Array.isArray(options)) {
    throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, "unwrapEnvelopeForWasm requires an options object");
  }
  for (const key of Object.keys(options)) {
    if (!ALLOWED_UNWRAP_FOR_WASM_KEYS.has(key)) {
      throw new SigningError(
        ErrorCode.ERR_INVALID_REQUEST,
        `Unsupported option in unwrapEnvelopeForWasm: ${key}`
      );
    }
  }
  const {
    envelope,
    wrappingKey,
    wasmMemoryView,
    wasmKeyOffset = ABI_CONSTANTS.ENVELOPE_KEY_PTR,
    wasmIvOffset = ABI_CONSTANTS.ENVELOPE_IV_PTR,
    wasmCtOffset = ABI_CONSTANTS.ENVELOPE_CT_PTR,
    wasmAadOffset = ABI_CONSTANTS.ENVELOPE_AAD_PTR,
    expected = {},
    cryptoObj = globalThis.crypto,
  } = options;

  const parsed = validateEnvelopeStructure(envelope, expected);
  if (parsed.schemaVersion !== ENVELOPE_SCHEMA_VERSION_V2) {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_MALFORMED,
      `unwrapEnvelopeForWasm requires schemaVersion=${ENVELOPE_SCHEMA_VERSION_V2}; got ${parsed.schemaVersion}`
    );
  }
  if (!(wasmMemoryView instanceof Uint8Array)) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MEMORY_INVARIANT,
      "unwrapEnvelopeForWasm requires a Uint8Array wasmMemoryView into fixed Wasm linear memory"
    );
  }
  if (typeof SharedArrayBuffer !== "undefined" && wasmMemoryView.buffer instanceof SharedArrayBuffer) {
    throw new SigningError(ErrorCode.ERR_WASM_MEMORY_INVARIANT, "SharedArrayBuffer forbidden for unwrapEnvelopeForWasm");
  }
  const { iv, ciphertext, wrapIv, wrappedKey } = parsed;
  if (!wrappingKey || wrappingKey.extractable !== false) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_AUTH_FAILED, "Unwrap requires a non-extractable AES-GCM CryptoKey");
  }
  const aad = buildEnvelopeCanonicalAad(envelope);
  if (aad.byteLength > ABI_CONSTANTS.ENVELOPE_AAD_MAX) {
    throw new SigningError(
      ErrorCode.ERR_PAYLOAD_TOO_LARGE,
      `Envelope canonical AAD (${aad.byteLength} B) exceeds WASM ABI cap (${ABI_CONSTANTS.ENVELOPE_AAD_MAX})`
    );
  }
  if (
    !Number.isSafeInteger(wasmKeyOffset) || wasmKeyOffset < 0 || wasmKeyOffset + 32 > wasmMemoryView.byteLength ||
    !Number.isSafeInteger(wasmIvOffset) || wasmIvOffset < 0 || wasmIvOffset + 12 > wasmMemoryView.byteLength ||
    !Number.isSafeInteger(wasmCtOffset) || wasmCtOffset < 0 || wasmCtOffset + 48 > wasmMemoryView.byteLength ||
    !Number.isSafeInteger(wasmAadOffset) || wasmAadOffset < 0 || wasmAadOffset + aad.byteLength > wasmMemoryView.byteLength
  ) {
    throw new SigningError(ErrorCode.ERR_WASM_MEMORY_INVARIANT, "unwrapEnvelopeForWasm linear memory target bounds invalid");
  }
  const wrapAad = buildEnvelopeDekWrapAad(aad, iv, ciphertext);
  let dekBuf;
  try {
    dekBuf = await cryptoObj.subtle.decrypt(
      { name: "AES-GCM", iv: wrapIv, additionalData: wrapAad, tagLength: 128 },
      wrappingKey,
      wrappedKey
    );
  } catch {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
      "AES-256-GCM envelope KEK authentication failed (wrong wrapping key, tampered AAD, or corrupted tag)"
    );
  }

  // SFC-029 synchronous copy-and-wipe critical section: ZERO await, ZERO microtask, ZERO callbacks.
  const dek = new Uint8Array(dekBuf);
  let dekWipeReceipt = null;
  let copyErr = null;
  try {
    if (dek.byteLength !== 32 || isAllZero(dek)) {
      throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Unwrapped envelope DEK is invalid or zero");
    }
    wasmMemoryView.set(dek, wasmKeyOffset);
    wasmMemoryView.set(iv, wasmIvOffset);
    wasmMemoryView.set(ciphertext, wasmCtOffset);
    wasmMemoryView.set(aad, wasmAadOffset);
  } catch (err) {
    copyErr = err;
    try {
      wasmMemoryView.fill(0, wasmKeyOffset, wasmKeyOffset + 32);
    } catch {
      // Best-effort linear memory scrub; JS DEK wipe below is mandatory.
    }
  } finally {
    dek.fill(0);
    dekWipeReceipt = zeroAndVerifyBuffer(dek, "envelope_dek_bridge");
  }

  if (copyErr) {
    if (!dekWipeReceipt || dekWipeReceipt.orReduction !== 0 || dekWipeReceipt.cleared !== true) {
      throw new SigningError(
        ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
        "Envelope DEK bridge wipe failed after linear-memory copy error",
        { details: { dekWipeReceipt, cause: String(copyErr?.message ?? copyErr) } }
      );
    }
    throw copyErr;
  }

  if (!dekWipeReceipt || dekWipeReceipt.orReduction !== 0 || dekWipeReceipt.cleared !== true) {
    throw new SigningError(
      ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
      "Envelope DEK bridge zeroization check failed before in-Wasm unwrap",
      { details: { dekWipeReceipt } }
    );
  }

  return Object.freeze({
    route: EnvelopeProfile.WrappedDekV2,
    schemaVersion: ENVELOPE_SCHEMA_VERSION_V2,
    wrappingMethod: envelope.wrappingMethod,
    aadLen: aad.byteLength,
    dekWipeReceipt,
    synchronousBridgeWipe: true,
    rawPrfTransitedJs: envelope.wrappingMethod === WrappingMethod.WebAuthnPrfV1,
    derivedDekHeldInJs: true,
    keyEquivalentDekTransitedJs: true,
    scalarPlaintextHeldInJs: false,
    closesWasmSign048: false,
    narrowsWasmSign048: false,
    erasureBoundary: NON_UPGRADABLE_BOUNDARIES.erasure_beyond_observed_memory,
    dekResidualBoundary: "WasmSign048ErasureBoundary",
  });
}

// Production in-WASM Direct-PRF unwrap helper (`SFC-008`, `SFC-009`, `SFC-029`):
// Verifies v3 Direct-PRF envelope bindings, verified WebAuthn assertion (origin/RP/credential/UP/UV),
// and stable PRF eval input, then derives the 32-byte DEK strictly inside fixed Wasm linear memory
// via HKDF-SHA256 while synchronously zero-verifying the raw JS PRF bridge in `finally`.
// NEVER returns raw PRF or derived DEK; explicitly reports `rawPrfTransitedJs=true`,
// `derivedDekHeldInJs=false`, `keyEquivalentDekTransitedJs=true`, `scalarPlaintextHeldInJs=false`,
// and `closesWasmSign048=false`.
export async function unwrapDirectPrfEnvelopeForWasm({
  envelope,
  prfOutput,
  verifiedAssertion = null,
  prfEvalInput = null,
  wasmMemory,
  wasmMemoryView,
  expected = {},
  cryptoObj = globalThis.crypto,
}) {
  const parsed = validateEnvelopeStructure(envelope, {
    ...expected,
    envelopeProfile: EnvelopeProfile.DirectPrfHkdfV1,
  });
  if (parsed.schemaVersion !== ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF) {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_MALFORMED,
      `unwrapDirectPrfEnvelopeForWasm requires schemaVersion=${ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF}, got ${parsed.schemaVersion}`
    );
  }
  if (!(wasmMemory instanceof WebAssembly.Memory) || !(wasmMemoryView instanceof Uint8Array)) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MEMORY_INVARIANT,
      "unwrapDirectPrfEnvelopeForWasm requires fixed wasmMemory and wasmMemoryView"
    );
  }
  if (wasmMemoryView.buffer !== wasmMemory.buffer || wasmMemoryView.byteLength !== ABI_CONSTANTS.WASM_MEMORY_BYTES) {
    throw new SigningError(ErrorCode.ERR_WASM_MEMORY_INVARIANT, "Direct-PRF wasmMemoryView/memory mismatch");
  }
  if (verifiedAssertion !== null) {
    if (
      !verifiedAssertion ||
      typeof verifiedAssertion !== "object" ||
      verifiedAssertion.verified !== true ||
      verifiedAssertion.userPresent !== true ||
      verifiedAssertion.userVerified !== true
    ) {
      throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "Direct-PRF unwrap requires verified WebAuthn UP+UV assertion");
    }
    if (verifiedAssertion.authenticatorKind === "physical" && verifiedAssertion.signatureVerified !== true) {
      throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "Physical WebAuthn Direct-PRF unwrap requires signatureVerified=true");
    }
    if (verifiedAssertion.rpId !== envelope.rpId) {
      throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "WebAuthn assertion rpId does not match Direct-PRF envelope");
    }
    if (verifiedAssertion.origin !== envelope.origin) {
      throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "WebAuthn assertion origin does not match Direct-PRF envelope");
    }
    if (verifiedAssertion.credentialIdHex !== envelope.credentialIdHex) {
      throw new SigningError(ErrorCode.ERR_WEBAUTHN_FAILED, "WebAuthn assertion credentialId does not match Direct-PRF envelope");
    }
  }

  // Verify stable PRF evaluation input matches envelope commitment before touching raw PRF.
  const expectedStableEvalInput = await buildStablePrfEvalInput({
    credentialId: hexToBytes(envelope.credentialIdHex, "envelope.credentialIdHex"),
    keySlot: envelope.keySlot,
    cryptoObj,
  });
  const expectedStableEvalSha = bytesToHex(await sha256(expectedStableEvalInput, cryptoObj));
  if (expectedStableEvalSha !== envelope.prfEvalInputSha256Hex) {
    throw new SigningError(
      ErrorCode.ERR_WEBAUTHN_PRF_INVALID,
      "Direct-PRF envelope prfEvalInputSha256Hex does not match canonical stable PRF input for (credentialId, keySlot)"
    );
  }
  if (prfEvalInput !== null) {
    const providedEvalSha = bytesToHex(await sha256(toUint8Array(prfEvalInput, "prfEvalInput"), cryptoObj));
    if (providedEvalSha !== envelope.prfEvalInputSha256Hex) {
      throw new SigningError(ErrorCode.ERR_WEBAUTHN_PRF_INVALID, "Provided prfEvalInput digest does not match envelope");
    }
  }

  const aad = buildEnvelopeCanonicalAad(envelope);
  if (aad.byteLength > ABI_CONSTANTS.ENVELOPE_AAD_MAX) {
    throw new SigningError(
      ErrorCode.ERR_PAYLOAD_TOO_LARGE,
      `Direct-PRF canonical AAD (${aad.byteLength} B) exceeds WASM ABI cap (${ABI_CONSTANTS.ENVELOPE_AAD_MAX})`
    );
  }
  const hkdfInfo = buildDirectPrfHkdfInfo({
    vaultId: envelope.vaultId,
    keyId: envelope.keyId,
    epoch: envelope.epoch,
    keySlot: envelope.keySlot,
    signingProfile: envelope.signingProfile,
    curve: envelope.curve,
    algorithm: envelope.algorithm,
    rpId: envelope.rpId,
    origin: envelope.origin,
    credentialIdHex: envelope.credentialIdHex,
    prfEvalInputSha256Hex: envelope.prfEvalInputSha256Hex,
    envelopeProfile: envelope.envelopeProfile,
  });

  const deriveRes = await deriveDirectPrfDekInWasm({
    prfOutput,
    salt: parsed.salt,
    infoBytes: hkdfInfo,
    wasmMemory,
    outPtr: ABI_CONSTANTS.ENVELOPE_KEY_PTR,
    cryptoObj,
  });

  wasmMemoryView.set(parsed.iv, ABI_CONSTANTS.ENVELOPE_IV_PTR);
  wasmMemoryView.set(parsed.ciphertext, ABI_CONSTANTS.ENVELOPE_CT_PTR);
  wasmMemoryView.set(aad, ABI_CONSTANTS.ENVELOPE_AAD_PTR);

  return Object.freeze({
    route: EnvelopeProfile.DirectPrfHkdfV1,
    schemaVersion: ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF,
    wrappingMethod: WrappingMethod.WebAuthnPrfV1,
    aadLen: aad.byteLength,
    prfWipeReceipt: deriveRes.prfWipeReceipt,
    hkdfWasmSha256: deriveRes.hkdfWasmSha256,
    hkdfArenaScratchOr: deriveRes.hkdfArenaScratchOr,
    ownershipInventory: deriveRes.ownershipInventory,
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
  });
}

function stripJsComments(source) {
  return source
    .replace(/\/\*[\s\S]*?\*\//g, "")
    .replace(/(^|[^:\\])\/\/.*$/gm, "$1");
}

// Static + runtime wipe-before-return gate for SFC-029 negative controls:
// Rejects any unwrap function that inserts an `await`/microtask/clone between DEK
// receipt and verified `finally` wipe, omits `.fill(0)` + `zeroAndVerifyBuffer`,
// or returns a live DEK / ArrayBuffer / TypedArray to its caller.
export function auditSynchronousDekBridgeGate(unwrapFn, unwrapReturnValue = undefined) {
  if (typeof unwrapFn !== "function") {
    throw new SigningError(ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED, "auditSynchronousDekBridgeGate requires a function");
  }
  const cleaned = stripJsComments(Function.prototype.toString.call(unwrapFn));
  const dekReceiptIdx = cleaned.indexOf("new Uint8Array(dekBuf)");
  if (dekReceiptIdx === -1) {
    throw new SigningError(
      ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
      "SFC-029 gate violation: unwrap function missing synchronous Uint8Array(dekBuf) bridge"
    );
  }
  const afterReceipt = cleaned.slice(dekReceiptIdx);
  const finallyIdx = afterReceipt.indexOf("finally");
  if (finallyIdx === -1) {
    throw new SigningError(
      ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
      "SFC-029 gate violation: unwrap function missing mandatory try/finally wipe block"
    );
  }
  const openBrace = afterReceipt.indexOf("{", finallyIdx);
  if (openBrace === -1) {
    throw new SigningError(ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED, "SFC-029 gate violation: malformed finally block");
  }
  let depth = 0;
  let closeBrace = -1;
  for (let i = openBrace; i < afterReceipt.length; i += 1) {
    if (afterReceipt[i] === "{") depth += 1;
    else if (afterReceipt[i] === "}") {
      depth -= 1;
      if (depth === 0) {
        closeBrace = i;
        break;
      }
    }
  }
  if (closeBrace === -1) {
    throw new SigningError(ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED, "SFC-029 gate violation: unclosed finally block");
  }
  const criticalSection = afterReceipt.slice(0, closeBrace + 1);
  const finallyBody = afterReceipt.slice(openBrace, closeBrace + 1);

  const forbiddenAsyncPatterns = [
    /\bawait\b/,
    /\bqueueMicrotask\b/,
    /\bsetTimeout\b/,
    /\bPromise\b/,
    /\bstructuredClone\b/,
    /\.slice\s*\(/,
  ];
  for (const pat of forbiddenAsyncPatterns) {
    if (pat.test(criticalSection)) {
      throw new SigningError(
        ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
        `SFC-029 gate violation: forbidden async/clone construct (${pat}) found between DEK receipt and verified finally wipe`
      );
    }
  }
  if (!/\.fill\s*\(\s*0\s*\)/.test(finallyBody) || !/\bzeroAndVerifyBuffer\s*\(/.test(finallyBody)) {
    throw new SigningError(
      ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
      "SFC-029 gate violation: finally block must execute both .fill(0) and zeroAndVerifyBuffer()"
    );
  }

  const afterFinally = afterReceipt.slice(closeBrace + 1);
  if (/\breturn\b[^;]*\b(dek|dekBuf)\b/.test(afterFinally) || /\breturn\b[^;]*\b(dek|dekBuf)\b/.test(criticalSection)) {
    throw new SigningError(
      ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
      "SFC-029 gate violation: unwrap function attempts to return live DEK buffer"
    );
  }

  if (unwrapReturnValue !== undefined) {
    if (!unwrapReturnValue || typeof unwrapReturnValue !== "object") {
      throw new SigningError(ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED, "SFC-029 gate violation: invalid unwrap metadata return");
    }
    if (
      Object.prototype.hasOwnProperty.call(unwrapReturnValue, "dek") ||
      Object.prototype.hasOwnProperty.call(unwrapReturnValue, "dekBuf") ||
      Object.prototype.hasOwnProperty.call(unwrapReturnValue, "prfOutput")
    ) {
      throw new SigningError(
        ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
        "SFC-029 gate violation: unwrap return value exposes raw DEK or PRF buffer property"
      );
    }
    for (const [k, v] of Object.entries(unwrapReturnValue)) {
      if (v instanceof ArrayBuffer || ArrayBuffer.isView(v)) {
        throw new SigningError(
          ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
          `SFC-029 gate violation: unwrap return field '${k}' exposes binary buffer view`
        );
      }
    }
    if (
      unwrapReturnValue.synchronousBridgeWipe !== true ||
      unwrapReturnValue.dekWipeReceipt?.cleared !== true ||
      unwrapReturnValue.dekWipeReceipt?.orReduction !== 0 ||
      unwrapReturnValue.closesWasmSign048 !== false
    ) {
      throw new SigningError(
        ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
        "SFC-029 gate violation: unwrap return missing verified synchronous wipe metadata or WasmSign048 disclosure"
      );
    }
  }
  return true;
}

// Private non-exported offline recovery helper for v2 wrapped-DEK envelopes (used solely by `openSecp256k1Envelope`).
async function decryptV2DekForOfflineRecovery({ envelope, parsed, wrappingKey, cryptoObj }) {
  const aad = buildEnvelopeCanonicalAad(envelope);
  const wrapAad = buildEnvelopeDekWrapAad(aad, parsed.iv, parsed.ciphertext);
  let dekBuf;
  try {
    dekBuf = await cryptoObj.subtle.decrypt(
      { name: "AES-GCM", iv: parsed.wrapIv, additionalData: wrapAad, tagLength: 128 },
      wrappingKey,
      parsed.wrappedKey
    );
  } catch {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
      "AES-256-GCM envelope KEK authentication failed (wrong wrapping key, tampered AAD, or corrupted tag)"
    );
  }
  const dek = new Uint8Array(dekBuf);
  if (dek.byteLength !== 32 || isAllZero(dek)) {
    zeroAndVerifyBuffer(dek, "rejected_offline_envelope_dek");
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Unwrapped envelope DEK is invalid or zero");
  }
  return { dek, iv: parsed.iv, ciphertext: parsed.ciphertext, aad };
}

// Offline/recovery envelope opener for unit tests and recovery verification.
// Supports v1 (when allowed), v2 wrapped-DEK, and v3 Direct-PRF envelopes.
// Production signing in `signing_core.mjs` MUST NEVER call this helper; it uses
// `unwrapEnvelopeForWasm` / `unwrapDirectPrfEnvelopeForWasm` + in-WASM `ws_unwrap_secp256k1_envelope`.
export async function openSecp256k1Envelope({
  envelope,
  wrappingKey = null,
  prfOutput = null,
  expected = {},
  minEnvelopeVersion = ENVELOPE_SCHEMA_VERSION_V1,
  v1OpenerCutoffEnforced = false,
  allowLegacyV1Migration = false,
  legacyMigrationConsent = null,
  cryptoObj = globalThis.crypto,
}) {
  const parsed = validateEnvelopeStructure(envelope, expected);
  if (!Number.isSafeInteger(minEnvelopeVersion) || minEnvelopeVersion < ENVELOPE_SCHEMA_VERSION_V1) {
    throw new SigningError(
      ErrorCode.ERR_WAL_CORRUPT,
      `Invalid minEnvelopeVersion: ${String(minEnvelopeVersion)}`
    );
  }
  if (parsed.schemaVersion < minEnvelopeVersion) {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
      `Envelope schemaVersion=${parsed.schemaVersion} rejected below authenticated floor minEnvelopeVersion=${minEnvelopeVersion}`
    );
  }
  if (parsed.schemaVersion === ENVELOPE_SCHEMA_VERSION_V1) {
    assertExplicitLegacyV1MigrationConsent({
      allowLegacyV1Migration,
      consent: legacyMigrationConsent,
      vaultId: expected.vaultId ?? envelope.vaultId,
      keyId: expected.keyId ?? envelope.keyId,
      epoch: expected.epoch ?? envelope.epoch,
      minEnvelopeVersion,
      v1OpenerCutoffEnforced,
    });
    if (!wrappingKey || wrappingKey.extractable !== false) {
      throw new SigningError(ErrorCode.ERR_ENVELOPE_AUTH_FAILED, "Unwrap requires a non-extractable AES-GCM CryptoKey");
    }
    return decryptV1EnvelopeDirect({
      envelope,
      wrappingKey,
      iv: parsed.iv,
      ciphertext: parsed.ciphertext,
      cryptoObj,
    });
  }
  if (parsed.schemaVersion === ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF) {
    if (!(prfOutput instanceof Uint8Array)) {
      throw new SigningError(ErrorCode.ERR_WEBAUTHN_PRF_INVALID, "Direct-PRF v3 offline open requires 32-byte prfOutput");
    }
    const aad = buildEnvelopeCanonicalAad(envelope);
    const hkdfInfo = buildDirectPrfHkdfInfo({
      vaultId: envelope.vaultId,
      keyId: envelope.keyId,
      epoch: envelope.epoch,
      keySlot: envelope.keySlot,
      signingProfile: envelope.signingProfile,
      curve: envelope.curve,
      algorithm: envelope.algorithm,
      rpId: envelope.rpId,
      origin: envelope.origin,
      credentialIdHex: envelope.credentialIdHex,
      prfEvalInputSha256Hex: envelope.prfEvalInputSha256Hex,
      envelopeProfile: envelope.envelopeProfile,
    });
    const openMem = new WebAssembly.Memory({
      initial: ABI_CONSTANTS.WASM_MEMORY_PAGES,
      maximum: ABI_CONSTANTS.WASM_MEMORY_PAGES,
      shared: false,
    });
    let plaintextBuf;
    try {
      await deriveDirectPrfDekInWasm({
        prfOutput,
        salt: parsed.salt,
        infoBytes: hkdfInfo,
        wasmMemory: openMem,
        outPtr: HKDF_WASM_ABI.OUT_DEK_PTR,
        cryptoObj,
      });
      const memView = new Uint8Array(openMem.buffer);
      const dekSlice = memView.subarray(HKDF_WASM_ABI.OUT_DEK_PTR, HKDF_WASM_ABI.OUT_DEK_PTR + 32);
      const dekKey = await cryptoObj.subtle.importKey(
        "raw",
        dekSlice,
        { name: "AES-GCM", length: 256 },
        false,
        ["decrypt"]
      );
      plaintextBuf = await cryptoObj.subtle.decrypt(
        { name: "AES-GCM", iv: parsed.iv, additionalData: aad, tagLength: 128 },
        dekKey,
        parsed.ciphertext
      );
    } catch (err) {
      if (err instanceof SigningError) throw err;
      throw new SigningError(
        ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
        "Direct-PRF AES-256-GCM envelope authentication failed"
      );
    } finally {
      new Uint8Array(openMem.buffer).fill(0);
    }
    const secretScalar = new Uint8Array(plaintextBuf);
    if (secretScalar.byteLength !== 32 || isAllZero(secretScalar)) {
      zeroAndVerifyBuffer(secretScalar, "rejected_direct_prf_plaintext");
      throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Decrypted Direct-PRF scalar is invalid or zero");
    }
    return secretScalar;
  }

  if (!wrappingKey || wrappingKey.extractable !== false) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_AUTH_FAILED, "Unwrap requires a non-extractable AES-GCM CryptoKey");
  }
  const { dek, iv, ciphertext, aad } = await decryptV2DekForOfflineRecovery({
    envelope,
    parsed,
    wrappingKey,
    cryptoObj,
  });
  let plaintextBuf;
  try {
    const dekKey = await cryptoObj.subtle.importKey(
      "raw",
      dek,
      { name: "AES-GCM", length: 256 },
      false,
      ["decrypt"]
    );
    plaintextBuf = await cryptoObj.subtle.decrypt(
      { name: "AES-GCM", iv, additionalData: aad, tagLength: 128 },
      dekKey,
      ciphertext
    );
  } catch {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
      "AES-256-GCM envelope authentication failed (wrong wrapping key, tampered AAD, or corrupted tag)"
    );
  } finally {
    zeroAndVerifyBuffer(dek, "open_envelope_dek_ephemeral");
  }
  const secretScalar = new Uint8Array(plaintextBuf);
  if (secretScalar.byteLength !== 32 || isAllZero(secretScalar)) {
    zeroAndVerifyBuffer(secretScalar, "rejected_envelope_plaintext");
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Decrypted envelope scalar is invalid or zero");
  }
  return secretScalar;
}
