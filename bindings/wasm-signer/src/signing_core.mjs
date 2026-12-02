// Single-attempt linear-memory Wasm signing execution engine & cleanup verifier
// (WASM-SIGN-010, 011, 012, 018, 024, 025, 027, 034, 043, 044, 048).

import {
  ABI_CONSTANTS,
  CLEANUP_INVENTORY_VERSION,
  CustodyMode,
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
import { instantiatePinnedWasmSigner } from "./wasm_loader.mjs";
import { openSecp256k1Envelope } from "./envelope.mjs";
import {
  generateNonExtractableP256KeyPair,
  signP256PreimageWithWebCrypto,
  verifyP256SignatureWithWebCrypto,
} from "./p256_custody.mjs";
import { EphemeralSessionCustody } from "./opfs_wal.mjs";

function fillGuaranteedNonZeroSentinel(destView, offset, len, cryptoObj) {
  const tmp = new Uint8Array(len);
  cryptoObj.getRandomValues(tmp);
  for (let i = 0; i < len; i += 1) {
    tmp[i] |= 0x01; // guarantee every sentinel byte is non-zero before ws_clear()
  }
  destView.set(tmp, offset);
  tmp.fill(0);
}

function validateFreshEntropy256(entropyBuf) {
  if (!(entropyBuf instanceof Uint8Array) || entropyBuf.byteLength !== ABI_CONSTANTS.ENTROPY_LEN) {
    throw new SigningError(ErrorCode.ERR_ENTROPY_INVALID, "Expected 256 bytes of fresh signing entropy");
  }
  // Check required independent slices: hedging/aux [0..32), r1 [32..48), lambda [48..80), inv mask [112..144), share [144..176)
  const requiredSlices = [
    [0, 32],
    [32, 48],
    [48, 80],
    [112, 144],
    [144, 176],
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
  if (expected.requestId && receipt.requestId !== expected.requestId) {
    throw new SigningError(ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED, "CleanupReceipt requestId mismatch");
  }
  if (expected.wasmSha256 && receipt.wasmSha256 !== expected.wasmSha256) {
    throw new SigningError(ErrorCode.ERR_WASM_MANIFEST_MISMATCH, "CleanupReceipt wasmSha256 mismatch");
  }
  if (expected.workerId && receipt.workerId !== expected.workerId) {
    throw new SigningError(ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED, "CleanupReceipt workerId mismatch");
  }
  return true;
}

export async function executeSingleSigningAttempt({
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
  // Test / fault controls (opt-in negative controls only)
  testFaultInjection = null,
  injectedEntropy256 = null,
  onSimulateDeath = null,
  cryptoObj = globalThis.crypto,
}) {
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

  const useOmittedWipeMutant = testFaultInjection === "omitted_wipe_mutant";
  const wasm = await instantiatePinnedWasmSigner({ useOmittedWipeMutant, cryptoObj });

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

  const runCoreAttemptLocked = async (reservedCounter, ephemeralReport) => {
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

      if (algorithm === KeyAlgorithm.P256Ecdsa) {
        let privateKey;
        if (custodyMode === CustodyMode.PersistentOpfs) {
          if (!p256HandleStore) {
            throw new SigningError(ErrorCode.ERR_STORAGE_FAILURE, "Missing P-256 IndexedDB handle store", { requestId });
          }
          const stored = await p256HandleStore.getIdentity(vaultId, keyId);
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
        const entropyBuf = new Uint8Array(ABI_CONSTANTS.ENTROPY_LEN);
        bridgeBuffers.push({ buf: entropyBuf, label: "entropy_256_bridge" });
        if (injectedEntropy256 !== null) {
          const inj = toUint8Array(injectedEntropy256, "injectedEntropy256");
          if (inj.byteLength !== ABI_CONSTANTS.ENTROPY_LEN) {
            throw new SigningError(ErrorCode.ERR_ENTROPY_INVALID, "Injected entropy length != 256", { requestId });
          }
          entropyBuf.set(inj);
        } else {
          cryptoObj.getRandomValues(entropyBuf);
        }
        if (testFaultInjection !== "allow_zero_entropy_into_wasm") {
          validateFreshEntropy256(entropyBuf);
        }

        const viewNow = wasm.assertActive();
        viewNow.set(entropyBuf, ABI_CONSTANTS.ENTROPY_PTR);
        // Zero entropy bridge immediately after copying into Wasm linear memory
        const entEntry = bridgeBuffers.pop();
        bridgeReceipts.push(zeroAndVerifyBuffer(entEntry.buf, entEntry.label));
        entropyLen = ABI_CONSTANTS.ENTROPY_LEN;

        if (custodyMode === CustodyMode.PersistentOpfs) {
          if (!secp256k1Envelope || !wrappingKey) {
            throw new SigningError(
              ErrorCode.ERR_ENVELOPE_AUTH_FAILED,
              "Persistent secp256k1 signing requires authenticated envelope and non-extractable wrappingKey",
              { requestId }
            );
          }
          const secretBridge = await openSecp256k1Envelope({
            envelope: secp256k1Envelope,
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
          bridgeBuffers.push({ buf: secretBridge, label: "unwrapped_secp256k1_scalar_bridge" });
          const viewSecret = wasm.assertActive();
          viewSecret.set(secretBridge, ABI_CONSTANTS.SECRET_KEY_PTR);
          // Immediately clear and OR-verify unwrapped plaintext bridge buffer BEFORE calling ws_begin
          const secEntry = bridgeBuffers.pop();
          bridgeReceipts.push(zeroAndVerifyBuffer(secEntry.buf, secEntry.label));
          effectivePublicKeyHex = secp256k1Envelope.publicKeyHex;
          pubKeyBytes = hexToBytes(effectivePublicKeyHex, "publicKeyHex");
        } else {
          // Ephemeral secp256k1 keygen directly inside linear memory (zero storage touch)
          const kgRc = wasm.exports.ws_keygen_secp256k1(profileId);
          if (kgRc !== 0) {
            throw wasmCodeToSigningError(kgRc, "ws_keygen_secp256k1");
          }
          const derivedLen = wasm.exports.ws_last_pubkey_len();
          const viewPub = wasm.assertActive();
          pubKeyBytes = new Uint8Array(viewPub.subarray(ABI_CONSTANTS.PUBKEY_OUT_PTR, ABI_CONSTANTS.PUBKEY_OUT_PTR + derivedLen));
          effectivePublicKeyHex = bytesToHex(pubKeyBytes);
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

      // Negative control: worker dies before cleanup acknowledgment
      if (testFaultInjection === "die_before_cleanup") {
        publicSignature = null;
        if (typeof onSimulateDeath === "function") {
          onSimulateDeath();
        }
        throw new SigningError(ErrorCode.ERR_WORKER_DIED, "Simulated worker death before cleanup acknowledgment", {
          requestId,
        });
      }

      // Step 4: Run in-module ws_clear() AND inspect declared secret arena BEFORE host fallback!
      wasm.assertActive();
      const clearRc = wasm.exports.ws_clear();
      if (clearRc !== 0) {
        throw wasmCodeToSigningError(clearRc, "ws_clear");
      }

      const preFallbackView = wasm.assertMemoryStable();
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

      // Step 6: Mint bound CleanupReceipt ONLY after pre-fallback and full-memory OR checks are 0
      cleanupReceipt = Object.freeze({
        inventoryVersion: CLEANUP_INVENTORY_VERSION,
        requestId,
        attemptCounter: reservedCounter !== null ? reservedCounter.toString() : null,
        ephemeralInstanceId: ephemeralReport?.ephemeralInstanceId ?? null,
        workerId,
        wasmSha256: wasm.wasmSha256,
        artifactKind: wasm.artifactKind,
        glueId: "selune-signing-worker-v1",
        memoryBytes: ABI_CONSTANTS.WASM_MEMORY_BYTES,
        preFallbackSecretOr: 0,
        fullMemoryOr: 0,
        bridgeBuffersCleared: bridgeReceipts.length,
        bridgeBufferReceipts: Object.freeze([...bridgeReceipts]),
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
    // Hold exclusive Web Lock across Reserve -> Secret Ingress -> Sign -> Clear -> Receipt -> Completed Flush -> Handle Close
    return wal.withExclusiveVaultLock(async () => {
      const reserved = await wal.reserveAttemptLocked({
        requestId,
        inputDigest: inputDigestHex,
        keyId,
        epoch: keyEpoch,
        keyBindingDigest,
      });
      return runCoreAttemptLocked(reserved.record.attemptCounter, null);
    });
  }

  // Explicit EphemeralSessionMode: strictly zero OPFS/IndexedDB touch
  const eph = ephemeralCustody ?? new EphemeralSessionCustody(`eph-${workerId}`);
  const ephemeralReport = eph.consumeSingleAttempt(requestId);
  return runCoreAttemptLocked(null, ephemeralReport);
}
