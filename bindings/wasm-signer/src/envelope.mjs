// secp256k1 Authenticated AES-256-GCM Key Envelopes (WASM-SIGN-006, 008, 009).
// Enforces <= 4 KiB envelope size, 128-bit AES-GCM tag, fresh random 128-bit salt + 96-bit IV,
// collision checks against retained metadata, canonical AAD binding, separate ECDSA vs BIP-340
// enrollments, and explicit passphrase recovery opt-in (PBKDF2-SHA256 600,000 + Argon2id 64MiB/3/4).

import {
  ABI_CONSTANTS,
  ENVELOPE_SCHEMA_VERSION,
  ENVELOPE_SCHEMA_VERSION_V1,
  ENVELOPE_SCHEMA_VERSION_V2,
  ErrorCode,
  KeyAlgorithm,
  SigningError,
  WrappingMethod,
  assertEnumValue,
  bytesToHex,
  hexToBytes,
  isAllZero,
  toUint8Array,
  zeroAndVerifyBuffer,
} from "./types.mjs";
import { PINNED_ARGON2ID_PARAMS, deriveArgon2idKey, validateArgon2idParams } from "./argon2id.mjs";

const TEXT_ENCODER = new TextEncoder();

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
  const alg = assertSecp256k1Algorithm(header.algorithm);
  const method = assertEnumValue(WrappingMethod, header.wrappingMethod, "wrappingMethod", ErrorCode.ERR_ENVELOPE_MALFORMED);
  const pubHex = validatePublicKeyForAlgorithm(alg, header.publicKeyHex);
  if (
    header.schemaVersion !== ENVELOPE_SCHEMA_VERSION_V1 &&
    header.schemaVersion !== ENVELOPE_SCHEMA_VERSION_V2
  ) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, `Unsupported envelope schemaVersion: ${String(header.schemaVersion)}`);
  }
  if (typeof header.vaultId !== "string" || header.vaultId.length === 0 || header.vaultId.length > 128) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Invalid vaultId");
  }
  if (typeof header.keyId !== "string" || header.keyId.length === 0 || header.keyId.length > 128) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Invalid keyId");
  }
  if (!Number.isSafeInteger(header.epoch) || header.epoch < 1) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Invalid envelope epoch");
  }
  const rawRoutes = Array.isArray(header.recoveryRoutes) ? header.recoveryRoutes : [method];
  if (rawRoutes.length === 0 || rawRoutes.length > 8) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Envelope recoveryRoutes must contain 1..8 valid wrapping methods");
  }
  const normalizedRoutes = rawRoutes.map((route) =>
    assertEnumValue(WrappingMethod, route, "recoveryRoutes[]", ErrorCode.ERR_ENVELOPE_MALFORMED)
  );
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

export function validateEnvelopeStructure(envelope, expected = {}) {
  if (!envelope || typeof envelope !== "object" || Array.isArray(envelope)) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Envelope must be a plain object");
  }
  const encodedSize = TEXT_ENCODER.encode(JSON.stringify(envelope)).byteLength;
  if (encodedSize > ABI_CONSTANTS.MAX_ENVELOPE_BYTES) {
    throw new SigningError(
      ErrorCode.ERR_PAYLOAD_TOO_LARGE,
      `Envelope (${encodedSize} B) exceeds 4 KiB cap (${ABI_CONSTANTS.MAX_ENVELOPE_BYTES})`
    );
  }
  const version = envelope.schemaVersion;
  if (version !== ENVELOPE_SCHEMA_VERSION_V1 && version !== ENVELOPE_SCHEMA_VERSION_V2) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, `Unsupported envelope schemaVersion: ${String(version)}`);
  }
  const allowedKeys = version === ENVELOPE_SCHEMA_VERSION_V1 ? ALLOWED_ENVELOPE_V1_KEYS : ALLOWED_ENVELOPE_V2_KEYS;
  for (const key of Object.keys(envelope)) {
    if (!allowedKeys.has(key)) {
      throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, `Unknown envelope field for v${version}: ${key}`);
    }
  }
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
  if (version === ENVELOPE_SCHEMA_VERSION_V2) {
    wrapIv = hexToBytes(envelope.wrapIvHex, "wrapIvHex");
    wrappedKey = hexToBytes(envelope.wrappedKeyHex, "wrappedKeyHex");
    if (wrapIv.byteLength !== 12 || isAllZero(wrapIv) || envelope.wrapIvHex === envelope.ivHex) {
      throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Invalid or collided envelope wrapIv");
    }
    if (wrappedKey.byteLength !== 48) {
      throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Invalid wrapped DEK length (expected 32B key + 16B tag)");
    }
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

  return { schemaVersion: version, salt, iv, ciphertext, wrapIv, wrappedKey };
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

// Authenticated v0.3.1 (schemaVersion=1) -> v0.3.2 (schemaVersion=2) envelope migration (`R2-B01`).
// Verifies all vaultId/keyId/epoch/algorithm/publicKey bindings and authenticates the v1 GCM tag
// under `wrappingKey` before re-sealing into schemaVersion=2 with fresh non-colliding IVs,
// preserving saltHex (unless caller supplies a fresh `newWrappingKey` + `newSalt`) and wiping the
// transient v1 scalar immediately with OR-readback verification.
export async function migrateSecp256k1EnvelopeV1ToV2({
  envelope,
  wrappingKey,
  expected = {},
  retainedIvs = null,
  retainedSalts = null,
  newWrappingKey = null,
  newSalt = null,
  cryptoObj = globalThis.crypto,
}) {
  const parsed = validateEnvelopeStructure(envelope, expected);
  if (parsed.schemaVersion !== ENVELOPE_SCHEMA_VERSION_V1) {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_MALFORMED,
      `migrateSecp256k1EnvelopeV1ToV2 requires schemaVersion=1, got ${parsed.schemaVersion}`
    );
  }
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

  return Object.freeze({
    envelope: migratedEnvelope,
    migratedFromVersion: ENVELOPE_SCHEMA_VERSION_V1,
    migratedToVersion: ENVELOPE_SCHEMA_VERSION_V2,
    migrationWipeReceipt,
  });
}

// Production in-WASM unwrap helper (`R1-14`, `R2-B01`): authenticates & unwraps ONLY the 32-byte
// per-envelope DEK from a schemaVersion=2 envelope using non-extractable `wrappingKey` while
// keeping the secp256k1 scalar ciphertext encrypted until `ws_unwrap_secp256k1_envelope` runs
// inside linear WASM memory. Caller MUST copy `dek` into WASM linear memory and zero+OR-verify
// `dek` BEFORE invoking `ws_unwrap_secp256k1_envelope`.
// Note: the transient 32-byte DEK is key-equivalent to `d` when paired with ciphertext/IV/AAD
// and is explicitly tracked under permanent non-upgradable erasure boundary `WasmSign048`.
export async function unwrapEnvelopeForWasm({
  envelope,
  wrappingKey,
  expected = {},
  cryptoObj = globalThis.crypto,
}) {
  const parsed = validateEnvelopeStructure(envelope, expected);
  if (parsed.schemaVersion !== ENVELOPE_SCHEMA_VERSION_V2) {
    throw new SigningError(
      ErrorCode.ERR_ENVELOPE_MALFORMED,
      `unwrapEnvelopeForWasm requires schemaVersion=${ENVELOPE_SCHEMA_VERSION_V2}; migrate v1 envelopes via migrateSecp256k1EnvelopeV1ToV2 first`
    );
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
  const dek = new Uint8Array(dekBuf);
  if (dek.byteLength !== 32 || isAllZero(dek)) {
    zeroAndVerifyBuffer(dek, "rejected_envelope_dek");
    throw new SigningError(ErrorCode.ERR_ENVELOPE_MALFORMED, "Unwrapped envelope DEK is invalid or zero");
  }
  return { dek, iv, ciphertext, aad };
}

// Offline/recovery envelope opener for unit tests and recovery verification.
// Supports BOTH unchanged v0.3.1 `schemaVersion=1` envelopes AND v0.3.2 `schemaVersion=2` envelopes.
// Production signing in `signing_core.mjs` MUST NEVER call this helper; it uses
// `migrateSecp256k1EnvelopeV1ToV2` (for legacy v1) + `unwrapEnvelopeForWasm` + in-WASM `ws_unwrap_secp256k1_envelope`.
export async function openSecp256k1Envelope({
  envelope,
  wrappingKey,
  expected = {},
  cryptoObj = globalThis.crypto,
}) {
  const parsed = validateEnvelopeStructure(envelope, expected);
  if (!wrappingKey || wrappingKey.extractable !== false) {
    throw new SigningError(ErrorCode.ERR_ENVELOPE_AUTH_FAILED, "Unwrap requires a non-extractable AES-GCM CryptoKey");
  }
  if (parsed.schemaVersion === ENVELOPE_SCHEMA_VERSION_V1) {
    return decryptV1EnvelopeDirect({
      envelope,
      wrappingKey,
      iv: parsed.iv,
      ciphertext: parsed.ciphertext,
      cryptoObj,
    });
  }
  const { dek, iv, ciphertext, aad } = await unwrapEnvelopeForWasm({
    envelope,
    wrappingKey,
    expected,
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
