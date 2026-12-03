// Single-attempt linear-memory Wasm signing execution engine & cleanup verifier
// (WASM-SIGN-010, 011, 012, 018, 024, 025, 027, 034, 043, 044, 048).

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
  migrateSecp256k1EnvelopeV1ToV2,
  unwrapEnvelopeForWasm,
  validateEnvelopeStructure,
} from "./envelope.mjs";
import {
  generateNonExtractableP256KeyPair,
  signP256PreimageWithWebCrypto,
  verifyP256SignatureWithWebCrypto,
} from "./p256_custody.mjs";
import { EphemeralSessionCustody } from "./opfs_wal.mjs";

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

export function verifyCleanupReceipt(receipt, expected = {}) {
  if (!receipt || typeof receipt !== "object") {
    throw new SigningError(ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED, "Missing CleanupReceipt");
  }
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
  const inv = receipt.memoryBoundaryInventory;
  if (
    !inv ||
    typeof inv !== "object" ||
    Object.prototype.hasOwnProperty.call(inv, "plaintextSecretHeldInJs") ||
    inv.outputGatePassed !== true ||
    inv.preFallbackSecretOr !== 0 ||
    inv.fullMemoryOr !== 0 ||
    inv.authenticatedUnwrapCompletedBeforeUse !== true ||
    typeof inv.scalarPlaintextHeldInJs !== "boolean" ||
    typeof inv.keyEquivalentDekTransitedJs !== "boolean" ||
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
  if (inv.envelopeUnwrapMode === "wasm_in_module_aes256_gcm_unwrap") {
    if (inv.keyEquivalentDekTransitedJs !== true || inv.dekBridgeWipeVerifiedBeforeUnwrap !== true) {
      throw new SigningError(
        ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
        "CleanupReceipt for v2 in-Wasm unwrap must honestly declare keyEquivalentDekTransitedJs=true and verified DEK bridge wipe"
      );
    }
    if (inv.dekResidualBoundary !== "WasmSign048ErasureBoundary") {
      throw new SigningError(
        ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
        "CleanupReceipt for DEK transit must bind residual tracking to WasmSign048ErasureBoundary"
      );
    }
    if (inv.migratedFromEnvelopeVersion === ENVELOPE_SCHEMA_VERSION_V1) {
      if (inv.scalarPlaintextHeldInJs !== true || inv.v1MigrationScalarWipedAndVerified !== true) {
        throw new SigningError(
          ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
          "CleanupReceipt for on-the-fly v1->v2 migration must honestly declare scalarPlaintextHeldInJs=true and verified migration wipe"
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
    if (inv.scalarPlaintextHeldInJs !== false || inv.keyEquivalentDekTransitedJs !== false) {
      throw new SigningError(
        ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
        "CleanupReceipt for non-envelope mode requires scalarPlaintextHeldInJs=false and keyEquivalentDekTransitedJs=false"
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

  const runCoreAttemptLocked = async (reservedCounter, ephemeralReport, preloadedP256Identity = null) => {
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
      let authenticatedUnwrapCompletedBeforeUse = false;
      let scalarPlaintextHeldInJs = false;
      let keyEquivalentDekTransitedJs = false;
      let dekBridgeWipeVerifiedBeforeUnwrap = null;
      let envelopeSchemaVersion = null;
      let migratedFromEnvelopeVersion = null;
      let v1MigrationScalarWipedAndVerified = null;
      let migratedEnvelope = null;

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
          if (!secp256k1Envelope || !wrappingKey) {
            throw new SigningError(
              ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
              "Persistent secp256k1 signing requires authenticated envelope and non-extractable wrappingKey",
              { requestId }
            );
          }
          // Independent fresh 256-byte signing entropy draw
          writeFreshEntropyIntoWasm("signing_entropy_256_bridge", "signing");

          // In-WASM authenticated AES-256-GCM envelope unwrap (`R1-14`, `R2-B01`, `V032-H-036`):
          // 1. If a persisted unchanged v0.3.1 `schemaVersion=1` envelope is supplied, authenticate
          //    all v1 bindings (vaultId/keyId/epoch/algorithm/publicKey/tag) and upgrade to v2 via
          //    `migrateSecp256k1EnvelopeV1ToV2`, wiping the transient v1 scalar immediately with OR
          //    verification and returning `migratedEnvelope` for caller persistence.
          // 2. For v2 envelopes, WebCrypto unwraps ONLY the 32-byte per-envelope DEK into an
          //    inventoried JS Uint8Array bridge; ciphertext, IV, AAD, and DEK enter Wasm linear
          //    memory and the JS DEK bridge is zeroed & OR-verified BEFORE `ws_unwrap_secp256k1_envelope`
          //    authenticates the GCM tag and decrypts plaintext scalar `d` inside Wasm linear memory.
          //    Honest disclosure (`R1-14`): on native v2 signing `scalarPlaintextHeldInJs=false` while
          //    `keyEquivalentDekTransitedJs=true`, with any transient JS/V8/GC residual of the DEK
          //    explicitly tracked under permanent non-upgradable boundary `WasmSign048`.
          envelopeUnwrapMode = "wasm_in_module_aes256_gcm_unwrap";
          authenticatedUnwrapCompletedBeforeUse = false;
          let activeEnvelope = secp256k1Envelope;
          if (activeEnvelope.schemaVersion === ENVELOPE_SCHEMA_VERSION_V1) {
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
              cryptoObj,
            });
            bridgeReceipts.push(migrated.migrationWipeReceipt);
            activeEnvelope = migrated.envelope;
            migratedEnvelope = migrated.envelope;
            migratedFromEnvelopeVersion = ENVELOPE_SCHEMA_VERSION_V1;
            scalarPlaintextHeldInJs = true;
            v1MigrationScalarWipedAndVerified =
              migrated.migrationWipeReceipt.orReduction === 0 &&
              migrated.migrationWipeReceipt.cleared === true;
          }
          envelopeSchemaVersion = activeEnvelope.schemaVersion;
          keyEquivalentDekTransitedJs = true;
          let dekBridge = null;
          let dekWipeReceipt = null;
          let aadLen = 0;
          try {
            const unwrapped = await unwrapEnvelopeForWasm({
              envelope: activeEnvelope,
              wrappingKey,
              expected: {
                vaultId,
                keyId,
                epoch: keyEpoch,
                algorithm,
                publicKeyHex: effectivePublicKeyHex ?? undefined,
              },
              cryptoObj,
            });
            dekBridge = unwrapped.dek;
            aadLen = unwrapped.aad.byteLength;
            const viewEnv = wasm.assertActive();
            viewEnv.set(dekBridge, ABI_CONSTANTS.ENVELOPE_KEY_PTR);
            viewEnv.set(unwrapped.iv, ABI_CONSTANTS.ENVELOPE_IV_PTR);
            viewEnv.set(unwrapped.ciphertext, ABI_CONSTANTS.ENVELOPE_CT_PTR);
            viewEnv.set(unwrapped.aad, ABI_CONSTANTS.ENVELOPE_AAD_PTR);
          } finally {
            if (dekBridge instanceof Uint8Array) {
              dekWipeReceipt = zeroAndVerifyBuffer(dekBridge, "envelope_dek_bridge");
              bridgeReceipts.push(dekWipeReceipt);
              dekBridge = null;
            }
          }
          if (!dekWipeReceipt || dekWipeReceipt.orReduction !== 0 || dekWipeReceipt.cleared !== true) {
            throw new SigningError(
              ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED,
              "Envelope DEK bridge zeroization check failed before in-Wasm unwrap",
              { requestId, details: { dekWipeReceipt } }
            );
          }
          dekBridgeWipeVerifiedBeforeUnwrap = true;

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
      // recording the REAL measured OR reductions and actual observed memory.buffer.byteLength (`B-05`).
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
        envelopeUnwrapMode,
        envelopeSchemaVersion,
        migratedFromEnvelopeVersion,
        authenticatedUnwrapCompletedBeforeUse,
        scalarPlaintextHeldInJs,
        v1MigrationScalarWipedAndVerified,
        keyEquivalentDekTransitedJs,
        dekBridgeWipeVerifiedBeforeUnwrap,
        dekResidualBoundary: keyEquivalentDekTransitedJs ? "WasmSign048ErasureBoundary" : null,
        outputGatePassed:
          preFallbackSecretOr === 0 &&
          fullMemoryOr === 0 &&
          observedMemoryBytes === ABI_CONSTANTS.WASM_MEMORY_BYTES,
        preFallbackSecretOr,
        fullMemoryOr,
        observedBridgeBufferCount: bridgeReceipts.length,
        hostBoundaryNote:
          "Observed zeroization covers the fixed 4 MiB Wasm linear memory (including in-Wasm AES-256-GCM envelope unwrap scratch) and inventoried typed-array bridges; for persistent secp256k1 v2 envelopes the 32-byte per-envelope DEK transits an inventoried JS Uint8Array bridge wiped and OR-verified immediately after copying into Wasm linear memory while plaintext scalar d decrypts strictly inside Wasm; engine/GC/JIT/OS copies of any transited bridge remain non-upgradable per WasmSign048.",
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
        erasureBoundary: NON_UPGRADABLE_BOUNDARIES.erasure_beyond_observed_memory,
      });

      // Step 7 (Persistent mode): Write & flush terminal Completed OPFS WAL record AFTER receipt exists
      let walCommit = null;
      if (custodyMode === CustodyMode.PersistentOpfs) {
        const committed = await wal.commitCompletedLocked({
          requestId,
          inputDigest: inputDigestHex,
          reservedAttemptCounter: reservedCounter,
          cleanupReceipt,
        });
        walCommit = {
          writtenSlot: committed.writtenSlot,
          generation: committed.record.generation.toString(),
          attemptCounter: committed.record.attemptCounter.toString(),
          state: committed.record.state,
        };
      }

      return {
        ok: true,
        requestId,
        signature: publicSignature,
        signatureHex: bytesToHex(publicSignature),
        publicKeyHex: effectivePublicKeyHex,
        cleanupReceipt,
        migratedEnvelope,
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
    // Hold exclusive Web Lock across Key Binding Check -> Reserve -> Secret Ingress -> Sign -> Clear -> Receipt -> Completed Flush -> Handle Close
    return wal.withExclusiveVaultLock(async () => {
      let preloadedP256Identity = null;
      let actualKeyBindingDigest = null;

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
        // Compute actual key binding digest from the actual stored public key material!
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
        if (!secp256k1Envelope || !wrappingKey) {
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
        });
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
      });
      return runCoreAttemptLocked(reserved.record.attemptCounter, null, preloadedP256Identity);
    });
  }

  // Explicit EphemeralSessionMode: strictly zero OPFS/IndexedDB touch
  const eph = ephemeralCustody ?? new EphemeralSessionCustody(`eph-${workerId}`);
  const ephemeralReport = eph.consumeSingleAttempt(requestId);
  return runCoreAttemptLocked(null, ephemeralReport, null);
}
