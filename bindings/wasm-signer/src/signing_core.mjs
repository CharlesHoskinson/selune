// Single-attempt linear-memory Wasm signing execution engine & cleanup verifier
// (WASM-SIGN-010, 011, 012, 018, 024, 025, 027, 034, 043, 044, 048;
//  SFC-008, 009, 010, 027, 029, 037).

import {
  ABI_CONSTANTS,
  CLEANUP_INVENTORY_VERSION,
  CustodyMode,
  ENVELOPE_SCHEMA_VERSION_V1,
  ENVELOPE_SCHEMA_VERSION_V2,
  ErrorCode,
  KeyAlgorithm,
  NON_UPGRADABLE_BOUNDARIES,
  ProfileAlgorithm,
  ProfileId,
  SigningError,
  SigningProfile,
  WrappingMethod,
  bytesToHex,
  hexToBytes,
  isAllZero,
  orReduceRange,
  toUint8Array,
  wasmCodeToSigningError,
  zeroAndVerifyBuffer,
} from "./types.mjs";
import { sha256 } from "./framing.mjs";
import { PRODUCTION_ARTIFACT_KIND, instantiatePinnedWasmSigner } from "./wasm_loader.mjs";
import {
  ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF,
  EnvelopeProfile,
  assertExplicitLegacyV1MigrationConsent,
  computeEnvelopeDigest,
  migrateSecp256k1EnvelopeV1ToV2,
  unwrapDirectPrfEnvelopeForWasm,
  unwrapEnvelopeForWasm,
  validateEnvelopeStructure,
} from "./envelope.mjs";
import { HKDF_WASM_ABI } from "./webauthn_prf.mjs";
import {
  generateNonExtractableP256KeyPair,
  signP256PreimageWithWebCrypto,
  verifyP256SignatureWithWebCrypto,
} from "./p256_custody.mjs";
import {
  EphemeralSessionCustody,
  WAL_FRESHNESS_BOUNDARY_NOTE,
  WalRecordState,
  assertEnvelopeAdmittedByWal,
} from "./opfs_wal.mjs";

const ALLOWED_SIGNING_ATTEMPT_KEYS = new Set([
  "workerId",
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
  "p256HandleStore",
  "ephemeralP256PrivateKey",
  "secp256k1Envelope",
  "wrappingKey",
  "rawPrfOutput",
  "verifiedPrfAssertion",
  "prfEvalInput",
  "keySlot",
  "allowLegacyV1Migration",
  "legacyMigrationConsent",
  "v1OpenerCutoffEnforced",
  "envelopeStore",
  "committedEnvelopeRef",
  "legacyEnvelopeRef",
  "wal",
  "ephemeralCustody",
  "wasmLoader",
  "compiledModule",
  "compiledWasmSha256",
  "cryptoObj",
]);

function fillGuaranteedNonZeroSentinel(destView, offset, len, cryptoObj) {
  const tmp = new Uint8Array(len);
  cryptoObj.getRandomValues(tmp);
  for (let i = 0; i < len; i += 1) {
    tmp[i] |= 0x01; // guarantee every sentinel byte is non-zero before ws_clear()
  }
  destView.set(tmp, offset);
  tmp.fill(0);
}

function validateFreshEntropy256(entropyBuf, mode = "signing") {
  if (!(entropyBuf instanceof Uint8Array) || entropyBuf.byteLength !== ABI_CONSTANTS.ENTROPY_LEN) {
    throw new SigningError(ErrorCode.ERR_ENTROPY_INVALID, "Expected 256 bytes of fresh signing entropy");
  }
  // All 9 non-overlapping slices for signing (independent [d]G vs [k]G blinds),
  // or keygen slices [0..32), [32..48), [48..80), [80..112).
  const requiredSlices =
    mode === "keygen"
      ? [
          [0, 32],
          [32, 48],
          [48, 80],
          [80, 112],
        ]
      : [
          [0, 32],
          [32, 48],
          [48, 64],
          [64, 96],
          [96, 128],
          [128, 160],
          [160, 192],
          [192, 224],
          [224, 256],
        ];
  for (const [start, end] of requiredSlices) {
    if (isAllZero(entropyBuf.subarray(start, end))) {
      throw new SigningError(
        ErrorCode.ERR_ENTROPY_INVALID,
        `Entropy slice [${start}..${end}) is all zero`
      );
    }
  }
}

const PROTECTED_BOUNDARY_PATTERN = /WasmSign048|WasmSign049|WasmSign030|WasmSign047|JasminSf023|JasminSf024|NonUpgradable/i;

function assertNoBoundaryClosureOrUpgradeClaim(obj, label) {
  if (!obj || typeof obj !== "object") return;
  if (obj.closesWasmSign048 === true || obj.narrowsWasmSign048 === true) {
    throw new SigningError(
      ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
      `${label} illegally claims closure or narrowing of permanent boundary WasmSign048`
    );
  }
  if (obj.closesWasmSign049 === true || obj.narrowsWasmSign049 === true) {
    throw new SigningError(
      ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
      `${label} illegally claims closure or narrowing of permanent boundary WasmSign049`
    );
  }
  if (obj.promotesToConstantTimeProof === true || obj.promotes_to_ct === true) {
    throw new SigningError(
      ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
      `${label} illegally claims constant-time proof promotion on L0 evidence`
    );
  }
  for (const field of ["closes", "upgrades", "narrows", "closesBoundaries", "upgradedBoundaries", "closureTargets"]) {
    if (Object.prototype.hasOwnProperty.call(obj, field)) {
      const val = obj[field];
      const serialized = typeof val === "string" ? val : JSON.stringify(val);
      if (serialized && PROTECTED_BOUNDARY_PATTERN.test(serialized)) {
        throw new SigningError(
          ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
          `${label}.${field} illegally targets protected permanent boundary: ${serialized}`
        );
      }
    }
  }
}

export function verifyCleanupReceipt(receipt, expected = {}) {
  if (!receipt || typeof receipt !== "object") {
    throw new SigningError(ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED, "Missing CleanupReceipt");
  }
  assertNoBoundaryClosureOrUpgradeClaim(receipt, "CleanupReceipt");
  if (receipt.inventoryVersion !== CLEANUP_INVENTORY_VERSION) {
    throw new SigningError(ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED, "CleanupReceipt inventoryVersion mismatch");
  }
  if (receipt.preFallbackSecretOr !== 0) {
    throw new SigningError(ErrorCode.ERR_OMITTED_WIPE_DETECTED, "CleanupReceipt reports non-zero preFallbackSecretOr");
  }
  if (receipt.fullMemoryOr !== 0) {
    throw new SigningError(ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED, "CleanupReceipt reports non-zero fullMemoryOr");
  }
  if (receipt.memoryBytes !== ABI_CONSTANTS.WASM_MEMORY_BYTES) {
    throw new SigningError(ErrorCode.ERR_WASM_MEMORY_INVARIANT, "CleanupReceipt memoryBytes mismatch");
  }
  if (receipt.erasureBoundary !== NON_UPGRADABLE_BOUNDARIES.erasure_beyond_observed_memory) {
    throw new SigningError(ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED, "CleanupReceipt missing NonUpgradableEvidence erasureBoundary");
  }
  if (receipt.closesWasmSign048 !== false || receipt.narrowsWasmSign048 !== false) {
    throw new SigningError(
      ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
      "CleanupReceipt must explicitly record closesWasmSign048=false and narrowsWasmSign048=false"
    );
  }
  const inv = receipt.memoryBoundaryInventory;
  assertNoBoundaryClosureOrUpgradeClaim(inv, "CleanupReceipt.memoryBoundaryInventory");
  if (
    !inv ||
    typeof inv !== "object" ||
    Object.prototype.hasOwnProperty.call(inv, "plaintextSecretHeldInJs") ||
    inv.outputGatePassed !== true ||
    inv.preFallbackSecretOr !== 0 ||
    inv.fullMemoryOr !== 0 ||
    inv.authenticatedUnwrapCompletedBeforeUse !== true ||
    typeof inv.rawPrfTransitedJs !== "boolean" ||
    typeof inv.derivedDekHeldInJs !== "boolean" ||
    typeof inv.scalarPlaintextHeldInJs !== "boolean" ||
    typeof inv.keyEquivalentDekTransitedJs !== "boolean" ||
    inv.closesWasmSign048 !== false ||
    inv.narrowsWasmSign048 !== false ||
    inv.erasureBoundary !== NON_UPGRADABLE_BOUNDARIES.erasure_beyond_observed_memory ||
    inv.wasmLinearMemoryRange?.base !== 0 ||
    inv.wasmLinearMemoryRange?.length !== ABI_CONSTANTS.WASM_MEMORY_BYTES ||
    inv.wasmSecretArenaRange?.base !== ABI_CONSTANTS.SECRET_ARENA_PTR ||
    inv.wasmSecretArenaRange?.length !== ABI_CONSTANTS.SECRET_ARENA_LEN
  ) {
    throw new SigningError(
      ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
      "CleanupReceipt missing or invalid memoryBoundaryInventory"
    );
  }

  // SFC-009: Route-specific truth table disclosure must be present and consistent!
  const rd = inv.routeDisclosure;
  assertNoBoundaryClosureOrUpgradeClaim(rd, "CleanupReceipt.memoryBoundaryInventory.routeDisclosure");
  if (
    !rd ||
    typeof rd !== "object" ||
    rd.route !== inv.envelopeUnwrapMode ||
    rd.rawPrfTransitedJs !== inv.rawPrfTransitedJs ||
    rd.derivedDekHeldInJs !== inv.derivedDekHeldInJs ||
    rd.keyEquivalentDekTransitedJs !== inv.keyEquivalentDekTransitedJs ||
    rd.scalarPlaintextHeldInJs !== inv.scalarPlaintextHeldInJs ||
    rd.closesWasmSign048 !== false ||
    rd.narrowsWasmSign048 !== false ||
    rd.erasureBoundary !== NON_UPGRADABLE_BOUNDARIES.erasure_beyond_observed_memory
  ) {
    throw new SigningError(
      ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
      "CleanupReceipt missing or inconsistent routeDisclosure truth table"
    );
  }

  // SFC-008 / SFC-009: Key-equivalent transit monotonicity — raw WebAuthn PRF or derived DEK
  // in JS is key-equivalent; claiming keyEquivalentDekTransitedJs=false is strictly rejected.
  if (inv.rawPrfTransitedJs === true && inv.keyEquivalentDekTransitedJs !== true) {
    throw new SigningError(
      ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
      "CleanupReceipt illegally claims keyEquivalentDekTransitedJs=false when rawPrfTransitedJs=true"
    );
  }
  if (inv.derivedDekHeldInJs === true && inv.keyEquivalentDekTransitedJs !== true) {
    throw new SigningError(
      ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
      "CleanupReceipt illegally claims keyEquivalentDekTransitedJs=false when derivedDekHeldInJs=true"
    );
  }

  if (inv.envelopeUnwrapMode === "wasm_direct_prf_hkdf_aes256_gcm_unwrap") {
    if (
      inv.envelopeSchemaVersion !== ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF ||
      inv.envelopeProfile !== EnvelopeProfile.DirectPrfHkdfV1 ||
      inv.inWasmDekDerivationVerified !== true ||
      inv.rawPrfTransitedJs !== true ||
      inv.derivedDekHeldInJs !== false ||
      inv.keyEquivalentDekTransitedJs !== true ||
      inv.scalarPlaintextHeldInJs !== false ||
      inv.prfBridgeWipeVerifiedBeforeUnwrap !== true ||
      inv.synchronousBridgeWipe !== true ||
      inv.dekResidualBoundary !== "WasmSign048ErasureBoundary"
    ) {
      throw new SigningError(
        ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
        "CleanupReceipt for Direct-PRF v3 in-Wasm HKDF must honestly disclose rawPrfTransitedJs=true, derivedDekHeldInJs=false, keyEquivalentDekTransitedJs=true, scalarPlaintextHeldInJs=false, verified wipe, and WasmSign048 boundary"
      );
    }
  } else if (inv.envelopeUnwrapMode === "wasm_in_module_aes256_gcm_unwrap") {
    if (
      inv.keyEquivalentDekTransitedJs !== true ||
      inv.derivedDekHeldInJs !== true ||
      inv.dekBridgeWipeVerifiedBeforeUnwrap !== true ||
      inv.synchronousBridgeWipe !== true
    ) {
      throw new SigningError(
        ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
        "CleanupReceipt for v2 in-Wasm unwrap must honestly declare keyEquivalentDekTransitedJs=true, derivedDekHeldInJs=true, and verified synchronous DEK bridge wipe"
      );
    }
    if (inv.wrappingMethod === WrappingMethod.WebAuthnPrfV1 && inv.rawPrfTransitedJs !== true) {
      throw new SigningError(
        ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
        "CleanupReceipt for WebAuthnPrfV1 wrapped-DEK route cannot hide rawPrfTransitedJs=true"
      );
    }
    if (inv.dekResidualBoundary !== "WasmSign048ErasureBoundary") {
      throw new SigningError(
        ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
        "CleanupReceipt for DEK transit must bind residual tracking to WasmSign048ErasureBoundary"
      );
    }
    if (inv.migratedFromEnvelopeVersion === ENVELOPE_SCHEMA_VERSION_V1) {
      if (
        inv.scalarPlaintextHeldInJs !== true ||
        inv.v1MigrationScalarWipedAndVerified !== true ||
        inv.legacyV1MigrationConsentVerified !== true
      ) {
        throw new SigningError(
          ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
          "CleanupReceipt for consented v1->v2 migration must honestly declare scalarPlaintextHeldInJs=true, verified migration wipe, and explicit consent"
        );
      }
    } else if (inv.scalarPlaintextHeldInJs !== false || inv.envelopeSchemaVersion !== ENVELOPE_SCHEMA_VERSION_V2) {
      throw new SigningError(
        ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
        "CleanupReceipt for native v2 in-Wasm unwrap requires scalarPlaintextHeldInJs=false and envelopeSchemaVersion=2"
      );
    }
  } else if (
    inv.envelopeUnwrapMode === "webcrypto_non_extractable_p256" ||
    inv.envelopeUnwrapMode === "wasm_ephemeral_keygen"
  ) {
    if (
      inv.rawPrfTransitedJs !== false ||
      inv.derivedDekHeldInJs !== false ||
      inv.scalarPlaintextHeldInJs !== false ||
      inv.keyEquivalentDekTransitedJs !== false
    ) {
      throw new SigningError(
        ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
        "CleanupReceipt for non-envelope mode requires rawPrfTransitedJs=false, derivedDekHeldInJs=false, scalarPlaintextHeldInJs=false, and keyEquivalentDekTransitedJs=false"
      );
    }
  } else {
    throw new SigningError(
      ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
      `CleanupReceipt unknown envelopeUnwrapMode: ${String(inv.envelopeUnwrapMode)}`
    );
  }
  if (expected.requestId && receipt.requestId !== expected.requestId) {
    throw new SigningError(ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED, "CleanupReceipt requestId mismatch");
  }
  if (expected.wasmSha256 && receipt.wasmSha256 !== expected.wasmSha256) {
    throw new SigningError(ErrorCode.ERR_WASM_MANIFEST_MISMATCH, "CleanupReceipt wasmSha256 mismatch");
  }
  if (expected.artifactKind && receipt.artifactKind !== expected.artifactKind) {
    throw new SigningError(
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `CleanupReceipt artifactKind mismatch: expected ${expected.artifactKind}, got ${String(receipt.artifactKind)}`
    );
  }
  if (expected.workerId && receipt.workerId !== expected.workerId) {
    throw new SigningError(ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED, "CleanupReceipt workerId mismatch");
  }
  return true;
}

export async function executeSingleSigningAttempt(params = {}) {
  if (!params || typeof params !== "object" || Array.isArray(params)) {
    throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, "executeSingleSigningAttempt requires an options object");
  }
  for (const key of Object.keys(params)) {
    if (!ALLOWED_SIGNING_ATTEMPT_KEYS.has(key)) {
      throw new SigningError(
        ErrorCode.ERR_INVALID_REQUEST,
        `Unsupported or removed signing attempt option: ${key}`,
        { requestId: params.requestId ?? null, details: { unknownKey: key } }
      );
    }
  }
  const {
    workerId,
    requestId,
    inputDigestHex,
    custodyMode,
    profile,
    canonicalInputBytes,
    prehashAuthorized = false,
    keyId,
    keyEpoch,
    vaultId = null,
    publicKeyHex = null,
    keyBindingDigest = null,
    // P-256 dependencies
    p256HandleStore = null,
    ephemeralP256PrivateKey = null,
    // secp256k1 dependencies
    secp256k1Envelope = null,
    wrappingKey = null,
    rawPrfOutput = null,
    verifiedPrfAssertion = null,
    prfEvalInput = null,
    keySlot = null,
    allowLegacyV1Migration = false,
    legacyMigrationConsent = null,
    v1OpenerCutoffEnforced = false,
    envelopeStore = null,
    committedEnvelopeRef = null,
    legacyEnvelopeRef = null,
    // Persistent OPFS WAL
    wal = null,
    // Ephemeral session tracker
    ephemeralCustody = null,
    // Injectable Wasm loader (defaults strictly to pinned production Wasm loader)
    wasmLoader = instantiatePinnedWasmSigner,
    // Optional pre-compiled immutable WebAssembly.Module verified locally inside worker
    compiledModule = null,
    compiledWasmSha256 = null,
    cryptoObj = globalThis.crypto,
  } = params;
  const profileId = ProfileId[profile];
  if (!profileId) {
    throw new SigningError(ErrorCode.ERR_UNSUPPORTED_PROFILE, `Unsupported signing profile: ${String(profile)}`, {
      requestId,
    });
  }
  const algorithm = ProfileAlgorithm[profile];
  if (custodyMode !== CustodyMode.PersistentOpfs && custodyMode !== CustodyMode.EphemeralSessionMode) {
    throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, `Invalid CustodyMode: ${String(custodyMode)}`, { requestId });
  }
  if (algorithm === KeyAlgorithm.P256Ecdsa && prehashAuthorized) {
    throw new SigningError(
      ErrorCode.ERR_UNAUTHORIZED_PREHASH,
      "P-256 signing rejects prehash/raw-digest requests",
      { requestId }
    );
  }
  if (profile === SigningProfile.Secp256k1Cip49Digest && !prehashAuthorized) {
    throw new SigningError(
      ErrorCode.ERR_UNAUTHORIZED_PREHASH,
      "Secp256k1Cip49Digest requires explicit prehashAuthorized capability",
      { requestId }
    );
  }

  const inputBytes = toUint8Array(canonicalInputBytes, "canonicalInputBytes");
  if (profileId === 5 || profileId === 6) {
    if (inputBytes.byteLength !== 32) {
      throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, `Profile ${profile} requires exactly 32 input bytes`, {
        requestId,
      });
    }
  } else if (inputBytes.byteLength > ABI_CONSTANTS.MAX_TRANSCRIPT_BYTES) {
    throw new SigningError(ErrorCode.ERR_PAYLOAD_TOO_LARGE, "Transcript input exceeds 1 MiB cap", { requestId });
  }

  const wasm = await wasmLoader({ cryptoObj, compiledModule, compiledWasmSha256 });

  // Inventoried secret bridge buffers that MUST be zeroed and OR-verified before CleanupReceipt
  const bridgeBuffers = [];
  const bridgeReceipts = [];

  const clearRemainingBridgeBuffers = () => {
    while (bridgeBuffers.length > 0) {
      const entry = bridgeBuffers.pop();
      bridgeReceipts.push(zeroAndVerifyBuffer(entry.buf, entry.label));
    }
  };

  const forceHostFullMemoryClear = () => {
    wasm.lockOutReentry();
    const fullView = wasm.assertMemoryStable();
    fullView.fill(0);
    const fullMemoryOr = orReduceRange(fullView, 0, ABI_CONSTANTS.WASM_MEMORY_BYTES);
    clearRemainingBridgeBuffers();
    return fullMemoryOr;
  };

  const writeFreshEntropyIntoWasm = (label, mode) => {
    const entropyBuf = new Uint8Array(ABI_CONSTANTS.ENTROPY_LEN);
    bridgeBuffers.push({ buf: entropyBuf, label });
    cryptoObj.getRandomValues(entropyBuf);
    validateFreshEntropy256(entropyBuf, mode);
    const viewNow = wasm.assertActive();
    viewNow.set(entropyBuf, ABI_CONSTANTS.ENTROPY_PTR);
    // Zero and OR-verify JS entropy bridge immediately after copying into Wasm linear memory
    const entEntry = bridgeBuffers.pop();
    bridgeReceipts.push(zeroAndVerifyBuffer(entEntry.buf, entEntry.label));
  };

  const runCoreAttemptLocked = async (
    reservedCounter,
    ephemeralReport,
    preloadedP256Identity = null,
    walMinEnvelopeVersion = ENVELOPE_SCHEMA_VERSION_V1
  ) => {
    let publicSignature = null;
    let effectivePublicKeyHex = publicKeyHex;
    let preFallbackSecretOr = -1;
    let fullMemoryOr = -1;
    let cleanupReceipt = null;
    let failedBeforeRelease = false;

    try {
      const memView = wasm.assertActive();
      // Plant guaranteed non-zero sentinel bytes in the declared secret arena [0x1000..0x3000)
      fillGuaranteedNonZeroSentinel(memView, ABI_CONSTANTS.SENTINEL_PTR, ABI_CONSTANTS.SENTINEL_LEN, cryptoObj);

      let entropyLen = 0;
      let attemptFlags = 0;
      let pubKeyBytes;
      let envelopeUnwrapMode = "uninitialized";
      let envelopeProfile = null;
      let wrappingMethodUsed = null;
      let authenticatedUnwrapCompletedBeforeUse = false;
      let rawPrfTransitedJs = false;
      let derivedDekHeldInJs = false;
      let scalarPlaintextHeldInJs = false;
      let keyEquivalentDekTransitedJs = false;
      let dekBridgeWipeVerifiedBeforeUnwrap = null;
      let prfBridgeWipeVerifiedBeforeUnwrap = null;
      let synchronousBridgeWipe = null;
      let inWasmDekDerivationVerified = null;
      let hkdfWasmSha256 = null;
      let directPrfOwnershipInventory = null;
      let envelopeSchemaVersion = null;
      let migratedFromEnvelopeVersion = null;
      let v1MigrationScalarWipedAndVerified = null;
      let legacyV1MigrationConsentVerified = null;
      let migratedEnvelope = null;
      let migratedEnvelopeDigest = null;

      if (algorithm === KeyAlgorithm.P256Ecdsa) {
        let privateKey;
        if (custodyMode === CustodyMode.PersistentOpfs) {
          const stored = preloadedP256Identity;
          if (!stored || stored.epoch !== keyEpoch) {
            throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "Stored P-256 handle missing or epoch mismatch", {
              requestId,
            });
          }
          privateKey = stored.privateKey;
          effectivePublicKeyHex = stored.publicKeyHex;
        } else {
          if (ephemeralP256PrivateKey && effectivePublicKeyHex) {
            privateKey = ephemeralP256PrivateKey;
          } else {
            const gen = await generateNonExtractableP256KeyPair(cryptoObj);
            privateKey = gen.privateKey;
            effectivePublicKeyHex = gen.publicKeyHex;
          }
        }

        if (!privateKey || privateKey.extractable !== false) {
          throw new SigningError(
            ErrorCode.ERR_P256_EXTRACTABLE_KEY,
            "P-256 signing requires a non-extractable WebCrypto privateKey handle",
            { requestId }
          );
        }
        envelopeUnwrapMode = "webcrypto_non_extractable_p256";
        authenticatedUnwrapCompletedBeforeUse = true;

        pubKeyBytes = hexToBytes(effectivePublicKeyHex, "publicKeyHex");
        const rawP1363 = await signP256PreimageWithWebCrypto({
          privateKey,
          canonicalTranscriptBytes: inputBytes,
          prehashAuthorized: false,
          cryptoObj,
        });

        const viewNow = wasm.assertActive();
        viewNow.set(pubKeyBytes, ABI_CONSTANTS.PUBKEY_IN_PTR);
        viewNow.set(rawP1363, ABI_CONSTANTS.RAW_SIG_IN_PTR);
        viewNow.set(inputBytes, ABI_CONSTANTS.TRANSCRIPT_PTR);
        rawP1363.fill(0);
      } else {
        // secp256k1 (ECDSA or BIP-340)
        entropyLen = ABI_CONSTANTS.ENTROPY_LEN;

        if (custodyMode === CustodyMode.PersistentOpfs) {
          if (!secp256k1Envelope) {
            throw new SigningError(
              ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
              "Persistent secp256k1 signing requires an authenticated envelope",
              { requestId }
            );
          }
          // Independent fresh 256-byte signing entropy draw
          writeFreshEntropyIntoWasm("signing_entropy_256_bridge", "signing");

          authenticatedUnwrapCompletedBeforeUse = false;
          let activeEnvelope = secp256k1Envelope;
          let aadLen = 0;

          if (activeEnvelope.schemaVersion === ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF) {
            // SFC-008 / SFC-009: Authenticated Direct-PRF v3 route.
            // Derives the 32-byte DEK strictly inside fixed Wasm linear memory via HKDF-SHA256
            // while synchronously wiping the raw JS PRF buffer in `finally`.
            // Honest disclosure: raw WebAuthn PRF transited JS and remains key-equivalent
            // (`rawPrfTransitedJs=true`, `derivedDekHeldInJs=false`, `keyEquivalentDekTransitedJs=true`,
            // `scalarPlaintextHeldInJs=false`, `closesWasmSign048=false`).
            if (!(rawPrfOutput instanceof Uint8Array)) {
              throw new SigningError(
                ErrorCode.ERR_WEBAUTHN_PRF_INVALID,
                "Direct-PRF v3 signing requires qualified 32-byte rawPrfOutput Uint8Array",
                { requestId }
              );
            }
            envelopeUnwrapMode = "wasm_direct_prf_hkdf_aes256_gcm_unwrap";
            envelopeProfile = EnvelopeProfile.DirectPrfHkdfV1;
            wrappingMethodUsed = WrappingMethod.WebAuthnPrfV1;
            envelopeSchemaVersion = ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF;

            const directUnwrapped = await unwrapDirectPrfEnvelopeForWasm({
              envelope: activeEnvelope,
              prfOutput: rawPrfOutput,
              verifiedAssertion: verifiedPrfAssertion,
              prfEvalInput,
              wasmMemory: wasm.memory,
              wasmMemoryView: wasm.assertActive(),
              expected: {
                vaultId,
                keyId,
                epoch: keyEpoch,
                keySlot: keySlot ?? activeEnvelope.keySlot,
                signingProfile: profile,
                curve: "secp256k1",
                algorithm,
                publicKeyHex: effectivePublicKeyHex ?? undefined,
              },
              cryptoObj,
            });
            bridgeReceipts.push(directUnwrapped.prfWipeReceipt);
            aadLen = directUnwrapped.aadLen;
            rawPrfTransitedJs = true;
            derivedDekHeldInJs = false;
            keyEquivalentDekTransitedJs = true;
            scalarPlaintextHeldInJs = false;
            prfBridgeWipeVerifiedBeforeUnwrap =
              directUnwrapped.prfWipeReceipt.cleared === true &&
              directUnwrapped.prfWipeReceipt.orReduction === 0;
            synchronousBridgeWipe = directUnwrapped.synchronousBridgeWipe === true;
            inWasmDekDerivationVerified = directUnwrapped.inWasmDekDerivationVerified === true;
            hkdfWasmSha256 = directUnwrapped.hkdfWasmSha256;
            directPrfOwnershipInventory = directUnwrapped.ownershipInventory;
          } else {
            if (!wrappingKey) {
              throw new SigningError(
                ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
                "Persistent secp256k1 v1/v2 signing requires a non-extractable wrappingKey",
                { requestId }
              );
            }
            envelopeUnwrapMode = "wasm_in_module_aes256_gcm_unwrap";
            envelopeProfile = EnvelopeProfile.WrappedDekV2;

            // SFC-010 / SFC-027: Explicit consent + authenticated WAL floor guard BEFORE any decrypt!
            if (activeEnvelope.schemaVersion === ENVELOPE_SCHEMA_VERSION_V1) {
              assertExplicitLegacyV1MigrationConsent({
                allowLegacyV1Migration,
                consent: legacyMigrationConsent,
                vaultId,
                keyId,
                epoch: keyEpoch,
                minEnvelopeVersion: walMinEnvelopeVersion,
                v1OpenerCutoffEnforced,
              });
              const migrated = await migrateSecp256k1EnvelopeV1ToV2({
                envelope: activeEnvelope,
                wrappingKey,
                expected: {
                  vaultId,
                  keyId,
                  epoch: keyEpoch,
                  algorithm,
                  publicKeyHex: effectivePublicKeyHex ?? undefined,
                },
                retainedIvs: new Set([activeEnvelope.ivHex]),
                minEnvelopeVersion: walMinEnvelopeVersion,
                v1OpenerCutoffEnforced,
                requireExplicitConsent: true,
                allowLegacyV1Migration,
                legacyMigrationConsent,
                cryptoObj,
              });
              bridgeReceipts.push(migrated.migrationWipeReceipt);
              activeEnvelope = migrated.envelope;
              migratedEnvelope = migrated.envelope;
              migratedEnvelopeDigest = migrated.envelopeDigest;
              migratedFromEnvelopeVersion = ENVELOPE_SCHEMA_VERSION_V1;
              scalarPlaintextHeldInJs = true;
              v1MigrationScalarWipedAndVerified =
                migrated.migrationWipeReceipt.orReduction === 0 &&
                migrated.migrationWipeReceipt.cleared === true;
              legacyV1MigrationConsentVerified = true;
            }

            envelopeSchemaVersion = activeEnvelope.schemaVersion;
            wrappingMethodUsed = activeEnvelope.wrappingMethod;

            // SFC-029: unwrapEnvelopeForWasm owns the synchronous copy + finally zero-verify
            // and NEVER returns the live DEK buffer to signing_core.mjs!
            const unwrapped = await unwrapEnvelopeForWasm({
              envelope: activeEnvelope,
              wrappingKey,
              wasmMemoryView: wasm.assertActive(),
              expected: {
                vaultId,
                keyId,
                epoch: keyEpoch,
                algorithm,
                publicKeyHex: effectivePublicKeyHex ?? undefined,
              },
              cryptoObj,
            });
            bridgeReceipts.push(unwrapped.dekWipeReceipt);
            aadLen = unwrapped.aadLen;
            rawPrfTransitedJs = unwrapped.rawPrfTransitedJs === true;
            derivedDekHeldInJs = true;
            keyEquivalentDekTransitedJs = true;
            dekBridgeWipeVerifiedBeforeUnwrap =
              unwrapped.dekWipeReceipt.cleared === true &&
              unwrapped.dekWipeReceipt.orReduction === 0;
            synchronousBridgeWipe = unwrapped.synchronousBridgeWipe === true;
          }

          wasm.assertActive();
          const unwrapRc = wasm.exports.ws_unwrap_secp256k1_envelope(aadLen);
          if (unwrapRc !== 0) {
            throw wasmCodeToSigningError(unwrapRc, "ws_unwrap_secp256k1_envelope");
          }
          const viewAfterUnwrap = wasm.assertActive();
          const envScratchOr = orReduceRange(
            viewAfterUnwrap,
            ABI_CONSTANTS.ENVELOPE_KEY_PTR,
            ABI_CONSTANTS.ENVELOPE_SCRATCH_END - ABI_CONSTANTS.ENVELOPE_KEY_PTR
          );
          if (envScratchOr !== 0) {
            throw new SigningError(
              ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
              `In-Wasm envelope unwrap left non-zero scratch bytes (OR=0x${envScratchOr.toString(16)})`,
              { requestId }
            );
          }
          const hkdfScratchOr = orReduceRange(
            viewAfterUnwrap,
            HKDF_WASM_ABI.ARENA_BASE,
            HKDF_WASM_ABI.ARENA_LEN
          );
          if (hkdfScratchOr !== 0) {
            throw new SigningError(
              ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
              `In-Wasm HKDF arena left non-zero scratch bytes (OR=0x${hkdfScratchOr.toString(16)})`,
              { requestId }
            );
          }
          authenticatedUnwrapCompletedBeforeUse = true;
          effectivePublicKeyHex = activeEnvelope.publicKeyHex;
          pubKeyBytes = hexToBytes(effectivePublicKeyHex, "publicKeyHex");
        } else {
          // Ephemeral secp256k1: key material generated strictly inside linear-memory Wasm.
          envelopeUnwrapMode = "wasm_ephemeral_keygen";
          // Draw #1: independent 256-byte entropy strictly for ws_keygen_secp256k1.
          // Inside Wasm, ws_keygen_secp256k1 consumes AND wipes ENTROPY_PTR[0..256) to zero!
          writeFreshEntropyIntoWasm("keygen_entropy_256_bridge", "keygen");

          const kgRc = wasm.exports.ws_keygen_secp256k1(profileId);
          if (kgRc !== 0) {
            throw wasmCodeToSigningError(kgRc, "ws_keygen_secp256k1");
          }
          authenticatedUnwrapCompletedBeforeUse = true;
          const derivedLen = wasm.exports.ws_last_pubkey_len();
          const viewPub = wasm.assertActive();
          pubKeyBytes = new Uint8Array(
            viewPub.subarray(ABI_CONSTANTS.PUBKEY_OUT_PTR, ABI_CONSTANTS.PUBKEY_OUT_PTR + derivedLen)
          );
          effectivePublicKeyHex = bytesToHex(pubKeyBytes);

          // Draw #2: independent fresh 256-byte signing entropy refilled AFTER ws_keygen_secp256k1
          // and BEFORE ws_begin / ws_sign_once (never reuses keygen bytes for hedging/blinds!).
          writeFreshEntropyIntoWasm("signing_entropy_256_bridge", "signing");
        }

        const viewIn = wasm.assertActive();
        viewIn.set(pubKeyBytes, ABI_CONSTANTS.PUBKEY_IN_PTR);
        if (profileId === 5 || profileId === 6) {
          viewIn.set(inputBytes, ABI_CONSTANTS.DIGEST_IN_PTR);
        } else {
          viewIn.set(inputBytes, ABI_CONSTANTS.TRANSCRIPT_PTR);
        }
        attemptFlags = profileId === 5 && prehashAuthorized ? ABI_CONSTANTS.ATTEMPT_FLAG_PREHASH_CAP : 0;
      }

      if (!authenticatedUnwrapCompletedBeforeUse) {
        throw new SigningError(
          ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
          "Authenticated unwrap or key provisioning did not complete before signing use",
          { requestId }
        );
      }

      // Invoke Wasm linear-memory signing core (single attempt)
      wasm.assertActive();
      const beginRc = wasm.exports.ws_begin(
        profileId,
        pubKeyBytes.byteLength,
        inputBytes.byteLength,
        entropyLen,
        attemptFlags
      );
      if (beginRc !== 0) {
        throw wasmCodeToSigningError(beginRc, "ws_begin");
      }

      wasm.assertActive();
      const signRc = wasm.exports.ws_sign_once();
      if (signRc !== 0) {
        throw wasmCodeToSigningError(signRc, "ws_sign_once");
      }

      const sigLen = wasm.exports.ws_last_sig_len();
      if (sigLen < 64 || sigLen > ABI_CONSTANTS.SIG_OUT_MAX_LEN) {
        throw new SigningError(ErrorCode.ERR_ENCODING_FAILED, `Invalid ws_last_sig_len: ${sigLen}`, { requestId });
      }
      const viewOut = wasm.assertActive();
      publicSignature = new Uint8Array(
        viewOut.subarray(ABI_CONSTANTS.SIG_OUT_PTR, ABI_CONSTANTS.SIG_OUT_PTR + sigLen)
      );

      // Independent WebCrypto self-verification for P-256 P1363 before cleanup/release
      if (profile === SigningProfile.P256TranscriptP1363 && publicSignature.byteLength === 64) {
        const selfOk = await verifyP256SignatureWithWebCrypto({
          publicKeyRaw65: pubKeyBytes,
          p1363Sig64: publicSignature,
          canonicalTranscriptBytes: inputBytes,
          cryptoObj,
        });
        if (!selfOk) {
          throw new SigningError(ErrorCode.ERR_VERIFY_FAILED, "Post-sign P-256 self-verification failed", { requestId });
        }
      }

      // Step 4: Run in-module ws_clear() AND inspect declared secret arena BEFORE host fallback!
      wasm.assertActive();
      const clearRc = wasm.exports.ws_clear();
      if (clearRc !== 0) {
        throw wasmCodeToSigningError(clearRc, "ws_clear");
      }

      const preFallbackView = wasm.assertMemoryStable();
      const observedMemoryBytes = preFallbackView.byteLength;
      if (observedMemoryBytes !== ABI_CONSTANTS.WASM_MEMORY_BYTES) {
        publicSignature = null;
        throw new SigningError(
          ErrorCode.ERR_WASM_MEMORY_INVARIANT,
          `Observed linear memory byteLength mismatch: expected ${ABI_CONSTANTS.WASM_MEMORY_BYTES}, got ${observedMemoryBytes}`,
          { requestId }
        );
      }
      preFallbackSecretOr = orReduceRange(preFallbackView, wasm.secretBase, wasm.secretLen);

      // Step 5: Lock out Wasm re-entry & clear ALL 4,194,304 bytes + OR-verify + clear all bridge buffers
      fullMemoryOr = forceHostFullMemoryClear();

      // Fail closed if in-module wipe left ANY non-zero byte (e.g., omitted-wipe mutant)!
      if (preFallbackSecretOr !== 0) {
        publicSignature = null;
        throw new SigningError(
          ErrorCode.ERR_OMITTED_WIPE_DETECTED,
          `In-module ws_clear() omitted wipe of declared secret arena [0x1000..0x3000): preFallbackSecretOr=0x${preFallbackSecretOr.toString(16)}`,
          {
            requestId,
            details: { preFallbackSecretOr, fullMemoryOr, artifactKind: wasm.artifactKind },
          }
        );
      }

      if (fullMemoryOr !== 0) {
        publicSignature = null;
        throw new SigningError(
          ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
          `Full linear-memory zero readback failed: fullMemoryOr=0x${fullMemoryOr.toString(16)}`,
          { requestId }
        );
      }

      // Step 6: Mint bound CleanupReceipt ONLY after pre-fallback and full-memory OR checks are 0,
      // recording route-specific PRF / derived-DEK / scalar transit truth table and permanent WasmSign048 boundary (SFC-009).
      const routeDisclosure = Object.freeze({
        route: envelopeUnwrapMode,
        rawPrfTransitedJs,
        derivedDekHeldInJs,
        keyEquivalentDekTransitedJs,
        scalarPlaintextHeldInJs,
        closesWasmSign048: false,
        narrowsWasmSign048: false,
        erasureBoundary: NON_UPGRADABLE_BOUNDARIES.erasure_beyond_observed_memory,
      });

      const memoryBoundaryInventory = Object.freeze({
        wasmLinearMemoryRange: Object.freeze({ base: 0, length: observedMemoryBytes }),
        wasmSecretArenaRange: Object.freeze({ base: wasm.secretBase, length: wasm.secretLen }),
        wasmSecretKeyRange: Object.freeze({
          base: ABI_CONSTANTS.SECRET_KEY_PTR,
          length: ABI_CONSTANTS.SECRET_KEY_LEN,
        }),
        wasmEntropyRange: Object.freeze({
          base: ABI_CONSTANTS.ENTROPY_PTR,
          length: ABI_CONSTANTS.ENTROPY_LEN,
        }),
        wasmEnvelopeArenaRange: Object.freeze({
          base: ABI_CONSTANTS.ENVELOPE_KEY_PTR,
          length: ABI_CONSTANTS.ENVELOPE_SCRATCH_END - ABI_CONSTANTS.ENVELOPE_KEY_PTR,
        }),
        wasmHkdfArenaRange: Object.freeze({
          base: HKDF_WASM_ABI.ARENA_BASE,
          length: HKDF_WASM_ABI.ARENA_LEN,
        }),
        envelopeUnwrapMode,
        envelopeProfile,
        wrappingMethod: wrappingMethodUsed,
        envelopeSchemaVersion,
        migratedFromEnvelopeVersion,
        authenticatedUnwrapCompletedBeforeUse,
        rawPrfTransitedJs,
        derivedDekHeldInJs,
        scalarPlaintextHeldInJs,
        v1MigrationScalarWipedAndVerified,
        legacyV1MigrationConsentVerified,
        keyEquivalentDekTransitedJs,
        dekBridgeWipeVerifiedBeforeUnwrap,
        prfBridgeWipeVerifiedBeforeUnwrap,
        synchronousBridgeWipe,
        inWasmDekDerivationVerified,
        hkdfWasmSha256,
        directPrfOwnershipInventory,
        dekResidualBoundary: keyEquivalentDekTransitedJs ? "WasmSign048ErasureBoundary" : null,
        closesWasmSign048: false,
        narrowsWasmSign048: false,
        erasureBoundary: NON_UPGRADABLE_BOUNDARIES.erasure_beyond_observed_memory,
        routeDisclosure,
        outputGatePassed:
          preFallbackSecretOr === 0 &&
          fullMemoryOr === 0 &&
          observedMemoryBytes === ABI_CONSTANTS.WASM_MEMORY_BYTES,
        preFallbackSecretOr,
        fullMemoryOr,
        observedBridgeBufferCount: bridgeReceipts.length,
        hostBoundaryNote:
          "Observed zeroization covers the fixed 4 MiB Wasm linear memory (including in-Wasm HKDF-SHA256 and AES-256-GCM envelope unwrap scratch) and inventoried typed-array bridges; on Direct-PRF v3 routes raw WebAuthn PRF transits JS while derived DEK and scalar remain in Wasm, and on wrapped-DEK v2 routes the 32-byte DEK transits JS in one synchronous try/finally block; neither route closes or narrows permanent boundary WasmSign048.",
      });
      cleanupReceipt = Object.freeze({
        inventoryVersion: CLEANUP_INVENTORY_VERSION,
        requestId,
        attemptCounter: reservedCounter !== null ? reservedCounter.toString() : null,
        ephemeralInstanceId: ephemeralReport?.ephemeralInstanceId ?? null,
        workerId,
        wasmSha256: wasm.wasmSha256,
        artifactKind: wasm.artifactKind,
        glueId: "selune-signing-worker-v1",
        memoryBytes: observedMemoryBytes,
        preFallbackSecretOr,
        fullMemoryOr,
        bridgeBuffersCleared: bridgeReceipts.length,
        bridgeBufferReceipts: Object.freeze([...bridgeReceipts]),
        memoryBoundaryInventory,
        closesWasmSign048: false,
        narrowsWasmSign048: false,
        erasureBoundary: NON_UPGRADABLE_BOUNDARIES.erasure_beyond_observed_memory,
      });

      // Step 7 (Persistent mode): Write & flush terminal Completed OPFS WAL record AFTER receipt exists
      let walCommit = null;
      let walMigrationRetirement = null;
      if (custodyMode === CustodyMode.PersistentOpfs) {
        const effectiveEnvelopeStore = envelopeStore ?? wal?._envelopeStore ?? null;
        const committed = await wal.commitCompletedLocked({
          requestId,
          inputDigest: inputDigestHex,
          reservedAttemptCounter: reservedCounter,
          cleanupReceipt,
          envelopeStore: effectiveEnvelopeStore,
        });
        walCommit = {
          writtenSlot: committed.writtenSlot,
          generation: committed.record.generation.toString(),
          attemptCounter: committed.record.attemptCounter.toString(),
          state: committed.record.state,
          minEnvelopeVersion: committed.record.minEnvelopeVersion,
          committedEnvelopeDigest: committed.record.committedEnvelopeDigest,
          committedEnvelopeRef: committed.record.committedEnvelopeRef ?? null,
        };
        if (migratedEnvelope !== null) {
          if (
            !effectiveEnvelopeStore ||
            typeof effectiveEnvelopeStore.stageAndSyncEnvelope !== "function" ||
            typeof effectiveEnvelopeStore.readAndVerifyEnvelope !== "function" ||
            typeof effectiveEnvelopeStore.hasEnvelope !== "function" ||
            typeof effectiveEnvelopeStore.deleteEnvelopeLogical !== "function"
          ) {
            throw new SigningError(
              ErrorCode.ERR_STORAGE_FAILURE,
              "Persistent envelope upgrade requires a durable envelopeStore",
              { requestId }
            );
          }
          const requestedTargetRef = committedEnvelopeRef ?? "envelope-v2.json";
          const oldRef =
            legacyEnvelopeRef ??
            committed.record.legacyEnvelopeRef ??
            committed.record.committedEnvelopeRef ??
            "envelope-v1.json";
          const targetRef = await wal.reserveFreshImmutableEnvelopeRefLocked({
            requestedRef: requestedTargetRef,
            envelopeStore: effectiveEnvelopeStore,
            excludedRefs: [oldRef, committed.record.committedEnvelopeRef, committed.record.legacyEnvelopeRef],
            epoch: migratedEnvelope.epoch,
            targetVersion: migratedEnvelope.schemaVersion,
          });
          await effectiveEnvelopeStore.stageAndSyncEnvelope(
            targetRef,
            migratedEnvelope,
            migratedEnvelopeDigest,
            cryptoObj
          );
          const pub = await wal.publishEnvelopeUpgradeLocked({
            targetEnvelope: migratedEnvelope,
            targetEnvelopeDigest: migratedEnvelopeDigest,
            targetEnvelopeRef: targetRef,
            envelopeStore: effectiveEnvelopeStore,
          });
          const ret = await wal.retireLegacyAcrossBothSlotsLocked({
            envelopeStore: effectiveEnvelopeStore,
            committedEnvelopeRef: targetRef,
            legacyEnvelopeRef: oldRef,
          });
          walCommit.minEnvelopeVersion = ret.minEnvelopeVersion;
          walCommit.committedEnvelopeDigest = ret.committedEnvelopeDigest;
          walCommit.committedEnvelopeRef = ret.committedEnvelopeRef;
          walCommit.generation = ret.latest.generation.toString();
          walMigrationRetirement = Object.freeze({
            publishedGeneration: pub.record.generation.toString(),
            retiredGeneration: ret.latest.generation.toString(),
            committedEnvelopeRef: ret.committedEnvelopeRef,
            bothSlotsLegacyFree: ret.bothSlotsLegacyFree,
            logicalRetirementOnly: true,
            opfsRemovalPhysicalErasureCredit: false,
            closesWasmSign049: false,
            wholeStoreFreshnessBoundary: "WasmSign049WholeStoreFreshnessBoundary",
          });
        }
      }

      return {
        ok: true,
        requestId,
        signature: publicSignature,
        signatureHex: bytesToHex(publicSignature),
        publicKeyHex: effectivePublicKeyHex,
        cleanupReceipt,
        migratedEnvelope,
        walMigrationRetirement,
        artifactKind: wasm.artifactKind,
        custodyMode,
        ephemeralReport,
        walCommit,
        nonUpgradableBoundaries: NON_UPGRADABLE_BOUNDARIES,
      };
    } catch (err) {
      failedBeforeRelease = true;
      publicSignature = null;
      // Ensure host-side zeroing always executes even on trap/error, without ever releasing a signature
      if (!wasm.isDisposed()) {
        try {
          forceHostFullMemoryClear();
        } catch {
          clearRemainingBridgeBuffers();
        }
      } else {
        clearRemainingBridgeBuffers();
      }
      if (rawPrfOutput instanceof Uint8Array && rawPrfOutput.buffer.byteLength > 0) {
        try {
          rawPrfOutput.fill(0);
        } catch {
          // Best-effort raw PRF cleanup on early error
        }
      }
      throw err;
    } finally {
      if (failedBeforeRelease) {
        publicSignature = null;
      }
    }
  };

  if (custodyMode === CustodyMode.PersistentOpfs) {
    if (!wal) {
      throw new SigningError(ErrorCode.ERR_STORAGE_FAILURE, "PersistentOpfs mode requires an OPFS WAL instance", {
        requestId,
      });
    }
    // Hold exclusive Web Lock across WAL Floor/Consent Check -> Key Binding Check -> Reserve -> Secret Ingress -> Sign -> Clear -> Receipt -> Completed Flush
    return wal.withExclusiveVaultLock(async () => {
      let preloadedP256Identity = null;
      let actualKeyBindingDigest = null;
      let walMinEnvelopeVersion = ENVELOPE_SCHEMA_VERSION_V1;

      const effectiveEnvelopeStore = envelopeStore ?? wal._envelopeStore ?? null;

      if (algorithm === KeyAlgorithm.P256Ecdsa) {
        if (!p256HandleStore) {
          throw new SigningError(ErrorCode.ERR_STORAGE_FAILURE, "Missing P-256 IndexedDB handle store", { requestId });
        }
        const stored = await p256HandleStore.getIdentity(vaultId, keyId);
        if (!stored || stored.epoch !== keyEpoch) {
          throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "Stored P-256 handle missing or epoch mismatch", {
            requestId,
          });
        }
        const actualPubBytes = hexToBytes(stored.publicKeyHex, "stored.publicKeyHex");
        actualKeyBindingDigest = bytesToHex(await sha256(actualPubBytes, cryptoObj));
        if (stored.publicKeyDigestHex && stored.publicKeyDigestHex !== actualKeyBindingDigest) {
          throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "Stored P-256 publicKeyDigestHex inconsistent with publicKeyHex", {
            requestId,
          });
        }
        if (keyBindingDigest && keyBindingDigest !== actualKeyBindingDigest) {
          throw new SigningError(ErrorCode.ERR_KEY_MISMATCH, "Caller keyBindingDigest does not match actual stored P-256 key", {
            requestId,
          });
        }
        preloadedP256Identity = stored;
      } else {
        if (!secp256k1Envelope) {
          throw new SigningError(
            ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
            "Persistent secp256k1 signing requires an authenticated envelope",
            { requestId }
          );
        }
        const isDirectPrf = secp256k1Envelope.schemaVersion === ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF;
        if (isDirectPrf) {
          if (!(rawPrfOutput instanceof Uint8Array)) {
            throw new SigningError(
              ErrorCode.ERR_WEBAUTHN_PRF_INVALID,
              "Persistent secp256k1 Direct-PRF v3 signing requires rawPrfOutput",
              { requestId }
            );
          }
          if (
            !verifiedPrfAssertion ||
            typeof verifiedPrfAssertion !== "object" ||
            verifiedPrfAssertion.verified !== true ||
            verifiedPrfAssertion.userPresent !== true ||
            verifiedPrfAssertion.userVerified !== true ||
            (verifiedPrfAssertion.authenticatorKind === "physical" &&
              verifiedPrfAssertion.signatureVerified !== true)
          ) {
            throw new SigningError(
              ErrorCode.ERR_WEBAUTHN_FAILED,
              "Persistent secp256k1 Direct-PRF v3 signing requires verified WebAuthn UP+UV assertion",
              { requestId }
            );
          }
        } else if (!wrappingKey) {
          throw new SigningError(
            ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
            "Persistent secp256k1 signing requires authenticated envelope and non-extractable wrappingKey",
            { requestId }
          );
        }
        validateEnvelopeStructure(secp256k1Envelope, {
          vaultId,
          keyId,
          epoch: keyEpoch,
          algorithm,
          publicKeyHex: publicKeyHex ?? undefined,
          ...(isDirectPrf
            ? {
                signingProfile: profile,
                curve: "secp256k1",
                keySlot: keySlot ?? undefined,
              }
            : {}),
        });

        // SFC-010 / SFC-027 / SFC-037: Authenticate WAL floor, committed ref/digest, and explicit
        // v1 migration consent STRICTLY BEFORE reserving or calling subtle.decrypt (0 decrypt calls!).
        const preRecovered = await wal._recoverLocked({
          envelopeStore: effectiveEnvelopeStore,
          committedEnvelopeRef:
            secp256k1Envelope.schemaVersion === ENVELOPE_SCHEMA_VERSION_V1
              ? undefined
              : committedEnvelopeRef ?? undefined,
          legacyEnvelopeRefToRetire: legacyEnvelopeRef ?? undefined,
        });
        walMinEnvelopeVersion = preRecovered.latest.minEnvelopeVersion;
        await assertEnvelopeAdmittedByWal(preRecovered.latest, secp256k1Envelope, cryptoObj, {
          envelopeRef:
            secp256k1Envelope.schemaVersion === ENVELOPE_SCHEMA_VERSION_V1
              ? undefined
              : committedEnvelopeRef ?? undefined,
        });
        if (secp256k1Envelope.schemaVersion === ENVELOPE_SCHEMA_VERSION_V1) {
          assertExplicitLegacyV1MigrationConsent({
            allowLegacyV1Migration,
            consent: legacyMigrationConsent,
            vaultId,
            keyId,
            epoch: keyEpoch,
            minEnvelopeVersion: walMinEnvelopeVersion,
            v1OpenerCutoffEnforced,
          });
          if (
            !effectiveEnvelopeStore ||
            typeof effectiveEnvelopeStore.stageAndSyncEnvelope !== "function" ||
            typeof effectiveEnvelopeStore.readAndVerifyEnvelope !== "function" ||
            typeof effectiveEnvelopeStore.hasEnvelope !== "function" ||
            typeof effectiveEnvelopeStore.deleteEnvelopeLogical !== "function"
          ) {
            throw new SigningError(
              ErrorCode.ERR_STORAGE_FAILURE,
              "Persistent v1->v2 envelope migration requires a durable envelopeStore",
              { requestId }
            );
          }
        }

        const actualPubBytes = hexToBytes(secp256k1Envelope.publicKeyHex, "secp256k1Envelope.publicKeyHex");
        actualKeyBindingDigest = bytesToHex(await sha256(actualPubBytes, cryptoObj));
        if (keyBindingDigest && keyBindingDigest !== actualKeyBindingDigest) {
          throw new SigningError(
            ErrorCode.ERR_KEY_MISMATCH,
            "Caller keyBindingDigest does not match actual secp256k1 envelope public key",
            { requestId }
          );
        }
      }

      const reserved = await wal.reserveAttemptLocked({
        requestId,
        inputDigest: inputDigestHex,
        keyId,
        epoch: keyEpoch,
        keyBindingDigest: actualKeyBindingDigest,
        envelopeStore: effectiveEnvelopeStore,
      });
      return runCoreAttemptLocked(reserved.record.attemptCounter, null, preloadedP256Identity, walMinEnvelopeVersion);
    });
  }

  // Explicit EphemeralSessionMode: strictly zero OPFS/IndexedDB touch
  const eph = ephemeralCustody ?? new EphemeralSessionCustody(`eph-${workerId}`);
  const ephemeralReport = eph.consumeSingleAttempt(requestId);
  return runCoreAttemptLocked(null, ephemeralReport, null, ENVELOPE_SCHEMA_VERSION_V1);
}

// Explicit crash-atomic v1->v2 envelope migration workflow bound to (vaultId, keyId, epoch)
// under the exclusive WAL lock (SFC-010, SFC-027, SFC-028, SFC-037).
// Checks authenticated WAL floor & explicit consent BEFORE any subtle.decrypt call (0 calls on refusal),
// stages & syncs v2 before publishing the new A/B commitment, and logically retires v1 across both slots.
export async function executeExplicitV1ToV2Migration({
  wal,
  envelopeStore = null,
  v1Envelope,
  wrappingKey,
  vaultId,
  keyId,
  epoch,
  algorithm = undefined,
  publicKeyHex = undefined,
  allowLegacyV1Migration = false,
  legacyMigrationConsent = null,
  v1OpenerCutoffEnforced = false,
  targetEnvelopeRef = "envelope-v2.json",
  legacyEnvelopeRef = null,
  retainedIvs = null,
  retainedSalts = null,
  newWrappingKey = null,
  newSalt = null,
  cryptoObj = globalThis.crypto,
}) {
  if (!wal) {
    throw new SigningError(ErrorCode.ERR_STORAGE_FAILURE, "executeExplicitV1ToV2Migration requires an OpfsDualSlotWal");
  }
  const effectiveEnvelopeStore = envelopeStore ?? wal._envelopeStore ?? null;
  if (
    !effectiveEnvelopeStore ||
    typeof effectiveEnvelopeStore.stageAndSyncEnvelope !== "function" ||
    typeof effectiveEnvelopeStore.readAndVerifyEnvelope !== "function" ||
    typeof effectiveEnvelopeStore.hasEnvelope !== "function" ||
    typeof effectiveEnvelopeStore.deleteEnvelopeLogical !== "function"
  ) {
    throw new SigningError(
      ErrorCode.ERR_STORAGE_FAILURE,
      "executeExplicitV1ToV2Migration requires a durable envelopeStore"
    );
  }
  return wal.withExclusiveVaultLock(async () => {
    const pre = await wal._recoverLocked({
      envelopeStore: effectiveEnvelopeStore,
      committedEnvelopeRef: legacyEnvelopeRef ?? undefined,
      autoRetireLegacy: false,
    });
    if (pre.latest.state === WalRecordState.Revoked) {
      throw new SigningError(ErrorCode.ERR_KEY_REVOKED, "Cannot migrate envelope on revoked key");
    }
    // SFC-010: WAL floor + digest check strictly BEFORE subtle.decrypt!
    await assertEnvelopeAdmittedByWal(pre.latest, v1Envelope, cryptoObj, {
      envelopeRef: legacyEnvelopeRef ?? undefined,
    });
    // SFC-027: Explicit scoped consent check strictly BEFORE subtle.decrypt!
    assertExplicitLegacyV1MigrationConsent({
      allowLegacyV1Migration,
      consent: legacyMigrationConsent,
      vaultId,
      keyId,
      epoch,
      minEnvelopeVersion: pre.latest.minEnvelopeVersion,
      v1OpenerCutoffEnforced,
    });
    const migrated = await migrateSecp256k1EnvelopeV1ToV2({
      envelope: v1Envelope,
      wrappingKey,
      expected: {
        vaultId,
        keyId,
        epoch,
        algorithm,
        publicKeyHex,
      },
      retainedIvs,
      retainedSalts,
      newWrappingKey,
      newSalt,
      minEnvelopeVersion: pre.latest.minEnvelopeVersion,
      v1OpenerCutoffEnforced,
      requireExplicitConsent: true,
      allowLegacyV1Migration,
      legacyMigrationConsent,
      cryptoObj,
    });
    const targetDigest = migrated.envelopeDigest ?? (await computeEnvelopeDigest(migrated.envelope, cryptoObj));
    const resolvedLegacyRef =
      legacyEnvelopeRef ?? pre.latest.legacyEnvelopeRef ?? pre.latest.committedEnvelopeRef ?? "envelope-v1.json";
    const stagedRef = await wal.reserveFreshImmutableEnvelopeRefLocked({
      requestedRef: targetEnvelopeRef,
      envelopeStore: effectiveEnvelopeStore,
      currentState: pre,
      excludedRefs: [resolvedLegacyRef, pre.latest.committedEnvelopeRef, pre.latest.legacyEnvelopeRef],
      epoch: migrated.envelope.epoch,
      targetVersion: migrated.envelope.schemaVersion,
    });
    await effectiveEnvelopeStore.stageAndSyncEnvelope(stagedRef, migrated.envelope, targetDigest, cryptoObj);
    const published = await wal.publishEnvelopeUpgradeLocked({
      targetEnvelope: migrated.envelope,
      targetEnvelopeDigest: targetDigest,
      targetEnvelopeRef: stagedRef,
      envelopeStore: effectiveEnvelopeStore,
    });
    const retired = await wal.retireLegacyAcrossBothSlotsLocked({
      envelopeStore: effectiveEnvelopeStore,
      committedEnvelopeRef: stagedRef,
      legacyEnvelopeRef: resolvedLegacyRef,
    });
    return Object.freeze({
      ok: true,
      envelope: migrated.envelope,
      envelopeDigest: targetDigest,
      committedEnvelopeRef: retired.committedEnvelopeRef,
      migratedFromVersion: ENVELOPE_SCHEMA_VERSION_V1,
      migratedToVersion: ENVELOPE_SCHEMA_VERSION_V2,
      migrationWipeReceipt: migrated.migrationWipeReceipt,
      published,
      retired,
      minEnvelopeVersion: retired.minEnvelopeVersion,
      bothSlotsLegacyFree: retired.bothSlotsLegacyFree,
      logicalRetirementOnly: true,
      opfsRemovalPhysicalErasureCredit: false,
      closesWasmSign048: false,
      closesWasmSign049: false,
      erasureBoundary: NON_UPGRADABLE_BOUNDARIES.erasure_beyond_observed_memory,
      wholeStoreFreshness: NON_UPGRADABLE_BOUNDARIES.whole_store_freshness,
      wholeStoreFreshnessBoundary: "WasmSign049WholeStoreFreshnessBoundary",
      freshnessBoundaryNote: WAL_FRESHNESS_BOUNDARY_NOTE,
    });
  });
}
