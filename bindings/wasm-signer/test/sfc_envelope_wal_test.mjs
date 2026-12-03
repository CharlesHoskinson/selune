#!/usr/bin/env node
// Silverfire v0.4.0 Browser Envelope, Direct-PRF, Synchronous DEK Wipe,
// Migration Consent, WAL Floor & Crash-Atomic Retirement Conformance + Negative-Control Suite
// Covers: SFC-008, SFC-009, SFC-010, SFC-027, SFC-028, SFC-029, SFC-037.

import assert from "node:assert/strict";
import crypto from "node:crypto";
import {
  ABI_CONSTANTS,
  CustodyMode,
  ENVELOPE_SCHEMA_VERSION_V1,
  ENVELOPE_SCHEMA_VERSION_V2,
  ErrorCode,
  KeyAlgorithm,
  NON_UPGRADABLE_BOUNDARIES,
  SigningProfile,
  WrappingMethod,
  bytesToHex,
  hexToBytes,
  orReduceRange,
} from "../src/types.mjs";
import { generateRandomId128, sha256 } from "../src/framing.mjs";
import {
  ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF,
  EnvelopeProfile,
  auditSynchronousDekBridgeGate,
  buildEnvelopeCanonicalAad,
  computeEnvelopeDigest,
  migrateSecp256k1EnvelopeV1ToV2,
  openSecp256k1Envelope,
  sealSecp256k1DirectPrfEnvelope,
  sealSecp256k1Envelope,
  unwrapDirectPrfEnvelopeForWasm,
  unwrapEnvelopeForWasm,
  validateEnvelopeStructure,
} from "../src/envelope.mjs";
import {
  DIRECT_PRF_HKDF_WASM_SHA256,
  WEBAUTHN_FLAG_UP,
  WEBAUTHN_FLAG_UV,
  buildStablePrfEvalInput,
  deriveNonExtractableAesKeyFromPrf,
  runDirectPrfHkdfWasmKat,
  toBase64Url,
  verifyWebAuthnPrfAssertion,
} from "../src/webauthn_prf.mjs";
import {
  InMemoryEnvelopeStore,
  InMemoryExclusiveLockManager,
  InMemoryJournalKeyStore,
  InMemorySlotBackend,
  OpfsDualSlotWal,
  OpfsEnvelopeStore,
  OpfsSyncSlotBackend,
  WAL_SLOT_FILES,
  WalMigrationPhase,
  WalRecordState,
  decodeAndVerifyWalRecord,
} from "../src/opfs_wal.mjs";
import {
  executeExplicitV1ToV2Migration,
  executeSingleSigningAttempt,
  verifyCleanupReceipt,
} from "../src/signing_core.mjs";
import {
  BrowserHardenedWasmSignerController,
  WORKER_ASSET_BUNDLE_SHA256,
  WORKER_ASSET_BUNDLE_TAG,
} from "../src/worker_controller.mjs";
import { IsolationPosture } from "../src/types.mjs";
import { WASM_SHA256 } from "../dist/wasm_bytes.mjs";
import { verifySecp256k1LowSP1363, verifyBip340Schnorr } from "./verify_oracle.mjs";

const TEXT_ENCODER = new TextEncoder();

let passed = 0;
let failed = 0;

async function test(name, fn) {
  try {
    await fn();
    passed += 1;
    console.log(`  PASS ${name}`);
  } catch (err) {
    failed += 1;
    console.error(`  FAIL ${name}:`, err);
    throw err;
  }
}

async function expectErrorCode(fn, expectedCode) {
  let caught = null;
  try {
    await fn();
  } catch (err) {
    caught = err;
  }
  assert.ok(caught, `Expected error ${expectedCode}, but call succeeded`);
  assert.equal(
    caught.code,
    expectedCode,
    `Expected error code ${expectedCode}, got ${String(caught.code)}: ${String(caught.message)}`
  );
  return caught;
}

// Spy SubtleCrypto wrapper to count subtle.decrypt calls and optionally capture decrypted ArrayBuffers.
function createSpyCrypto({ captureDecryptBuffers = false } = {}) {
  let decryptCalls = 0;
  const capturedDecryptBuffers = [];
  const realSubtle = globalThis.crypto.subtle;
  const subtleProxy = new Proxy(realSubtle, {
    get(target, prop, receiver) {
      if (prop === "decrypt") {
        return async function (...args) {
          decryptCalls += 1;
          const buf = await target.decrypt(...args);
          if (captureDecryptBuffers) {
            capturedDecryptBuffers.push(buf);
          }
          return buf;
        };
      }
      const val = Reflect.get(target, prop, receiver);
      return typeof val === "function" ? val.bind(target) : val;
    },
  });
  const cryptoObj = {
    getRandomValues: (arr) => globalThis.crypto.getRandomValues(arr),
    subtle: subtleProxy,
  };
  return {
    cryptoObj,
    get decryptCalls() {
      return decryptCalls;
    },
    resetDecryptCalls() {
      decryptCalls = 0;
    },
    capturedDecryptBuffers,
  };
}

// Build a real ECDSA P-256 signed WebAuthn PRF assertion for physical-route testing.
async function makeSignedWebAuthnAssertion({
  rpId = "signer.selune.local",
  origin = "https://signer.selune.local",
  credentialId = new Uint8Array([0x10, 0x20, 0x30, 0x40, 0x50, 0x60, 0x70, 0x80]),
  prfOutputBytes,
  challenge = crypto.randomBytes(32),
  keyPair = null,
}) {
  const kp =
    keyPair ??
    (await globalThis.crypto.subtle.generateKey(
      { name: "ECDSA", namedCurve: "P-256" },
      false,
      ["sign", "verify"]
    ));
  const clientDataObj = {
    type: "webauthn.get",
    challenge: toBase64Url(challenge),
    origin,
    crossOrigin: false,
  };
  const clientDataJSON = TEXT_ENCODER.encode(JSON.stringify(clientDataObj));
  const rpIdHash = await sha256(TEXT_ENCODER.encode(rpId));
  const authData = new Uint8Array(37);
  authData.set(rpIdHash, 0);
  authData[32] = WEBAUTHN_FLAG_UP | WEBAUTHN_FLAG_UV;
  const clientDataHash = await sha256(clientDataJSON);
  const signedData = new Uint8Array(authData.byteLength + clientDataHash.byteLength);
  signedData.set(authData, 0);
  signedData.set(clientDataHash, authData.byteLength);
  const signature = new Uint8Array(
    await globalThis.crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, kp.privateKey, signedData)
  );
  const assertion = {
    rawId: credentialId,
    response: {
      clientDataJSON,
      authenticatorData: authData,
      signature,
    },
    getClientExtensionResults: () => ({
      prf: {
        results: {
          first: new Uint8Array(prfOutputBytes),
        },
      },
    }),
  };
  const verified = await verifyWebAuthnPrfAssertion({
    assertion,
    expectedRpId: rpId,
    expectedOrigin: origin,
    expectedChallenge: challenge,
    expectedCredentialId: credentialId,
    assertionVerifyKey: kp.publicKey,
    authenticatorKind: "physical",
  });
  return { assertion, verified, keyPair: kp, challenge, credentialId, rpId, origin };
}

// Unchanged v0.3.1 schemaVersion=1 persisted secp256k1 fixture (scalar = 0x27 * 32)
const V031_LEGACY_V1_FIXTURE = Object.freeze({
  schemaVersion: ENVELOPE_SCHEMA_VERSION_V1,
  wrappingMethod: WrappingMethod.WebAuthnPrfV1,
  vaultId: "vault-sfc-v1-legacy",
  keyId: "key-sfc-ecdsa-1",
  epoch: 3,
  algorithm: KeyAlgorithm.Secp256k1Ecdsa,
  kdfParams: null,
  publicKeyHex: "0216345bf831164a03758eaea5e8b66fee2be7710b8f190ee880249032a29ed66e",
  recoveryRoutes: [WrappingMethod.WebAuthnPrfV1],
  saltHex: "41414141414141414141414141414141",
  ivHex: "525252525252525252525252",
});

async function makeV1FixtureWithCiphertext() {
  const scalar = new Uint8Array(32).fill(0x27);
  const { wrappingKey } = await deriveNonExtractableAesKeyFromPrf({
    prfOutput: new Uint8Array(32).fill(0x63),
    salt: hexToBytes(V031_LEGACY_V1_FIXTURE.saltHex),
    vaultId: V031_LEGACY_V1_FIXTURE.vaultId,
    keyId: V031_LEGACY_V1_FIXTURE.keyId,
    epoch: V031_LEGACY_V1_FIXTURE.epoch,
  });
  const canonicalAad = TEXT_ENCODER.encode(
    JSON.stringify({
      domain: "SELUNE-ENVELOPE-AAD-V1",
      schemaVersion: 1,
      wrappingMethod: V031_LEGACY_V1_FIXTURE.wrappingMethod,
      vaultId: V031_LEGACY_V1_FIXTURE.vaultId,
      keyId: V031_LEGACY_V1_FIXTURE.keyId,
      epoch: V031_LEGACY_V1_FIXTURE.epoch,
      algorithm: V031_LEGACY_V1_FIXTURE.algorithm,
      kdfParams: null,
      publicKeyHex: V031_LEGACY_V1_FIXTURE.publicKeyHex,
      recoveryRoutes: V031_LEGACY_V1_FIXTURE.recoveryRoutes,
    })
  );
  const ctBuf = await globalThis.crypto.subtle.encrypt(
    {
      name: "AES-GCM",
      iv: hexToBytes(V031_LEGACY_V1_FIXTURE.ivHex),
      additionalData: canonicalAad,
      tagLength: 128,
    },
    wrappingKey,
    scalar
  );
  const v1Envelope = Object.freeze({
    ...V031_LEGACY_V1_FIXTURE,
    ciphertextHex: bytesToHex(new Uint8Array(ctBuf)),
  });
  return { v1Envelope, wrappingKey, expectedScalar: scalar };
}

console.log("==> Running Silverfire v0.4.0 Cell C07 Envelope/PRF/WAL conformance & negative-control suite");

// ============================================================================
// 1. SFC-029: Synchronous try/finally DEK copy + wipe & negative controls
// ============================================================================
await test("SFC-029: unwrapEnvelopeForWasm synchronous copy + volatile finally wipe, zero DEK return, and negative controls", async () => {
  const scalar = new Uint8Array(32).fill(0x27);
  const pubHex = "0216345bf831164a03758eaea5e8b66fee2be7710b8f190ee880249032a29ed66e";
  const salt = new Uint8Array(16).fill(0x31);
  const { wrappingKey } = await deriveNonExtractableAesKeyFromPrf({
    prfOutput: new Uint8Array(32).fill(0x5a),
    salt,
    vaultId: "vault-sfc029",
    keyId: "key-sfc029",
    epoch: 1,
  });
  const envV2 = await sealSecp256k1Envelope({
    secretScalar32: scalar,
    wrappingKey,
    wrappingMethod: WrappingMethod.WebAuthnPrfV1,
    vaultId: "vault-sfc029",
    keyId: "key-sfc029",
    epoch: 1,
    algorithm: KeyAlgorithm.Secp256k1Ecdsa,
    kdfParams: null,
    publicKeyHex: pubHex,
    salt,
    retainedSalts: new Set(),
    retainedIvs: new Set(),
  });

  // Positive control: synchronous copy into Wasm linear memory + zeroed JS ArrayBuffer + metadata-only return
  const spy = createSpyCrypto({ captureDecryptBuffers: true });
  const wasmMem = new WebAssembly.Memory({
    initial: ABI_CONSTANTS.WASM_MEMORY_PAGES,
    maximum: ABI_CONSTANTS.WASM_MEMORY_PAGES,
    shared: false,
  });
  const wasmView = new Uint8Array(wasmMem.buffer);
  const meta = await unwrapEnvelopeForWasm({
    envelope: envV2,
    wrappingKey,
    wasmMemoryView: wasmView,
    expected: { vaultId: "vault-sfc029", keyId: "key-sfc029", epoch: 1 },
    cryptoObj: spy.cryptoObj,
  });

  assert.equal(spy.decryptCalls, 1);
  assert.equal(spy.capturedDecryptBuffers.length, 1);
  // Captured JS ArrayBuffer returned by subtle.decrypt MUST already be 100% zeroed synchronously!
  const capturedDekView = new Uint8Array(spy.capturedDecryptBuffers[0]);
  assert.equal(orReduceRange(capturedDekView, 0, capturedDekView.byteLength), 0);
  // Wasm linear memory MUST contain the copied non-zero DEK at ENVELOPE_KEY_PTR
  assert.notEqual(orReduceRange(wasmView, ABI_CONSTANTS.ENVELOPE_KEY_PTR, 32), 0);
  // Returned metadata NEVER contains live DEK bytes or any ArrayBufferView
  assert.equal("dek" in meta, false);
  assert.equal("dekBuf" in meta, false);
  assert.equal(meta.synchronousBridgeWipe, true);
  assert.equal(meta.dekWipeReceipt.cleared, true);
  assert.equal(meta.dekWipeReceipt.orReduction, 0);
  assert.equal(meta.closesWasmSign048, false);
  assert.equal(auditSynchronousDekBridgeGate(unwrapEnvelopeForWasm, meta), true);
  wasmView.fill(0);

  // Negative control 1 (SFC-029): thrown error mid-copy MUST still synchronously zero captured DEK & scrub Wasm slot!
  const spyMidFail = createSpyCrypto({ captureDecryptBuffers: true });
  const faultView = new Uint8Array(ABI_CONSTANTS.WASM_MEMORY_BYTES);
  faultView.set = function (src, offset) {
    // Simulate partial write of first 16 bytes, then throw mid-copy!
    Uint8Array.prototype.set.call(this, src.subarray(0, 16), offset);
    throw new Error("injected_mid_copy_fault");
  };
  let midErr = null;
  try {
    await unwrapEnvelopeForWasm({
      envelope: envV2,
      wrappingKey,
      wasmMemoryView: faultView,
      expected: { vaultId: "vault-sfc029", keyId: "key-sfc029", epoch: 1 },
      cryptoObj: spyMidFail.cryptoObj,
    });
  } catch (err) {
    midErr = err;
  }
  assert.ok(midErr && midErr.message.includes("injected_mid_copy_fault"));
  assert.equal(spyMidFail.capturedDecryptBuffers.length, 1);
  const failedCapturedView = new Uint8Array(spyMidFail.capturedDecryptBuffers[0]);
  assert.equal(
    orReduceRange(failedCapturedView, 0, failedCapturedView.byteLength),
    0,
    "Mid-copy fault MUST still wipe JS DEK buffer synchronously in finally"
  );
  assert.equal(
    orReduceRange(faultView, ABI_CONSTANTS.ENVELOPE_KEY_PTR, 32),
    0,
    "Mid-copy fault MUST scrub partial Wasm DEK write"
  );

  // Negative control 2 (SFC-029): injected `await` between DEK receipt and finally wipe MUST fail gate!
  async function mutantInjectedAwait(dekBuf, wasmMemoryView) {
    const dek = new Uint8Array(dekBuf);
    try {
      await Promise.resolve();
      wasmMemoryView.set(dek, 4736);
    } finally {
      dek.fill(0);
      zeroAndVerifyBuffer(dek, "mutant");
    }
    return { synchronousBridgeWipe: true };
  }
  await expectErrorCode(
    async () => auditSynchronousDekBridgeGate(mutantInjectedAwait),
    ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED
  );

  // Negative control 3 (SFC-029): attempted return of live DEK bytes MUST fail gate (static AND runtime)!
  async function mutantReturnDek(dekBuf, wasmMemoryView) {
    const dek = new Uint8Array(dekBuf);
    try {
      wasmMemoryView.set(dek, 4736);
    } finally {
      dek.fill(0);
      zeroAndVerifyBuffer(dek, "mutant");
    }
    return { dek };
  }
  await expectErrorCode(
    async () => auditSynchronousDekBridgeGate(mutantReturnDek),
    ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED
  );
  await expectErrorCode(
    async () => auditSynchronousDekBridgeGate(unwrapEnvelopeForWasm, { ...meta, dek: new Uint8Array(32) }),
    ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED
  );

  // Negative control 4 (SFC-029): injected callback option rejected before decrypt!
  const spyCb = createSpyCrypto();
  await expectErrorCode(
    () =>
      unwrapEnvelopeForWasm({
        envelope: envV2,
        wrappingKey,
        wasmMemoryView: new Uint8Array(ABI_CONSTANTS.WASM_MEMORY_BYTES),
        onDekUnwrapped: () => {},
        cryptoObj: spyCb.cryptoObj,
      }),
    ErrorCode.ERR_INVALID_REQUEST
  );
  assert.equal(spyCb.decryptCalls, 0);
});

// ============================================================================
// 2. SFC-008 & SFC-009: Direct-PRF In-WASM HKDF-SHA256 Profile & WasmSign048 Guard
// ============================================================================
await test("SFC-008: pinned fixed-memory Wasm HKDF-SHA256 kernel passes RFC 5869 KATs 1..3 with zero arena residue", async () => {
  const kat1 = await runDirectPrfHkdfWasmKat({
    ikm: hexToBytes("0b".repeat(22)),
    salt: hexToBytes("000102030405060708090a0b0c"),
    info: hexToBytes("f0f1f2f3f4f5f6f7f8f9"),
  });
  assert.equal(kat1.rc, 0);
  assert.equal(kat1.okmHex, "3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf");
  assert.equal(kat1.scratchOr, 0);
  assert.equal(kat1.postClearOr, 0);
  assert.equal(kat1.hkdfWasmSha256, DIRECT_PRF_HKDF_WASM_SHA256);

  const seq = (start, len) => Uint8Array.from({ length: len }, (_, i) => (start + i) & 0xff);
  const kat2 = await runDirectPrfHkdfWasmKat({
    ikm: seq(0x00, 80),
    salt: seq(0x60, 80),
    info: seq(0xb0, 80),
  });
  assert.equal(kat2.rc, 0);
  assert.equal(kat2.okmHex, "b11e398dc80327a1c8e7f78c596a49344f012eda2d4efad8a050cc4c19afa97c");
  assert.equal(kat2.scratchOr, 0);

  const kat3 = await runDirectPrfHkdfWasmKat({
    ikm: hexToBytes("0b".repeat(22)),
    salt: new Uint8Array(0),
    info: new Uint8Array(0),
  });
  assert.equal(kat3.rc, 0);
  assert.equal(kat3.okmHex, "8da4e775a563c18f715f802a063c5a31b8a11f5c5ee1879ec3454e5f3c738d2d");
  assert.equal(kat3.scratchOr, 0);
});

await test("SFC-008 & SFC-009: Direct-PRF v3 seal -> in-WASM HKDF sign -> oracle verify + substitution & WasmSign048 negative controls", async () => {
  const scalar = new Uint8Array(32).fill(0x27);
  const ecdsaPubHex = "0216345bf831164a03758eaea5e8b66fee2be7710b8f190ee880249032a29ed66e";
  const rawPrfMaster = new Uint8Array(32).fill(0x7c);
  const credId = new Uint8Array([0xaa, 0xbb, 0xcc, 0xdd, 0xee, 0xff, 0x01, 0x02]);
  const keySlot = "slot-0";
  const stableEvalInput = await buildStablePrfEvalInput({ credentialId: credId, keySlot });

  const webAuthnSeal = await makeSignedWebAuthnAssertion({
    credentialId: credId,
    prfOutputBytes: rawPrfMaster,
  });

  const prfForSeal = new Uint8Array(webAuthnSeal.verified.prfOutput);
  const sealed = await sealSecp256k1DirectPrfEnvelope({
    secretScalar32: scalar,
    verifiedAssertion: webAuthnSeal.verified,
    prfOutput: prfForSeal,
    prfEvalInput: stableEvalInput,
    vaultId: "vault-direct-prf",
    keyId: "key-direct-prf-1",
    epoch: 1,
    keySlot,
    signingProfile: SigningProfile.Secp256k1Cip49Digest,
    curve: "secp256k1",
    algorithm: KeyAlgorithm.Secp256k1Ecdsa,
    publicKeyHex: ecdsaPubHex,
    retainedSalts: new Set(),
    retainedIvs: new Set(),
  });
  // Raw PRF input passed to sealer MUST be wiped synchronously!
  assert.equal(orReduceRange(prfForSeal, 0, prfForSeal.byteLength), 0);
  assert.equal(sealed.envelope.schemaVersion, ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF);
  assert.equal(sealed.envelope.envelopeProfile, EnvelopeProfile.DirectPrfHkdfV1);
  assert.equal("wrapIvHex" in sealed.envelope, false);
  assert.equal("wrappedKeyHex" in sealed.envelope, false);
  assert.equal(sealed.rawPrfTransitedJs, true);
  assert.equal(sealed.keyEquivalentDekTransitedJs, true);
  assert.equal(sealed.closesWasmSign048, false);

  // Offline recovery parity check on v3 Direct-PRF envelope
  const openedScalar = await openSecp256k1Envelope({
    envelope: sealed.envelope,
    prfOutput: new Uint8Array(rawPrfMaster),
  });
  assert.equal(bytesToHex(openedScalar), bytesToHex(scalar));

  // Full production signing via executeSingleSigningAttempt + real MoonBit Wasm + WAL!
  const slots = new InMemorySlotBackend();
  const ks = new InMemoryJournalKeyStore();
  const locks = new InMemoryExclusiveLockManager();
  const directEnvStore = new InMemoryEnvelopeStore();
  await directEnvStore.stageAndSyncEnvelope("envelope-v3.json", sealed.envelope, sealed.envelopeDigest);
  const wal = new OpfsDualSlotWal({
    vaultId: "vault-direct-prf",
    slotBackend: slots,
    keyStore: ks,
    locksManager: locks,
    envelopeStore: directEnvStore,
  });
  const pubDigestHex = bytesToHex(await sha256(hexToBytes(ecdsaPubHex)));
  await wal.initializeVault({
    keyId: "key-direct-prf-1",
    epoch: 1,
    keyBindingDigest: pubDigestHex,
    minEnvelopeVersion: ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF,
    committedEnvelopeDigest: sealed.envelopeDigest,
    committedEnvelopeRef: "envelope-v3.json",
    envelopeStore: directEnvStore,
  });

  const webAuthnSign = await makeSignedWebAuthnAssertion({
    credentialId: credId,
    prfOutputBytes: rawPrfMaster,
    keyPair: webAuthnSeal.keyPair,
  });
  const prfForSign = new Uint8Array(webAuthnSign.verified.prfOutput);
  const rawPreimage = TEXT_ENCODER.encode("selune-v040-direct-prf-cip49-preimage");
  const digest32 = await sha256(rawPreimage);
  const digestHex = bytesToHex(digest32);
  const reqId = generateRandomId128();

  const signed = await executeSingleSigningAttempt({
    workerId: "w-sfc008-direct-prf",
    requestId: reqId,
    inputDigestHex: digestHex,
    custodyMode: CustodyMode.PersistentOpfs,
    profile: SigningProfile.Secp256k1Cip49Digest,
    canonicalInputBytes: digest32,
    prehashAuthorized: true,
    keyId: "key-direct-prf-1",
    keyEpoch: 1,
    vaultId: "vault-direct-prf",
    publicKeyHex: ecdsaPubHex,
    keyBindingDigest: pubDigestHex,
    secp256k1Envelope: sealed.envelope,
    rawPrfOutput: prfForSign,
    verifiedPrfAssertion: webAuthnSign.verified,
    prfEvalInput: stableEvalInput,
    keySlot,
    envelopeStore: directEnvStore,
    committedEnvelopeRef: "envelope-v3.json",
    wal,
  });

  assert.equal(signed.ok, true);
  // Raw PRF buffer wiped synchronously before return!
  assert.equal(orReduceRange(prfForSign, 0, prfForSign.byteLength), 0);
  // Independent secp256k1 ECDSA verification!
  assert.equal(verifySecp256k1LowSP1363(hexToBytes(ecdsaPubHex), rawPreimage, signed.signature).ok, true);

  // SFC-008 / SFC-009 Receipt Truth-Table assertions
  const inv = signed.cleanupReceipt.memoryBoundaryInventory;
  assert.equal(inv.envelopeUnwrapMode, "wasm_direct_prf_hkdf_aes256_gcm_unwrap");
  assert.equal(inv.envelopeSchemaVersion, 3);
  assert.equal(inv.envelopeProfile, EnvelopeProfile.DirectPrfHkdfV1);
  assert.equal(inv.inWasmDekDerivationVerified, true);
  assert.equal(inv.rawPrfTransitedJs, true);
  assert.equal(inv.derivedDekHeldInJs, false);
  assert.equal(inv.keyEquivalentDekTransitedJs, true);
  assert.equal(inv.scalarPlaintextHeldInJs, false);
  assert.equal(inv.closesWasmSign048, false);
  assert.equal(inv.narrowsWasmSign048, false);
  assert.equal(inv.erasureBoundary, "NonUpgradableEvidence");
  assert.equal(inv.dekResidualBoundary, "WasmSign048ErasureBoundary");
  assert.equal(inv.directPrfOwnershipInventory.cloneCount, 0);
  assert.equal(inv.directPrfOwnershipInventory.transferCount, 0);
  assert.equal(inv.directPrfOwnershipInventory.observedBufferWipeOnly, true);
  assert.equal(signed.cleanupReceipt.closesWasmSign048, false);
  assert.equal(verifyCleanupReceipt(signed.cleanupReceipt, { requestId: reqId, wasmSha256: WASM_SHA256 }), true);

  // Also test BIP-340 Direct-PRF v3 route end-to-end!
  const bipPubHex = ecdsaPubHex.slice(2); // 32-byte x-only pubkey for 0x02-prefixed point!
  const bipSealed = await sealSecp256k1DirectPrfEnvelope({
    secretScalar32: scalar,
    verifiedAssertion: webAuthnSeal.verified,
    prfOutput: new Uint8Array(rawPrfMaster),
    prfEvalInput: stableEvalInput,
    vaultId: "vault-direct-bip340",
    keyId: "key-direct-bip340",
    epoch: 1,
    keySlot,
    signingProfile: SigningProfile.Bip340Message32,
    curve: "secp256k1",
    algorithm: KeyAlgorithm.Secp256k1Bip340,
    publicKeyHex: bipPubHex,
    retainedSalts: new Set(),
    retainedIvs: new Set(),
  });
  const bipEnvStore = new InMemoryEnvelopeStore();
  await bipEnvStore.stageAndSyncEnvelope("envelope-bip340-v3.json", bipSealed.envelope, bipSealed.envelopeDigest);
  const bipWal = new OpfsDualSlotWal({
    vaultId: "vault-direct-bip340",
    slotBackend: new InMemorySlotBackend(),
    keyStore: ks,
    locksManager: locks,
    envelopeStore: bipEnvStore,
  });
  const bipPubDigest = bytesToHex(await sha256(hexToBytes(bipPubHex)));
  await bipWal.initializeVault({
    keyId: "key-direct-bip340",
    epoch: 1,
    keyBindingDigest: bipPubDigest,
    minEnvelopeVersion: ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF,
    committedEnvelopeDigest: bipSealed.envelopeDigest,
    committedEnvelopeRef: "envelope-bip340-v3.json",
    envelopeStore: bipEnvStore,
  });
  const bipMsg32 = new Uint8Array(32).fill(0x91);
  const bipSigned = await executeSingleSigningAttempt({
    workerId: "w-sfc008-bip340",
    requestId: generateRandomId128(),
    inputDigestHex: bytesToHex(await sha256(bipMsg32)),
    custodyMode: CustodyMode.PersistentOpfs,
    profile: SigningProfile.Bip340Message32,
    canonicalInputBytes: bipMsg32,
    keyId: "key-direct-bip340",
    keyEpoch: 1,
    vaultId: "vault-direct-bip340",
    publicKeyHex: bipPubHex,
    keyBindingDigest: bipPubDigest,
    secp256k1Envelope: bipSealed.envelope,
    rawPrfOutput: new Uint8Array(rawPrfMaster),
    verifiedPrfAssertion: webAuthnSign.verified,
    prfEvalInput: stableEvalInput,
    keySlot,
    envelopeStore: bipEnvStore,
    committedEnvelopeRef: "envelope-bip340-v3.json",
    wal: bipWal,
  });
  assert.equal(bipSigned.ok, true);
  assert.equal(verifyBip340Schnorr(hexToBytes(bipPubHex), bipMsg32, bipSigned.signature).ok, true);
  assert.equal(verifyCleanupReceipt(bipSigned.cleanupReceipt, { wasmSha256: WASM_SHA256 }), true);

  // SFC-008 Negative Controls: wrong credential, wrong origin/RP, swapped slot/profile, route confusion!
  const wrongCredAssertion = await makeSignedWebAuthnAssertion({
    credentialId: new Uint8Array([0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08]),
    prfOutputBytes: rawPrfMaster,
  });
  const tmpMem = new WebAssembly.Memory({ initial: 64, maximum: 64, shared: false });
  await expectErrorCode(
    () =>
      unwrapDirectPrfEnvelopeForWasm({
        envelope: sealed.envelope,
        prfOutput: new Uint8Array(rawPrfMaster),
        verifiedAssertion: wrongCredAssertion.verified,
        wasmMemory: tmpMem,
        wasmMemoryView: new Uint8Array(tmpMem.buffer),
      }),
    ErrorCode.ERR_WEBAUTHN_FAILED
  );
  // Wrong slot binding
  await expectErrorCode(
    () =>
      unwrapDirectPrfEnvelopeForWasm({
        envelope: sealed.envelope,
        prfOutput: new Uint8Array(rawPrfMaster),
        wasmMemory: tmpMem,
        wasmMemoryView: new Uint8Array(tmpMem.buffer),
        expected: { keySlot: "slot-99" },
      }),
    ErrorCode.ERR_ENVELOPE_AUTH_FAILED
  );
  // Wrong signingProfile binding
  await expectErrorCode(
    () =>
      unwrapDirectPrfEnvelopeForWasm({
        envelope: sealed.envelope,
        prfOutput: new Uint8Array(rawPrfMaster),
        wasmMemory: tmpMem,
        wasmMemoryView: new Uint8Array(tmpMem.buffer),
        expected: { signingProfile: SigningProfile.Secp256k1TranscriptStrictDer },
      }),
    ErrorCode.ERR_UNSUPPORTED_PROFILE
  );
  // Route separation: feeding v3 Direct-PRF envelope to v2 wrapped-DEK unwrapEnvelopeForWasm -> REJECTED!
  const { wrappingKey: dummyWrap } = await deriveNonExtractableAesKeyFromPrf({
    prfOutput: new Uint8Array(32).fill(0x42),
    salt: new Uint8Array(16).fill(0x42),
    vaultId: "v",
    keyId: "k",
    epoch: 1,
  });
  await expectErrorCode(
    () =>
      unwrapEnvelopeForWasm({
        envelope: sealed.envelope,
        wrappingKey: dummyWrap,
        wasmMemoryView: new Uint8Array(tmpMem.buffer),
      }),
    ErrorCode.ERR_ENVELOPE_MALFORMED
  );

  // SFC-009 Permanent WasmSign048 Guard Negative Controls on verifyCleanupReceipt:
  // (a) Claiming in-WASM derivation removes JS key-equivalent transit (`keyEquivalentDekTransitedJs: false`) -> REJECTED!
  await expectErrorCode(
    async () =>
      verifyCleanupReceipt({
        ...signed.cleanupReceipt,
        memoryBoundaryInventory: {
          ...inv,
          keyEquivalentDekTransitedJs: false,
          routeDisclosure: { ...inv.routeDisclosure, keyEquivalentDekTransitedJs: false },
        },
      }),
    ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED
  );
  // (b) Hiding raw PRF transit (`rawPrfTransitedJs: false`) on Direct-PRF route -> REJECTED!
  await expectErrorCode(
    async () =>
      verifyCleanupReceipt({
        ...signed.cleanupReceipt,
        memoryBoundaryInventory: {
          ...inv,
          rawPrfTransitedJs: false,
          routeDisclosure: { ...inv.routeDisclosure, rawPrfTransitedJs: false },
        },
      }),
    ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED
  );
  // (c) Claiming closure or narrowing of WasmSign048 -> REJECTED!
  await expectErrorCode(
    async () => verifyCleanupReceipt({ ...signed.cleanupReceipt, closesWasmSign048: true }),
    ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED
  );
  await expectErrorCode(
    async () =>
      verifyCleanupReceipt({
        ...signed.cleanupReceipt,
        memoryBoundaryInventory: { ...inv, narrowsWasmSign048: true },
      }),
    ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED
  );
  await expectErrorCode(
    async () =>
      verifyCleanupReceipt({
        ...signed.cleanupReceipt,
        closes: ["WasmSign048ErasureBoundary"],
      }),
    ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED
  );
  await expectErrorCode(
    async () =>
      verifyCleanupReceipt({
        ...signed.cleanupReceipt,
        upgrades: ["WasmSign049WholeStoreFreshnessBoundary"],
      }),
    ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED
  );
  await expectErrorCode(
    async () =>
      verifyCleanupReceipt({
        ...signed.cleanupReceipt,
        promotesToConstantTimeProof: true,
      }),
    ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED
  );
});

// ============================================================================
// 3. SFC-027 & SFC-010: Default-OFF Migration Consent & WAL Version Floor (0 decrypt calls!)
// ============================================================================
await test("SFC-027 & SFC-010: default allowLegacyV1Migration=false, scoped consent, and WAL v2 floor reject v1 with 0 subtle.decrypt calls", async () => {
  const { v1Envelope, wrappingKey } = await makeV1FixtureWithCiphertext();
  const spy = createSpyCrypto();
  const slots = new InMemorySlotBackend();
  const ks = new InMemoryJournalKeyStore();
  const locks = new InMemoryExclusiveLockManager();
  const envStore = new InMemoryEnvelopeStore();
  const wal = new OpfsDualSlotWal({
    vaultId: v1Envelope.vaultId,
    slotBackend: slots,
    keyStore: ks,
    locksManager: locks,
    cryptoObj: spy.cryptoObj,
  });
  const pubDigest = bytesToHex(await sha256(hexToBytes(v1Envelope.publicKeyHex)));
  const v1Digest = await computeEnvelopeDigest(v1Envelope);
  await envStore.stageAndSyncEnvelope("envelope-v1.json", v1Envelope, v1Digest);
  await wal.initializeVault({
    keyId: v1Envelope.keyId,
    epoch: v1Envelope.epoch,
    keyBindingDigest: pubDigest,
    minEnvelopeVersion: ENVELOPE_SCHEMA_VERSION_V1,
    committedEnvelopeDigest: v1Digest,
    legacyEnvelopeRef: "envelope-v1.json",
  });

  const msgPreimage = TEXT_ENCODER.encode("selune-v040-sfc010-v2-verify");
  const msg32 = await sha256(msgPreimage);
  const msgDigestHex = bytesToHex(msg32);
  const baseSignOpts = {
    workerId: "w-sfc027",
    inputDigestHex: msgDigestHex,
    custodyMode: CustodyMode.PersistentOpfs,
    profile: SigningProfile.Secp256k1Cip49Digest,
    canonicalInputBytes: msg32,
    prehashAuthorized: true,
    keyId: v1Envelope.keyId,
    keyEpoch: v1Envelope.epoch,
    vaultId: v1Envelope.vaultId,
    publicKeyHex: v1Envelope.publicKeyHex,
    keyBindingDigest: pubDigest,
    secp256k1Envelope: v1Envelope,
    wrappingKey,
    wal,
    envelopeStore: envStore,
    committedEnvelopeRef: "envelope-v1.json",
    cryptoObj: spy.cryptoObj,
  };

  // (a) Default route (allowLegacyV1Migration omitted -> false): MUST reject with ZERO subtle.decrypt calls!
  spy.resetDecryptCalls();
  await expectErrorCode(
    () => executeSingleSigningAttempt({ ...baseSignOpts, requestId: generateRandomId128() }),
    ErrorCode.ERR_ENVELOPE_AUTH_FAILED
  );
  assert.equal(spy.decryptCalls, 0, "Default route must produce 0 subtle.decrypt calls on v1 envelope");

  // (b) allowLegacyV1Migration=true without consent object -> 0 subtle.decrypt calls!
  spy.resetDecryptCalls();
  await expectErrorCode(
    () =>
      executeSingleSigningAttempt({
        ...baseSignOpts,
        requestId: generateRandomId128(),
        allowLegacyV1Migration: true,
      }),
    ErrorCode.ERR_ENVELOPE_AUTH_FAILED
  );
  assert.equal(spy.decryptCalls, 0);

  // (c) Wrong vaultId / keyId / old epoch in consent -> 0 subtle.decrypt calls!
  spy.resetDecryptCalls();
  await expectErrorCode(
    () =>
      executeSingleSigningAttempt({
        ...baseSignOpts,
        requestId: generateRandomId128(),
        allowLegacyV1Migration: true,
        legacyMigrationConsent: {
          explicitMigration: true,
          vaultId: "wrong-vault",
          keyId: v1Envelope.keyId,
          epoch: v1Envelope.epoch,
        },
      }),
    ErrorCode.ERR_ENVELOPE_AUTH_FAILED
  );
  assert.equal(spy.decryptCalls, 0);

  spy.resetDecryptCalls();
  await expectErrorCode(
    () =>
      executeSingleSigningAttempt({
        ...baseSignOpts,
        requestId: generateRandomId128(),
        allowLegacyV1Migration: true,
        legacyMigrationConsent: {
          explicitMigration: true,
          vaultId: v1Envelope.vaultId,
          keyId: v1Envelope.keyId,
          epoch: v1Envelope.epoch - 1, // old epoch!
        },
      }),
    ErrorCode.ERR_EPOCH_MISMATCH
  );
  assert.equal(spy.decryptCalls, 0);

  // (d) Cutoff enforced even with valid consent -> 0 subtle.decrypt calls!
  const validConsent = {
    explicitMigration: true,
    vaultId: v1Envelope.vaultId,
    keyId: v1Envelope.keyId,
    epoch: v1Envelope.epoch,
  };
  spy.resetDecryptCalls();
  await expectErrorCode(
    () =>
      executeExplicitV1ToV2Migration({
        wal,
        envelopeStore: envStore,
        v1Envelope,
        wrappingKey,
        vaultId: v1Envelope.vaultId,
        keyId: v1Envelope.keyId,
        epoch: v1Envelope.epoch,
        allowLegacyV1Migration: true,
        legacyMigrationConsent: validConsent,
        v1OpenerCutoffEnforced: true,
        cryptoObj: spy.cryptoObj,
      }),
    ErrorCode.ERR_ENVELOPE_AUTH_FAILED
  );
  assert.equal(spy.decryptCalls, 0);

  // (e) Explicit consented v1 -> v2 migration succeeds, raises WAL floor to 2, and retires v1 across both slots!
  const migResult = await executeExplicitV1ToV2Migration({
    wal,
    envelopeStore: envStore,
    v1Envelope,
    wrappingKey,
    vaultId: v1Envelope.vaultId,
    keyId: v1Envelope.keyId,
    epoch: v1Envelope.epoch,
    allowLegacyV1Migration: true,
    legacyMigrationConsent: validConsent,
    cryptoObj: spy.cryptoObj,
  });
  assert.equal(migResult.ok, true);
  assert.equal(migResult.minEnvelopeVersion, ENVELOPE_SCHEMA_VERSION_V2);
  assert.equal(migResult.bothSlotsLegacyFree, true);
  assert.equal(migResult.logicalRetirementOnly, true);
  assert.equal(migResult.opfsRemovalPhysicalErasureCredit, false);
  assert.equal(migResult.closesWasmSign048, false);
  assert.equal(migResult.closesWasmSign049, false);
  assert.equal(migResult.wholeStoreFreshness, NON_UPGRADABLE_BOUNDARIES.whole_store_freshness);
  assert.equal(await envStore.hasEnvelope("envelope-v1.json"), false);
  assert.equal(await envStore.hasEnvelope("envelope-v2.json"), true);

  // (f) SFC-010: v1 replay AFTER committed v2 upgrade produces ZERO subtle.decrypt calls EVEN WITH valid consent!
  spy.resetDecryptCalls();
  await expectErrorCode(
    () =>
      executeSingleSigningAttempt({
        ...baseSignOpts,
        requestId: generateRandomId128(),
        committedEnvelopeRef: "envelope-v2.json",
        allowLegacyV1Migration: true,
        legacyMigrationConsent: validConsent,
      }),
    ErrorCode.ERR_ENVELOPE_AUTH_FAILED
  );
  assert.equal(spy.decryptCalls, 0, "SFC-010 violation: v1 replay after v2 commit MUST produce 0 subtle.decrypt calls");

  // (g) Different v2 envelope with wrong digest rejected before decrypt (0 decrypt calls)!
  const wrongV2 = await sealSecp256k1Envelope({
    secretScalar32: new Uint8Array(32).fill(0x27),
    wrappingKey,
    wrappingMethod: WrappingMethod.WebAuthnPrfV1,
    vaultId: v1Envelope.vaultId,
    keyId: v1Envelope.keyId,
    epoch: v1Envelope.epoch,
    algorithm: v1Envelope.algorithm,
    kdfParams: null,
    publicKeyHex: v1Envelope.publicKeyHex,
    retainedSalts: new Set(),
    retainedIvs: new Set(),
  });
  spy.resetDecryptCalls();
  await expectErrorCode(
    () =>
      executeSingleSigningAttempt({
        ...baseSignOpts,
        requestId: generateRandomId128(),
        secp256k1Envelope: wrongV2,
        committedEnvelopeRef: "envelope-v2.json",
      }),
    ErrorCode.ERR_ENVELOPE_AUTH_FAILED
  );
  assert.equal(spy.decryptCalls, 0, "Uncommitted v2 envelope digest mismatch MUST produce 0 subtle.decrypt calls");

  // (h) Committed v2 envelope signs cleanly and verifies against secp256k1 oracle!
  const v2Sign = await executeSingleSigningAttempt({
    ...baseSignOpts,
    requestId: generateRandomId128(),
    secp256k1Envelope: migResult.envelope,
    committedEnvelopeRef: "envelope-v2.json",
  });
  assert.equal(v2Sign.ok, true);
  assert.equal(verifySecp256k1LowSP1363(hexToBytes(v1Envelope.publicKeyHex), msgPreimage, v2Sign.signature).ok, true);
  assert.equal(verifyCleanupReceipt(v2Sign.cleanupReceipt, { wasmSha256: WASM_SHA256 }), true);
});

// ============================================================================
// 4. SFC-028 & SFC-037: Crash-Atomic WAL A/B Interleavings, Idempotent Retirement,
//    Corrupt-Pair Fencing, and Permanent WasmSign049 Disclosure
// ============================================================================
await test("SFC-028 & SFC-037: crash-boundary replay (pre-publish, post-publish/pre-retire, torn retirement, corrupt pair fence, WasmSign049)", async () => {
  const { v1Envelope, wrappingKey } = await makeV1FixtureWithCiphertext();
  const spy = createSpyCrypto();
  const slots = new InMemorySlotBackend();
  const ks = new InMemoryJournalKeyStore();
  const locks = new InMemoryExclusiveLockManager();
  const envStore = new InMemoryEnvelopeStore();
  const wal = new OpfsDualSlotWal({
    vaultId: v1Envelope.vaultId,
    slotBackend: slots,
    keyStore: ks,
    locksManager: locks,
    cryptoObj: spy.cryptoObj,
  });
  const pubDigest = bytesToHex(await sha256(hexToBytes(v1Envelope.publicKeyHex)));
  const v1Digest = await computeEnvelopeDigest(v1Envelope);
  await envStore.stageAndSyncEnvelope("envelope-v1.json", v1Envelope, v1Digest);
  await wal.initializeVault({
    keyId: v1Envelope.keyId,
    epoch: v1Envelope.epoch,
    keyBindingDigest: pubDigest,
    minEnvelopeVersion: ENVELOPE_SCHEMA_VERSION_V1,
    committedEnvelopeDigest: v1Digest,
    legacyEnvelopeRef: "envelope-v1.json",
  });

  // Prepare migrated v2 envelope (do NOT stage yet!) with explicit scoped consent
  const migrated = await migrateSecp256k1EnvelopeV1ToV2({
    envelope: v1Envelope,
    wrappingKey,
    allowLegacyV1Migration: true,
    legacyMigrationConsent: {
      explicitMigration: true,
      vaultId: v1Envelope.vaultId,
      keyId: v1Envelope.keyId,
      epoch: v1Envelope.epoch,
    },
    expected: { vaultId: v1Envelope.vaultId, keyId: v1Envelope.keyId, epoch: v1Envelope.epoch },
  });

  // Negative control (SFC-028): publishing WAL commit BEFORE staging v2 MUST fail closed!
  await expectErrorCode(
    () =>
      wal.withExclusiveVaultLock(() =>
        wal.publishEnvelopeUpgradeLocked({
          targetEnvelope: migrated.envelope,
          targetEnvelopeDigest: migrated.envelopeDigest,
          targetEnvelopeRef: "envelope-v2.json",
          envelopeStore: envStore,
        })
      ),
    ErrorCode.ERR_STORAGE_FAILURE
  );

  // Crash Boundary 1: stage & sync v2, crash BEFORE WAL publish -> recovery preserves precommit v1 state!
  await envStore.stageAndSyncEnvelope("envelope-v2.json", migrated.envelope, migrated.envelopeDigest);
  const preCommitRec = await wal.recover({
    envelopeStore: envStore,
    committedEnvelopeRef: "envelope-v1.json",
  });
  assert.equal(preCommitRec.minEnvelopeVersion, ENVELOPE_SCHEMA_VERSION_V1);
  assert.equal(preCommitRec.committedEnvelopeDigest, v1Digest);
  assert.equal(preCommitRec.latest.generation, 1n);
  assert.equal(await envStore.hasEnvelope("envelope-v1.json"), true);

  // Crash Boundary 2: publish WAL commit (gen=2 in Slot B), then CRASH BEFORE deleting v1 or overwriting Slot A!
  const published = await wal.withExclusiveVaultLock(() =>
    wal.publishEnvelopeUpgradeLocked({
      targetEnvelope: migrated.envelope,
      targetEnvelopeDigest: migrated.envelopeDigest,
      targetEnvelopeRef: "envelope-v2.json",
      envelopeStore: envStore,
    })
  );
  assert.equal(published.writtenSlot, "B");
  assert.equal(published.record.generation, 2n);
  assert.equal(published.record.minEnvelopeVersion, ENVELOPE_SCHEMA_VERSION_V2);
  assert.equal(published.record.migrationPhase, WalMigrationPhase.CommittedPendingRetirement);
  assert.equal(published.record.legacyRetired, false);
  // Confirm Slot A still holds pre-crash gen=1 with legacyEnvelopeRef, and v1 file still exists!
  const macKey = await ks.getKey(v1Envelope.vaultId);
  const rawSlotABeforeCrashRec = await decodeAndVerifyWalRecord(await slots.readSlot("A"), macKey);
  assert.equal(rawSlotABeforeCrashRec.record.generation, 1n);
  assert.equal(rawSlotABeforeCrashRec.record.minEnvelopeVersion, 1);
  assert.equal(rawSlotABeforeCrashRec.record.legacyEnvelopeRef, "envelope-v1.json");
  assert.equal(await envStore.hasEnvelope("envelope-v1.json"), true);

  // Negative control (SFC-037): Crash AFTER publish and BEFORE deletion, then replay old v1 -> 0 decrypt calls!
  const replayDigestHex = bytesToHex(await sha256(new Uint8Array(32).fill(0x12)));
  spy.resetDecryptCalls();
  await expectErrorCode(
    () =>
      executeSingleSigningAttempt({
        workerId: "w-sfc037-crash-replay",
        requestId: generateRandomId128(),
        inputDigestHex: replayDigestHex,
        custodyMode: CustodyMode.PersistentOpfs,
        profile: SigningProfile.Secp256k1Cip49Digest,
        canonicalInputBytes: new Uint8Array(32).fill(0x12),
        prehashAuthorized: true,
        keyId: v1Envelope.keyId,
        keyEpoch: v1Envelope.epoch,
        vaultId: v1Envelope.vaultId,
        publicKeyHex: v1Envelope.publicKeyHex,
        keyBindingDigest: pubDigest,
        secp256k1Envelope: v1Envelope,
        wrappingKey,
        allowLegacyV1Migration: true,
        legacyMigrationConsent: {
          explicitMigration: true,
          vaultId: v1Envelope.vaultId,
          keyId: v1Envelope.keyId,
          epoch: v1Envelope.epoch,
        },
        wal,
        envelopeStore: envStore,
        committedEnvelopeRef: "envelope-v2.json",
        cryptoObj: spy.cryptoObj,
      }),
    ErrorCode.ERR_ENVELOPE_AUTH_FAILED
  );
  assert.equal(spy.decryptCalls, 0, "SFC-037: v1 opener MUST be unreachable after post-publish crash");

  // Crash Boundary 3: Crash DURING retirement write (torn inactive slot A), then recover again cleanly!
  // Re-create a fresh crash-after-publish state to test torn retirement cleanly.
  const slotsTorn = new InMemorySlotBackend();
  const envStoreTorn = new InMemoryEnvelopeStore();
  const walTorn = new OpfsDualSlotWal({
    vaultId: "vault-sfc037-torn",
    slotBackend: slotsTorn,
    keyStore: ks,
    locksManager: locks,
  });
  const tornV1 = { ...v1Envelope, vaultId: "vault-sfc037-torn" };
  const tornV2 = { ...migrated.envelope, vaultId: "vault-sfc037-torn" };
  const tornV1Dig = await computeEnvelopeDigest(tornV1);
  const tornV2Dig = await computeEnvelopeDigest(tornV2);
  await envStoreTorn.stageAndSyncEnvelope("envelope-v1.json", tornV1, tornV1Dig);
  await envStoreTorn.stageAndSyncEnvelope("envelope-v2.json", tornV2, tornV2Dig);
  await walTorn.initializeVault({
    keyId: tornV1.keyId,
    epoch: tornV1.epoch,
    keyBindingDigest: pubDigest,
    minEnvelopeVersion: 1,
    committedEnvelopeDigest: tornV1Dig,
    legacyEnvelopeRef: "envelope-v1.json",
  });
  await walTorn.withExclusiveVaultLock(() =>
    walTorn.publishEnvelopeUpgradeLocked({
      targetEnvelope: tornV2,
      targetEnvelopeDigest: tornV2Dig,
      targetEnvelopeRef: "envelope-v2.json",
      envelopeStore: envStoreTorn,
    })
  );
  // Inject flush failure on retirement write into Slot A (leaves Slot A torn, Slot B gen=2 intact!)
  slotsTorn.failNextFlush = true;
  await expectErrorCode(
    () => walTorn.recover({ envelopeStore: envStoreTorn }),
    ErrorCode.ERR_STORAGE_FAILURE
  );
  // Next recovery recovers from torn inactive slot and completes retirement idempotently!
  const tornRec1 = await walTorn.recover({ envelopeStore: envStoreTorn });
  assert.equal(tornRec1.recoveredFromTornInactiveSlot, true);
  assert.equal(tornRec1.retirementPerformed, true);
  assert.equal(tornRec1.bothSlotsLegacyFree, true);
  assert.equal(tornRec1.latest.generation, 3n);
  assert.equal(tornRec1.latest.legacyRetired, true);
  assert.equal(tornRec1.latest.migrationPhase, WalMigrationPhase.Retired);
  assert.equal(await envStoreTorn.hasEnvelope("envelope-v1.json"), false);
  // Verify BOTH slots A and B are free of v1 floor / legacyEnvelopeRef!
  const macKeyTorn = await ks.getKey("vault-sfc037-torn");
  const decATorn = await decodeAndVerifyWalRecord(await slotsTorn.readSlot("A"), macKeyTorn);
  const decBTorn = await decodeAndVerifyWalRecord(await slotsTorn.readSlot("B"), macKeyTorn);
  assert.equal(decATorn.status, "valid");
  assert.equal(decBTorn.status, "valid");
  assert.ok(decATorn.record.minEnvelopeVersion >= 2 && decATorn.record.legacyEnvelopeRef === null);
  assert.ok(decBTorn.record.minEnvelopeVersion >= 2 && decBTorn.record.legacyEnvelopeRef === null);

  // Repeated recovery is strictly idempotent (zero extra writes, generation stays 3)!
  const flushCountBefore = slotsTorn.flushCount;
  const tornRec2 = await walTorn.recover({ envelopeStore: envStoreTorn });
  assert.equal(tornRec2.retirementPerformed, false);
  assert.equal(tornRec2.bothSlotsLegacyFree, true);
  assert.equal(tornRec2.latest.generation, 3n);
  assert.equal(slotsTorn.flushCount, flushCountBefore);
  assert.equal(tornRec2.logicalRetirementOnly, true);
  assert.equal(tornRec2.opfsRemovalPhysicalErasureCredit, false);
  assert.equal(tornRec2.wholeStoreFreshness, "NonUpgradableEvidence");
  assert.equal(tornRec2.wholeStoreFreshnessBoundary, "WasmSign049WholeStoreFreshnessBoundary");
  assert.equal(tornRec2.closesWasmSign049, false);

  // Crash Boundary 4: Corrupt or missing committed v2 pair FENCES the vault!
  envStoreTorn.corruptRawEnvelope("envelope-v2.json", TEXT_ENCODER.encode("{corrupt"));
  await expectErrorCode(
    () => walTorn.recover({ envelopeStore: envStoreTorn }),
    ErrorCode.ERR_VAULT_FENCED
  );
  assert.equal(walTorn.fenced, true);

  // Crash Boundary 5: Deleted WAL slots fence the current WAL instance & stay documented under WasmSign049!
  const slotsDel = new InMemorySlotBackend();
  const walDel = new OpfsDualSlotWal({
    vaultId: "vault-sfc037-delwal",
    slotBackend: slotsDel,
    keyStore: ks,
    locksManager: locks,
  });
  await walDel.initializeVault({
    keyId: "k-del",
    epoch: 1,
    keyBindingDigest: pubDigest,
    minEnvelopeVersion: 2,
    committedEnvelopeDigest: tornV2Dig,
    committedEnvelopeRef: "envelope-v2.json",
  });
  slotsDel.injectRawSlot("A", new Uint8Array(0));
  slotsDel.injectRawSlot("B", new Uint8Array(0));
  await expectErrorCode(() => walDel.recover(), ErrorCode.ERR_WAL_CORRUPT);
  assert.equal(walDel.fenced, true);
});

// ============================================================================
// 5. SFC-008 & SFC-009: End-to-End Shipped Dedicated Worker Direct-PRF v3 Enrollment + Signing + Cleanup
// ============================================================================
let globalMockWorkerRunCounter = 0;

function createMockBrowserOriginEnv() {
  const opfsRoot = new Map();
  const idbStores = new Map();
  const locks = new InMemoryExclusiveLockManager();

  const makeDirHandle = (dirMap) => ({
    async getDirectoryHandle(name, { create = false } = {}) {
      if (!dirMap.has(name)) {
        if (!create) throw new Error(`Missing directory ${name}`);
        dirMap.set(name, { kind: "dir", entries: new Map() });
      }
      const entry = dirMap.get(name);
      if (entry.kind !== "dir") throw new Error(`${name} is not a directory`);
      return makeDirHandle(entry.entries);
    },
    async getFileHandle(name, { create = false } = {}) {
      if (!dirMap.has(name)) {
        if (!create) throw new Error(`Missing file ${name}`);
        dirMap.set(name, { kind: "file", bytes: new Uint8Array(0) });
      }
      const entry = dirMap.get(name);
      if (entry.kind !== "file") throw new Error(`${name} is not a file`);
      return {
        async createSyncAccessHandle() {
          return {
            async getSize() {
              return entry.bytes.byteLength;
            },
            async read(buf, { at = 0 } = {}) {
              const slice = entry.bytes.subarray(at, at + buf.byteLength);
              buf.set(slice, 0);
              return slice.byteLength;
            },
            async write(buf, { at = 0 } = {}) {
              const src = buf instanceof Uint8Array ? buf : new Uint8Array(buf);
              const end = at + src.byteLength;
              const next = new Uint8Array(Math.max(entry.bytes.byteLength, end));
              next.set(entry.bytes, 0);
              next.set(src, at);
              entry.bytes = next;
              return src.byteLength;
            },
            async truncate(size) {
              const next = new Uint8Array(size);
              next.set(entry.bytes.subarray(0, Math.min(size, entry.bytes.byteLength)), 0);
              entry.bytes = next;
            },
            flush() {
              return undefined;
            },
            async close() {
              return undefined;
            },
          };
        },
      };
    },
    async removeEntry(name) {
      if (!dirMap.has(name)) throw new Error(`Missing entry ${name}`);
      dirMap.delete(name);
    },
  });

  const storage = {
    async getDirectory() {
      return makeDirHandle(opfsRoot);
    },
  };

  const indexedDB = {
    open(dbName) {
      const req = { result: null, onupgradeneeded: null, onsuccess: null, onerror: null };
      queueMicrotask(() => {
        if (!idbStores.has(dbName)) {
          idbStores.set(dbName, new Map());
        }
        const storesMap = idbStores.get(dbName);
        const db = {
          objectStoreNames: {
            contains: (s) => storesMap.has(s),
          },
          createObjectStore(s) {
            if (!storesMap.has(s)) storesMap.set(s, new Map());
            return storesMap.get(s);
          },
          transaction(storeName) {
            const store = storesMap.get(storeName) ?? new Map();
            storesMap.set(storeName, store);
            const tx = {
              oncomplete: null,
              onerror: null,
              onabort: null,
              objectStore() {
                return {
                  get(key) {
                    const r = { result: undefined, onsuccess: null, onerror: null };
                    queueMicrotask(() => {
                      r.result = store.get(key);
                      r.onsuccess?.();
                    });
                    return r;
                  },
                  put(val, key) {
                    store.set(key, val);
                    queueMicrotask(() => tx.oncomplete?.());
                  },
                  delete(key) {
                    store.delete(key);
                    queueMicrotask(() => tx.oncomplete?.());
                  },
                };
              },
            };
            return tx;
          },
          close() {},
        };
        req.result = db;
        req.onupgradeneeded?.();
        req.onsuccess?.();
      });
      return req;
    },
  };

  const workerScriptBaseUrl = new URL("../src/signing_worker.mjs", import.meta.url).href;

  class MockDedicatedSigningWorker {
    constructor(url) {
      this._url = url instanceof URL ? url.href : String(url);
      this._listeners = { message: new Set(), error: new Set() };
      this._terminated = false;
      this._onWorkerMessage = null;
      this._ready = this._boot();
    }

    async _boot() {
      globalMockWorkerRunCounter += 1;
      const runId = globalMockWorkerRunCounter;
      const prevSelf = globalThis.self;
      const workerSelf = {
        crypto: globalThis.crypto,
        isSecureContext: true,
        crossOriginIsolated: true,
        location: { href: this._url },
        navigator: { storage, locks },
        indexedDB,
        addEventListener: (type, fn) => {
          if (type === "message") this._onWorkerMessage = fn;
        },
        postMessage: (data) => {
          if (this._terminated) return;
          const cloned = structuredClone(data);
          queueMicrotask(() => {
            if (this._terminated) return;
            for (const fn of this._listeners.message) {
              fn({ data: cloned });
            }
          });
        },
      };
      globalThis.self = workerSelf;
      try {
        await import(`${workerScriptBaseUrl}?directPrfRun=${runId}`);
      } finally {
        globalThis.self = prevSelf;
      }
      this._workerSelf = workerSelf;
    }

    addEventListener(type, fn) {
      this._listeners[type]?.add(fn);
    }

    removeEventListener(type, fn) {
      this._listeners[type]?.delete(fn);
    }

    postMessage(payload, transfer = []) {
      if (this._terminated) return;
      // Real structuredClone({ transfer }) genuinely detaches sender ArrayBuffers!
      const transferredPayload =
        Array.isArray(transfer) && transfer.length > 0
          ? structuredClone(payload, { transfer })
          : structuredClone(payload);
      this._ready.then(async () => {
        if (this._terminated || !this._onWorkerMessage) return;
        const prevSelf = globalThis.self;
        globalThis.self = this._workerSelf;
        try {
          await this._onWorkerMessage({ data: transferredPayload });
        } finally {
          globalThis.self = prevSelf;
        }
      });
    }

    terminate() {
      this._terminated = true;
    }
  }

  return {
    MockDedicatedSigningWorker,
    storage,
    locks,
    indexedDB,
    async corruptOpfsFile(vaultId, fileName, bytes) {
      const root = await storage.getDirectory();
      const base = await root.getDirectoryHandle("selune-wasm-signer-wal", { create: true });
      const vdir = await base.getDirectoryHandle(`vault-${vaultId}`, { create: true });
      const fh = await vdir.getFileHandle(fileName, { create: true });
      const sh = await fh.createSyncAccessHandle();
      await sh.truncate(0);
      await sh.write(bytes, { at: 0 });
      await sh.close();
    },
    readOpfsFileBytes(vaultId, fileName) {
      const base = opfsRoot.get("selune-wasm-signer-wal");
      const vdir = base?.entries?.get(`vault-${vaultId}`);
      const entry = vdir?.entries?.get(fileName);
      if (!entry || entry.kind !== "file") return null;
      return new Uint8Array(entry.bytes);
    },
    listOpfsFiles(vaultId) {
      const base = opfsRoot.get("selune-wasm-signer-wal");
      const vdir = base?.entries?.get(`vault-${vaultId}`);
      if (!vdir || vdir.kind !== "dir") return [];
      return [...vdir.entries.keys()].sort();
    },
  };
}

await test("SFC-008 & SFC-009: Shipped Dedicated Worker Direct-PRF v3 enrollment -> signing -> cleanup + single owned transfer & negative controls", async () => {
  const origin = "https://signer.selune.local";
  const rpId = "signer.selune.local";
  const vaultId = "vault-worker-direct-prf";
  const keyId = "key-worker-direct-prf-1";
  const keySlot = "slot-worker-0";
  const customRef = "slot0-direct-prf-v3.json";
  const scalarBytes = new Uint8Array(32).fill(0x27);
  const ecdsaPubHex = "0216345bf831164a03758eaea5e8b66fee2be7710b8f190ee880249032a29ed66e";
  const rawPrfMaster = new Uint8Array(32).fill(0x6d);
  const credId = new Uint8Array([0x21, 0x32, 0x43, 0x54, 0x65, 0x76, 0x87, 0x98]);
  const stableEvalInput = await buildStablePrfEvalInput({ credentialId: credId, keySlot });

  const browserEnv = createMockBrowserOriginEnv();
  const pinnedSignUrl = `${origin}/v/${WORKER_ASSET_BUNDLE_TAG}/src/signing_worker.mjs`;
  const pinnedEnrollUrl = `${origin}/v/${WORKER_ASSET_BUNDLE_TAG}/src/p256_enrollment_worker.mjs`;

  // Construct controller before installing mock Worker so Node expectedOrigin check holds cleanly.
  const controller = new BrowserHardenedWasmSignerController({
    expectedOrigin: origin,
    signingWorkerUrl: pinnedSignUrl,
    p256EnrollWorkerUrl: pinnedEnrollUrl,
    enableStandbyWorker: false,
  });

  const isolatedPosture = {
    isolation_posture: IsolationPosture.StrictTopLevelSigner,
    isSecureContext: true,
    documentCrossOriginIsolated: true,
    workerCrossOriginIsolated: true,
    workerProbeVerified: true,
    storage: { persistentCustodyReady: true },
    downgradeReasons: [],
  };

  const prevWorker = globalThis.Worker;
  globalThis.Worker = browserEnv.MockDedicatedSigningWorker;
  try {
    // 1. One-shot Direct-PRF v3 enrollment through shipped Dedicated Worker (`enroll_direct_prf_once`)
    const enrollAuth = await makeSignedWebAuthnAssertion({
      rpId,
      origin,
      credentialId: credId,
      prfOutputBytes: rawPrfMaster,
    });
    const enrollPrf = enrollAuth.verified.prfOutput; // Single owned 32-byte ArrayBuffer
    const enrollScalar = new Uint8Array(scalarBytes);

    const enrollRes = await controller.enrollPersistentDirectPrfSecp256k1({
      posture: isolatedPosture,
      vaultId,
      keyId,
      epoch: 1,
      keySlot,
      signingProfile: SigningProfile.Secp256k1Cip49Digest,
      algorithm: KeyAlgorithm.Secp256k1Ecdsa,
      publicKeyHex: ecdsaPubHex,
      secretScalar32: enrollScalar,
      rawPrfOutput: enrollPrf,
      verifiedPrfAssertion: enrollAuth.verified,
      prfEvalInput: stableEvalInput,
      committedEnvelopeRef: customRef,
    });

    assert.equal(enrollRes.ok, true);
    assert.equal(enrollRes.terminatedBeforeRelease, true);
    assert.equal(enrollPrf.buffer.byteLength, 0, "Enrollment rawPrfOutput MUST be detached by single owned transfer");
    assert.equal(enrollScalar.buffer.byteLength, 0, "Enrollment secretScalar32 MUST be detached by single owned transfer");
    assert.equal(enrollRes.directPrfWorkerDelegation.transferredToWorkerCount, 1);
    assert.equal(enrollRes.directPrfWorkerDelegation.senderBufferDetached, true);
    assert.equal(enrollRes.directPrfWorkerDelegation.cloneCount, 0);
    assert.equal(enrollRes.directPrfWorkerDelegation.rawPrfTransitedJs, true);
    assert.equal(enrollRes.directPrfWorkerDelegation.closesWasmSign048, false);
    assert.equal(enrollRes.secretScalarWipeReceipt.orReduction, 0);
    assert.equal(enrollRes.committedEnvelopeRef, customRef);
    assert.equal(enrollRes.envelope.schemaVersion, ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF);
    assert.equal(enrollRes.workerAttestation.workerBundleSha256, WORKER_ASSET_BUNDLE_SHA256);
    assert.equal(enrollRes.workerAttestation.wasmSha256, WASM_SHA256);

    // 2. End-to-end Direct-PRF v3 signing + cleanup through shipped Dedicated Worker (`sign_once`)
    const signAuth = await makeSignedWebAuthnAssertion({
      rpId,
      origin,
      credentialId: credId,
      prfOutputBytes: rawPrfMaster,
      keyPair: enrollAuth.keyPair,
    });
    const signPrf = signAuth.verified.prfOutput;
    const preimage = TEXT_ENCODER.encode("selune-v040-worker-direct-prf-e2e-tx");
    const digest32 = await sha256(preimage);
    const digestHex = bytesToHex(digest32);
    const reqId = generateRandomId128();

    const signRes = await controller.executeSigningAttempt({
      posture: isolatedPosture,
      requestId: reqId,
      inputDigestHex: digestHex,
      custodyMode: CustodyMode.PersistentOpfs,
      profile: SigningProfile.Secp256k1Cip49Digest,
      canonicalInputBytes: digest32,
      prehashAuthorized: true,
      keyId,
      keyEpoch: 1,
      vaultId,
      publicKeyHex: ecdsaPubHex,
      keyBindingDigest: enrollRes.keyBindingDigest,
      secp256k1Envelope: enrollRes.envelope,
      rawPrfOutput: signPrf,
      verifiedPrfAssertion: signAuth.verified,
      prfEvalInput: stableEvalInput,
      keySlot,
      committedEnvelopeRef: customRef,
    });

    assert.equal(signRes.ok, true);
    assert.equal(signRes.terminatedBeforeRelease, true);
    assert.equal(signPrf.buffer.byteLength, 0, "Signing rawPrfOutput MUST be detached by single owned transfer");
    assert.equal(verifySecp256k1LowSP1363(hexToBytes(ecdsaPubHex), preimage, signRes.signature).ok, true);
    assert.equal(verifyCleanupReceipt(signRes.cleanupReceipt, { requestId: reqId, wasmSha256: WASM_SHA256 }), true);

    const inv = signRes.cleanupReceipt.memoryBoundaryInventory;
    assert.equal(inv.envelopeUnwrapMode, "wasm_direct_prf_hkdf_aes256_gcm_unwrap");
    assert.equal(inv.envelopeSchemaVersion, 3);
    assert.equal(inv.rawPrfTransitedJs, true);
    assert.equal(inv.derivedDekHeldInJs, false);
    assert.equal(inv.keyEquivalentDekTransitedJs, true);
    assert.equal(inv.scalarPlaintextHeldInJs, false);
    assert.equal(inv.prfBridgeWipeVerifiedBeforeUnwrap, true);
    assert.equal(inv.closesWasmSign048, false);
    assert.equal(inv.narrowsWasmSign048, false);
    assert.equal(signRes.walCommit.minEnvelopeVersion, 3);
    assert.equal(signRes.walCommit.committedEnvelopeRef, customRef);
    assert.equal(signRes.directPrfWorkerDelegation.transferredToWorkerCount, 1);
    assert.equal(signRes.directPrfWorkerDelegation.senderBufferDetached, true);
    assert.equal(signRes.directPrfWorkerDelegation.closesWasmSign048, false);

    // 3. Negative controls on worker Direct-PRF delegation:
    // (a) Duplicate live prfOutput on verifiedPrfAssertion -> rejected & live buffer wiped!
    const dupPrf1 = new Uint8Array(rawPrfMaster);
    const dupPrf2 = new Uint8Array(rawPrfMaster);
    await expectErrorCode(
      () =>
        controller.executeSigningAttempt({
          posture: isolatedPosture,
          requestId: generateRandomId128(),
          inputDigestHex: digestHex,
          custodyMode: CustodyMode.PersistentOpfs,
          profile: SigningProfile.Secp256k1Cip49Digest,
          canonicalInputBytes: digest32,
          prehashAuthorized: true,
          keyId,
          keyEpoch: 1,
          vaultId,
          publicKeyHex: ecdsaPubHex,
          keyBindingDigest: enrollRes.keyBindingDigest,
          secp256k1Envelope: enrollRes.envelope,
          rawPrfOutput: dupPrf1,
          verifiedPrfAssertion: { ...signAuth.verified, prfOutput: dupPrf2 },
          keySlot,
          committedEnvelopeRef: customRef,
        }),
      ErrorCode.ERR_WEBAUTHN_PRF_INVALID
    );
    assert.equal(orReduceRange(dupPrf1, 0, dupPrf1.byteLength), 0, "Rejected delegation must wipe rawPrfOutput");

    // (b) Non-owned subview slice -> rejected & live slice wiped!
    const bigBuf = new ArrayBuffer(64);
    const subviewPrf = new Uint8Array(bigBuf, 8, 32);
    subviewPrf.set(rawPrfMaster);
    await expectErrorCode(
      () =>
        controller.executeSigningAttempt({
          posture: isolatedPosture,
          requestId: generateRandomId128(),
          inputDigestHex: digestHex,
          custodyMode: CustodyMode.PersistentOpfs,
          profile: SigningProfile.Secp256k1Cip49Digest,
          canonicalInputBytes: digest32,
          prehashAuthorized: true,
          keyId,
          keyEpoch: 1,
          vaultId,
          publicKeyHex: ecdsaPubHex,
          keyBindingDigest: enrollRes.keyBindingDigest,
          secp256k1Envelope: enrollRes.envelope,
          rawPrfOutput: subviewPrf,
          verifiedPrfAssertion: {
            verified: true,
            authenticatorKind: "physical",
            signatureVerified: true,
            userPresent: true,
            userVerified: true,
            rpId,
            origin,
            credentialIdHex: bytesToHex(credId),
          },
          keySlot,
          committedEnvelopeRef: customRef,
        }),
      ErrorCode.ERR_WEBAUTHN_PRF_INVALID
    );
    assert.equal(orReduceRange(subviewPrf, 0, subviewPrf.byteLength), 0);

    // (c) Direct raw worker message carrying embedded prfOutput in verifiedPrfAssertion -> rejected & wiped!
    const rawWorker = new browserEnv.MockDedicatedSigningWorker(pinnedSignUrl);
    const badWorkerReply = await new Promise((resolve) => {
      rawWorker.addEventListener("message", (ev) => resolve(ev.data));
      const directPrf = new Uint8Array(rawPrfMaster);
      rawWorker.postMessage(
        {
          type: "sign_once",
          requestId: generateRandomId128(),
          inputDigestHex: digestHex,
          custodyMode: CustodyMode.PersistentOpfs,
          profile: SigningProfile.Secp256k1Cip49Digest,
          canonicalInputHex: bytesToHex(digest32),
          prehashAuthorized: true,
          keyId,
          keyEpoch: 1,
          vaultId,
          publicKeyHex: ecdsaPubHex,
          keyBindingDigest: enrollRes.keyBindingDigest,
          secp256k1Envelope: enrollRes.envelope,
          rawPrfOutput: directPrf.buffer,
          verifiedPrfAssertion: {
            verified: true,
            authenticatorKind: "physical",
            signatureVerified: true,
            userPresent: true,
            userVerified: true,
            rpId,
            origin,
            credentialIdHex: bytesToHex(credId),
            prfOutput: new Uint8Array(32).fill(1),
          },
          keySlot,
          committedEnvelopeRef: customRef,
        },
        [directPrf.buffer]
      );
    });
    rawWorker.terminate();
    assert.equal(badWorkerReply.ok, false);
    assert.equal(badWorkerReply.code, ErrorCode.ERR_WEBAUTHN_PRF_INVALID);

    // (d) Tampered OPFS envelope at customRef fences worker signing immediately!
    await browserEnv.corruptOpfsFile(vaultId, customRef, TEXT_ENCODER.encode("{corrupted-opfs"));
    const signAuthTampered = await makeSignedWebAuthnAssertion({
      rpId,
      origin,
      credentialId: credId,
      prfOutputBytes: rawPrfMaster,
      keyPair: enrollAuth.keyPair,
    });
    await expectErrorCode(
      () =>
        controller.executeSigningAttempt({
          posture: isolatedPosture,
          requestId: generateRandomId128(),
          inputDigestHex: digestHex,
          custodyMode: CustodyMode.PersistentOpfs,
          profile: SigningProfile.Secp256k1Cip49Digest,
          canonicalInputBytes: digest32,
          prehashAuthorized: true,
          keyId,
          keyEpoch: 1,
          vaultId,
          publicKeyHex: ecdsaPubHex,
          keyBindingDigest: enrollRes.keyBindingDigest,
          secp256k1Envelope: enrollRes.envelope,
          rawPrfOutput: signAuthTampered.verified.prfOutput,
          verifiedPrfAssertion: signAuthTampered.verified,
          prfEvalInput: stableEvalInput,
          keySlot,
          committedEnvelopeRef: customRef,
        }),
      ErrorCode.ERR_VAULT_FENCED
    );
  } finally {
    globalThis.Worker = prevWorker;
    controller.dispose();
  }
});

// ============================================================================
// 6. SFC-028 & SFC-037: Mandatory Durable Store + Authenticated Non-Default committedEnvelopeRef + Fencing
// ============================================================================
await test("SFC-028 & SFC-037: WAL rejects unstaged commit without durable store, recovers non-default authenticated ref cleanly, and fences tampered/missing ref", async () => {
  const { v1Envelope, wrappingKey } = await makeV1FixtureWithCiphertext();
  const spy = createSpyCrypto();
  const slots = new InMemorySlotBackend();
  const ks = new InMemoryJournalKeyStore();
  const locks = new InMemoryExclusiveLockManager();
  const envStore = new InMemoryEnvelopeStore();
  const wal = new OpfsDualSlotWal({
    vaultId: v1Envelope.vaultId,
    slotBackend: slots,
    keyStore: ks,
    locksManager: locks,
    cryptoObj: spy.cryptoObj,
  });
  const pubDigest = bytesToHex(await sha256(hexToBytes(v1Envelope.publicKeyHex)));
  const v1Digest = await computeEnvelopeDigest(v1Envelope);
  const v1Ref = "legacy-custom-v1.json";
  const v2CustomRef = "vault-custom-k1-v2.json";
  await envStore.stageAndSyncEnvelope(v1Ref, v1Envelope, v1Digest);
  await wal.initializeVault({
    keyId: v1Envelope.keyId,
    epoch: v1Envelope.epoch,
    keyBindingDigest: pubDigest,
    minEnvelopeVersion: ENVELOPE_SCHEMA_VERSION_V1,
    committedEnvelopeDigest: v1Digest,
    committedEnvelopeRef: v1Ref,
    legacyEnvelopeRef: v1Ref,
    envelopeStore: envStore,
  });

  const validConsent = {
    explicitMigration: true,
    vaultId: v1Envelope.vaultId,
    keyId: v1Envelope.keyId,
    epoch: v1Envelope.epoch,
  };
  const migrated = await migrateSecp256k1EnvelopeV1ToV2({
    envelope: v1Envelope,
    wrappingKey,
    allowLegacyV1Migration: true,
    legacyMigrationConsent: validConsent,
    expected: { vaultId: v1Envelope.vaultId, keyId: v1Envelope.keyId, epoch: v1Envelope.epoch },
  });

  // (a) Omitting durable envelopeStore on publishEnvelopeUpgradeLocked / commitEnvelopeUpgrade / executeExplicitV1ToV2Migration MUST fail closed!
  await expectErrorCode(
    () =>
      wal.withExclusiveVaultLock(() =>
        wal.publishEnvelopeUpgradeLocked({
          targetEnvelope: migrated.envelope,
          targetEnvelopeDigest: migrated.envelopeDigest,
          targetEnvelopeRef: v2CustomRef,
          envelopeStore: null,
        })
      ),
    ErrorCode.ERR_STORAGE_FAILURE
  );
  await expectErrorCode(
    () =>
      wal.commitEnvelopeUpgrade({
        targetEnvelope: migrated.envelope,
        targetEnvelopeDigest: migrated.envelopeDigest,
        targetEnvelopeRef: v2CustomRef,
        legacyEnvelopeRef: v1Ref,
        envelopeStore: null,
      }),
    ErrorCode.ERR_STORAGE_FAILURE
  );
  spy.resetDecryptCalls();
  await expectErrorCode(
    () =>
      executeExplicitV1ToV2Migration({
        wal,
        envelopeStore: null,
        v1Envelope,
        wrappingKey,
        vaultId: v1Envelope.vaultId,
        keyId: v1Envelope.keyId,
        epoch: v1Envelope.epoch,
        allowLegacyV1Migration: true,
        legacyMigrationConsent: validConsent,
        targetEnvelopeRef: v2CustomRef,
        legacyEnvelopeRef: v1Ref,
        cryptoObj: spy.cryptoObj,
      }),
    ErrorCode.ERR_STORAGE_FAILURE
  );
  assert.equal(spy.decryptCalls, 0, "Missing durable store on migration must fail BEFORE subtle.decrypt");

  // (b) Non-default authenticated committedEnvelopeRef commits cleanly & recovers WITHOUT false fencing (and without needing caller ref hint)!
  const commitRes = await wal.commitEnvelopeUpgrade({
    targetEnvelope: migrated.envelope,
    targetEnvelopeDigest: migrated.envelopeDigest,
    targetEnvelopeRef: v2CustomRef,
    legacyEnvelopeRef: v1Ref,
    envelopeStore: envStore,
  });
  assert.equal(commitRes.committedEnvelopeRef, v2CustomRef);
  assert.equal(commitRes.minEnvelopeVersion, ENVELOPE_SCHEMA_VERSION_V2);
  assert.equal(commitRes.bothSlotsLegacyFree, true);
  assert.equal(await envStore.hasEnvelope(v1Ref), false);
  assert.equal(await envStore.hasEnvelope(v2CustomRef), true);

  // Fresh WAL instance simulating restart: recovers non-default authenticated ref directly from HMAC-authenticated WAL!
  const walRestart = new OpfsDualSlotWal({
    vaultId: v1Envelope.vaultId,
    slotBackend: slots,
    keyStore: ks,
    locksManager: locks,
  });
  // Calling recover WITHOUT envelopeStore on a committed-envelope vault MUST fail closed (cannot skip storage verification)!
  await expectErrorCode(() => walRestart.recover(), ErrorCode.ERR_STORAGE_FAILURE);
  // Passing a mismatched unauthenticated committedEnvelopeRef hint MUST be rejected!
  await expectErrorCode(
    () => walRestart.recover({ envelopeStore: envStore, committedEnvelopeRef: "envelope-v2.json" }),
    ErrorCode.ERR_ENVELOPE_AUTH_FAILED
  );
  // Passing durable store with NO ref hint recovers cleanly using the authenticated WAL committedEnvelopeRef!
  const recClean = await walRestart.recover({ envelopeStore: envStore });
  assert.equal(recClean.committedEnvelopeRef, v2CustomRef);
  assert.equal(recClean.committedEnvelopeDigest, migrated.envelopeDigest);
  assert.equal(recClean.minEnvelopeVersion, ENVELOPE_SCHEMA_VERSION_V2);
  assert.equal(recClean.bothSlotsLegacyFree, true);
  assert.equal(walRestart.fenced, false);

  // (c) Missing or tampered staged envelope at the authenticated non-default ref FENCES recovery!
  await envStore.deleteEnvelopeLogical(v2CustomRef);
  await expectErrorCode(
    () => walRestart.recover({ envelopeStore: envStore }),
    ErrorCode.ERR_VAULT_FENCED
  );
  assert.equal(walRestart.fenced, true);

  // Tampered bytes at authenticated ref also FENCES recovery on a fresh instance!
  const walTamper = new OpfsDualSlotWal({
    vaultId: v1Envelope.vaultId,
    slotBackend: slots,
    keyStore: ks,
    locksManager: locks,
  });
  envStore.corruptRawEnvelope(
    v2CustomRef,
    TEXT_ENCODER.encode(JSON.stringify({ ...migrated.envelope, epoch: migrated.envelope.epoch + 1 }))
  );
  await expectErrorCode(
    () => walTamper.recover({ envelopeStore: envStore }),
    ErrorCode.ERR_VAULT_FENCED
  );
  assert.equal(walTamper.fenced, true);
});

// ============================================================================
// 7. SFC-010 & SFC-027: Public v1 Consent, Canonical keySlot, Prototype-Safe Digest, Pre-v3 Validation
// ============================================================================
await test("SFC-010 & SFC-027: v1 explicit consent default, canonical string keySlot, prototype-safe canonicalization, pre-v3 identity checks", async () => {
  const { v1Envelope, wrappingKey, expectedScalar } = await makeV1FixtureWithCiphertext();
  const spy = createSpyCrypto();
  const validConsent = {
    explicitMigration: true,
    vaultId: v1Envelope.vaultId,
    keyId: v1Envelope.keyId,
    epoch: v1Envelope.epoch,
  };

  // --- Public v1 helpers require explicit scoped consent by default (0 subtle.decrypt calls on refusal) ---
  spy.resetDecryptCalls();
  await expectErrorCode(
    () =>
      migrateSecp256k1EnvelopeV1ToV2({
        envelope: v1Envelope,
        wrappingKey,
        cryptoObj: spy.cryptoObj,
      }),
    ErrorCode.ERR_ENVELOPE_AUTH_FAILED
  );
  assert.equal(spy.decryptCalls, 0, "Default migrateSecp256k1EnvelopeV1ToV2 without consent MUST produce 0 decrypt calls");

  await expectErrorCode(
    () =>
      migrateSecp256k1EnvelopeV1ToV2({
        envelope: v1Envelope,
        wrappingKey,
        requireExplicitConsent: false,
        cryptoObj: spy.cryptoObj,
      }),
    ErrorCode.ERR_ENVELOPE_AUTH_FAILED
  );
  assert.equal(spy.decryptCalls, 0, "requireExplicitConsent=false bypass MUST fail closed with 0 decrypt calls");

  await expectErrorCode(
    () =>
      openSecp256k1Envelope({
        envelope: v1Envelope,
        wrappingKey,
        cryptoObj: spy.cryptoObj,
      }),
    ErrorCode.ERR_ENVELOPE_AUTH_FAILED
  );
  assert.equal(spy.decryptCalls, 0, "Default openSecp256k1Envelope on v1 without consent MUST produce 0 decrypt calls");

  await expectErrorCode(
    () =>
      openSecp256k1Envelope({
        envelope: v1Envelope,
        wrappingKey,
        allowLegacyV1Migration: true,
        legacyMigrationConsent: { ...validConsent, vaultId: "wrong-vault" },
        cryptoObj: spy.cryptoObj,
      }),
    ErrorCode.ERR_ENVELOPE_AUTH_FAILED
  );
  assert.equal(spy.decryptCalls, 0);

  await expectErrorCode(
    () =>
      openSecp256k1Envelope({
        envelope: v1Envelope,
        wrappingKey,
        minEnvelopeVersion: ENVELOPE_SCHEMA_VERSION_V2,
        allowLegacyV1Migration: true,
        legacyMigrationConsent: validConsent,
        cryptoObj: spy.cryptoObj,
      }),
    ErrorCode.ERR_ENVELOPE_AUTH_FAILED
  );
  assert.equal(spy.decryptCalls, 0);

  // With valid explicit scoped consent and floor=1, openSecp256k1Envelope succeeds!
  const openedV1 = await openSecp256k1Envelope({
    envelope: v1Envelope,
    wrappingKey,
    allowLegacyV1Migration: true,
    legacyMigrationConsent: validConsent,
    cryptoObj: spy.cryptoObj,
  });
  assert.equal(bytesToHex(openedV1), bytesToHex(expectedScalar));

  // --- Canonical string type required for keySlot at BOTH seal and parse ---
  const scalar = new Uint8Array(32).fill(0x27);
  const ecdsaPubHex = "0216345bf831164a03758eaea5e8b66fee2be7710b8f190ee880249032a29ed66e";
  const rawPrf = new Uint8Array(32).fill(0x51);
  const credId = new Uint8Array([0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08]);
  const auth = await makeSignedWebAuthnAssertion({ credentialId: credId, prfOutputBytes: rawPrf });

  // Numeric keySlot: 5 rejected at seal!
  await expectErrorCode(
    () =>
      sealSecp256k1DirectPrfEnvelope({
        secretScalar32: scalar,
        verifiedAssertion: auth.verified,
        prfOutput: new Uint8Array(rawPrf),
        vaultId: "vault-l1",
        keyId: "key-l1",
        epoch: 1,
        keySlot: 5,
        signingProfile: SigningProfile.Secp256k1Cip49Digest,
        algorithm: KeyAlgorithm.Secp256k1Ecdsa,
        publicKeyHex: ecdsaPubHex,
        retainedSalts: new Set(),
        retainedIvs: new Set(),
      }),
    ErrorCode.ERR_ENVELOPE_MALFORMED
  );

  // Canonical string keySlot: "5" succeeds at seal!
  const sealedStrSlot = await sealSecp256k1DirectPrfEnvelope({
    secretScalar32: scalar,
    verifiedAssertion: auth.verified,
    prfOutput: new Uint8Array(rawPrf),
    vaultId: "vault-l1",
    keyId: "key-l1",
    epoch: 1,
    keySlot: "5",
    signingProfile: SigningProfile.Secp256k1Cip49Digest,
    algorithm: KeyAlgorithm.Secp256k1Ecdsa,
    publicKeyHex: ecdsaPubHex,
    retainedSalts: new Set(),
    retainedIvs: new Set(),
  });
  assert.equal(sealedStrSlot.envelope.keySlot, "5");

  // Mutating keySlot to numeric 5 rejected at parse, AAD, and unwrap!
  const numericSlotEnv = { ...sealedStrSlot.envelope, keySlot: 5 };
  await expectErrorCode(async () => validateEnvelopeStructure(numericSlotEnv), ErrorCode.ERR_ENVELOPE_MALFORMED);
  await expectErrorCode(async () => buildEnvelopeCanonicalAad(numericSlotEnv), ErrorCode.ERR_ENVELOPE_MALFORMED);
  await expectErrorCode(
    async () => validateEnvelopeStructure(sealedStrSlot.envelope, { keySlot: 5 }),
    ErrorCode.ERR_ENVELOPE_MALFORMED
  );

  // --- Prototype-safe Object.create(null) canonicalization + throw on undefined/NaN/Infinity ---
  const cleanObj = JSON.parse('{"a":1,"b":"ok"}');
  const protoObj = JSON.parse('{"__proto__":{"polluted":true},"a":1,"b":"ok"}');
  const cleanDig = await computeEnvelopeDigest(cleanObj);
  const protoDig = await computeEnvelopeDigest(protoObj);
  assert.notEqual(
    cleanDig,
    protoDig,
    "Own __proto__ key MUST NOT be dropped by prototype setter during digest canonicalization"
  );
  // Envelope structure validation rejects own __proto__ key loudly!
  const protoEnv = JSON.parse(JSON.stringify(sealedStrSlot.envelope));
  Object.defineProperty(protoEnv, "__proto__", { value: { x: 1 }, enumerable: true, configurable: true });
  await expectErrorCode(async () => validateEnvelopeStructure(protoEnv), ErrorCode.ERR_ENVELOPE_MALFORMED);

  // Reject undefined, NaN, Infinity, -Infinity, -0, sparse array, and custom toJSON before hashing!
  for (const badVal of [
    { a: undefined },
    { a: Number.NaN },
    { a: Number.POSITIVE_INFINITY },
    { a: Number.NEGATIVE_INFINITY },
    { a: -0 },
    { arr: [1, undefined, 2] },
    { arr: [1, Number.NaN] },
    { toJSON: () => ({ spoofed: true }) },
  ]) {
    await expectErrorCode(() => computeEnvelopeDigest(badVal), ErrorCode.ERR_ENVELOPE_MALFORMED);
  }

  // --- Validate vaultId, keyId, and integer epoch BEFORE the v3 early return ---
  for (const badHeader of [
    { ...sealedStrSlot.envelope, epoch: 1.5 },
    { ...sealedStrSlot.envelope, epoch: 0 },
    { ...sealedStrSlot.envelope, epoch: -1 },
    { ...sealedStrSlot.envelope, epoch: "1" },
    { ...sealedStrSlot.envelope, epoch: Number.NaN },
    { ...sealedStrSlot.envelope, vaultId: "" },
    { ...sealedStrSlot.envelope, vaultId: { toJSON: () => "vault-l1" } },
    { ...sealedStrSlot.envelope, keyId: "" },
    { ...sealedStrSlot.envelope, keyId: { toJSON: () => "key-l1" } },
  ]) {
    await expectErrorCode(async () => buildEnvelopeCanonicalAad(badHeader), ErrorCode.ERR_ENVELOPE_MALFORMED);
    await expectErrorCode(async () => validateEnvelopeStructure(badHeader), ErrorCode.ERR_ENVELOPE_MALFORMED);
  }
});

// ============================================================================
// 8. Immutable Envelope Staging: Same-Reference v1->v2 Migration Never Clobbers Committed Bytes
// ============================================================================
await test("Immutable WAL staging (Test 1): same-reference v1->v2 migration succeeds across commitEnvelopeUpgrade, explicit migration (OPFS store), and signing auto-migration without mutating prior v1 bytes before WAL durability", async () => {
  // --- 1a. wal.commitEnvelopeUpgrade with identical targetEnvelopeRef === committedEnvelopeRef ---
  {
    const { v1Envelope, wrappingKey } = await makeV1FixtureWithCiphertext();
    const sameRef = "slot0-shared.json";
    const spy = createSpyCrypto();
    const slots = new InMemorySlotBackend();
    const ks = new InMemoryJournalKeyStore();
    const locks = new InMemoryExclusiveLockManager();
    const envStore = new InMemoryEnvelopeStore();
    const wal = new OpfsDualSlotWal({
      vaultId: v1Envelope.vaultId,
      slotBackend: slots,
      keyStore: ks,
      locksManager: locks,
      cryptoObj: spy.cryptoObj,
    });
    const pubDigest = bytesToHex(await sha256(hexToBytes(v1Envelope.publicKeyHex)));
    const v1Digest = await computeEnvelopeDigest(v1Envelope);
    await envStore.stageAndSyncEnvelope(sameRef, v1Envelope, v1Digest);
    await wal.initializeVault({
      keyId: v1Envelope.keyId,
      epoch: v1Envelope.epoch,
      keyBindingDigest: pubDigest,
      minEnvelopeVersion: ENVELOPE_SCHEMA_VERSION_V1,
      committedEnvelopeDigest: v1Digest,
      committedEnvelopeRef: sameRef,
      legacyEnvelopeRef: sameRef,
      envelopeStore: envStore,
    });

    const v1RawBefore = bytesToHex(envStore._files.get(sameRef));
    const migrated = await migrateSecp256k1EnvelopeV1ToV2({
      envelope: v1Envelope,
      wrappingKey,
      allowLegacyV1Migration: true,
      legacyMigrationConsent: {
        explicitMigration: true,
        vaultId: v1Envelope.vaultId,
        keyId: v1Envelope.keyId,
        epoch: v1Envelope.epoch,
      },
      expected: { vaultId: v1Envelope.vaultId, keyId: v1Envelope.keyId, epoch: v1Envelope.epoch },
    });

    // Spy wrapper asserting prior v1 bytes stay 100% intact until AFTER WAL commit flush!
    let v1IntactAtStage = false;
    let v1IntactAtWalFlush = false;
    let sawFreshStageRef = null;
    const origStage = envStore.stageAndSyncEnvelope.bind(envStore);
    envStore.stageAndSyncEnvelope = async (refName, env, expDigest, cObj) => {
      sawFreshStageRef = refName;
      assert.notEqual(refName, sameRef, "Upgrade MUST stage to a fresh immutable ref distinct from active committedEnvelopeRef");
      const res = await origStage(refName, env, expDigest, cObj);
      v1IntactAtStage = bytesToHex(envStore._files.get(sameRef)) === v1RawBefore;
      return res;
    };
    const origWriteSlot = slots.writeSlotAtomicFlush.bind(slots);
    let commitFlushSeen = false;
    slots.writeSlotAtomicFlush = async (slotName, bytes) => {
      if (!commitFlushSeen) {
        commitFlushSeen = true;
        v1IntactAtWalFlush = bytesToHex(envStore._files.get(sameRef)) === v1RawBefore;
      }
      return origWriteSlot(slotName, bytes);
    };

    // Negative check: revoked/mismatched upgrade must NOT stage any bytes!
    const stageCountBeforeBad = envStore.stageFlushCount;
    await expectErrorCode(
      () =>
        wal.commitEnvelopeUpgrade({
          targetEnvelope: { ...migrated.envelope, keyId: "wrong-key-id" },
          targetEnvelopeRef: sameRef,
          legacyEnvelopeRef: sameRef,
          envelopeStore: envStore,
        }),
      ErrorCode.ERR_KEY_MISMATCH
    );
    assert.equal(envStore.stageFlushCount, stageCountBeforeBad, "Rejected upgrade must stage zero bytes");
    assert.equal(bytesToHex(envStore._files.get(sameRef)), v1RawBefore);

    // Same-reference v1->v2 upgrade MUST succeed cleanly with zero ERR_VAULT_FENCED!
    const commitRes = await wal.commitEnvelopeUpgrade({
      targetEnvelope: migrated.envelope,
      targetEnvelopeDigest: migrated.envelopeDigest,
      targetEnvelopeRef: sameRef,
      legacyEnvelopeRef: sameRef,
      envelopeStore: envStore,
    });
    assert.equal(v1IntactAtStage, true, "Prior committed v1 bytes MUST stay untouched after staging new ref");
    assert.equal(v1IntactAtWalFlush, true, "Prior committed v1 bytes MUST stay untouched until WAL commit flush");
    assert.equal(commitRes.committedEnvelopeRef, sawFreshStageRef);
    assert.notEqual(commitRes.committedEnvelopeRef, sameRef);
    assert.equal(commitRes.minEnvelopeVersion, ENVELOPE_SCHEMA_VERSION_V2);
    assert.equal(commitRes.bothSlotsLegacyFree, true);
    assert.equal(await envStore.hasEnvelope(sameRef), false, "Superseded v1 ref retired AFTER WAL commit durability");
    assert.equal(await envStore.hasEnvelope(commitRes.committedEnvelopeRef), true);

    const walRestart = new OpfsDualSlotWal({
      vaultId: v1Envelope.vaultId,
      slotBackend: slots,
      keyStore: ks,
      locksManager: locks,
    });
    const rec = await walRestart.recover({ envelopeStore: envStore });
    assert.equal(walRestart.fenced, false);
    assert.equal(rec.committedEnvelopeRef, commitRes.committedEnvelopeRef);
    assert.equal(rec.committedEnvelopeDigest, migrated.envelopeDigest);
    assert.equal(rec.minEnvelopeVersion, ENVELOPE_SCHEMA_VERSION_V2);
    assert.equal(rec.bothSlotsLegacyFree, true);
  }

  // --- 1b. executeExplicitV1ToV2Migration using real OpfsEnvelopeStore + OpfsSyncSlotBackend with same ref ---
  {
    const { v1Envelope, wrappingKey } = await makeV1FixtureWithCiphertext();
    const sameRef = "opfs-slot0.json";
    const browserEnv = createMockBrowserOriginEnv();
    const opfsStore = new OpfsEnvelopeStore(v1Envelope.vaultId, browserEnv.storage);
    const opfsSlots = new OpfsSyncSlotBackend(v1Envelope.vaultId, browserEnv.storage);
    const ks = new InMemoryJournalKeyStore();
    const wal = new OpfsDualSlotWal({
      vaultId: v1Envelope.vaultId,
      slotBackend: opfsSlots,
      keyStore: ks,
      locksManager: browserEnv.locks,
      envelopeStore: opfsStore,
    });
    const pubDigest = bytesToHex(await sha256(hexToBytes(v1Envelope.publicKeyHex)));
    const v1Digest = await computeEnvelopeDigest(v1Envelope);
    await opfsStore.stageAndSyncEnvelope(sameRef, v1Envelope, v1Digest);
    await wal.initializeVault({
      keyId: v1Envelope.keyId,
      epoch: v1Envelope.epoch,
      keyBindingDigest: pubDigest,
      minEnvelopeVersion: ENVELOPE_SCHEMA_VERSION_V1,
      committedEnvelopeDigest: v1Digest,
      committedEnvelopeRef: sameRef,
      legacyEnvelopeRef: sameRef,
      envelopeStore: opfsStore,
    });

    const v1RawHex = bytesToHex(browserEnv.readOpfsFileBytes(v1Envelope.vaultId, sameRef));
    let v1IntactBeforeWalPublish = false;
    const origPublish = wal.publishEnvelopeUpgradeLocked.bind(wal);
    wal.publishEnvelopeUpgradeLocked = async (args) => {
      v1IntactBeforeWalPublish =
        bytesToHex(browserEnv.readOpfsFileBytes(v1Envelope.vaultId, sameRef)) === v1RawHex;
      return origPublish(args);
    };

    const validConsent = {
      explicitMigration: true,
      vaultId: v1Envelope.vaultId,
      keyId: v1Envelope.keyId,
      epoch: v1Envelope.epoch,
    };
    const migRes = await executeExplicitV1ToV2Migration({
      wal,
      envelopeStore: opfsStore,
      v1Envelope,
      wrappingKey,
      vaultId: v1Envelope.vaultId,
      keyId: v1Envelope.keyId,
      epoch: v1Envelope.epoch,
      allowLegacyV1Migration: true,
      legacyMigrationConsent: validConsent,
      targetEnvelopeRef: sameRef,
      legacyEnvelopeRef: sameRef,
    });
    assert.equal(v1IntactBeforeWalPublish, true, "OPFS v1 file MUST NOT be truncated or mutated before WAL publish");
    assert.equal(migRes.ok, true);
    assert.notEqual(migRes.committedEnvelopeRef, sameRef);
    assert.equal(migRes.minEnvelopeVersion, ENVELOPE_SCHEMA_VERSION_V2);
    assert.equal(migRes.bothSlotsLegacyFree, true);
    assert.equal(browserEnv.readOpfsFileBytes(v1Envelope.vaultId, sameRef), null, "Prior OPFS v1 retired post-commit");
    assert.ok(browserEnv.readOpfsFileBytes(v1Envelope.vaultId, migRes.committedEnvelopeRef) !== null);

    // Subsequent signing with migrated v2 envelope & allocated immutable ref succeeds cleanly!
    const preimage = TEXT_ENCODER.encode("selune-v040-same-ref-opfs-sign");
    const digest32 = await sha256(preimage);
    const signRes = await executeSingleSigningAttempt({
      workerId: "w-same-ref-opfs",
      requestId: generateRandomId128(),
      inputDigestHex: bytesToHex(digest32),
      custodyMode: CustodyMode.PersistentOpfs,
      profile: SigningProfile.Secp256k1Cip49Digest,
      canonicalInputBytes: digest32,
      prehashAuthorized: true,
      keyId: v1Envelope.keyId,
      keyEpoch: v1Envelope.epoch,
      vaultId: v1Envelope.vaultId,
      publicKeyHex: v1Envelope.publicKeyHex,
      keyBindingDigest: pubDigest,
      secp256k1Envelope: migRes.envelope,
      wrappingKey,
      wal,
      envelopeStore: opfsStore,
      committedEnvelopeRef: migRes.committedEnvelopeRef,
    });
    assert.equal(signRes.ok, true);
    assert.equal(signRes.walCommit.committedEnvelopeRef, migRes.committedEnvelopeRef);
    assert.equal(verifySecp256k1LowSP1363(hexToBytes(v1Envelope.publicKeyHex), preimage, signRes.signature).ok, true);
  }

  // --- 1c. executeSingleSigningAttempt auto-migration when caller passes same committedEnvelopeRef === v1 ref ---
  {
    const { v1Envelope, wrappingKey } = await makeV1FixtureWithCiphertext();
    const sameRef = "sign-slot0.json";
    const slots = new InMemorySlotBackend();
    const ks = new InMemoryJournalKeyStore();
    const locks = new InMemoryExclusiveLockManager();
    const envStore = new InMemoryEnvelopeStore();
    const wal = new OpfsDualSlotWal({
      vaultId: v1Envelope.vaultId,
      slotBackend: slots,
      keyStore: ks,
      locksManager: locks,
      envelopeStore: envStore,
    });
    const pubDigest = bytesToHex(await sha256(hexToBytes(v1Envelope.publicKeyHex)));
    const v1Digest = await computeEnvelopeDigest(v1Envelope);
    await envStore.stageAndSyncEnvelope(sameRef, v1Envelope, v1Digest);
    await wal.initializeVault({
      keyId: v1Envelope.keyId,
      epoch: v1Envelope.epoch,
      keyBindingDigest: pubDigest,
      minEnvelopeVersion: ENVELOPE_SCHEMA_VERSION_V1,
      committedEnvelopeDigest: v1Digest,
      committedEnvelopeRef: sameRef,
      legacyEnvelopeRef: sameRef,
      envelopeStore: envStore,
    });

    const v1RawBefore = bytesToHex(envStore._files.get(sameRef));
    let v1IntactBeforePublish = false;
    const origPublish = wal.publishEnvelopeUpgradeLocked.bind(wal);
    wal.publishEnvelopeUpgradeLocked = async (args) => {
      v1IntactBeforePublish = bytesToHex(envStore._files.get(sameRef)) === v1RawBefore;
      return origPublish(args);
    };

    const preimage = TEXT_ENCODER.encode("selune-v040-same-ref-auto-mig");
    const digest32 = await sha256(preimage);
    const signRes = await executeSingleSigningAttempt({
      workerId: "w-same-ref-automig",
      requestId: generateRandomId128(),
      inputDigestHex: bytesToHex(digest32),
      custodyMode: CustodyMode.PersistentOpfs,
      profile: SigningProfile.Secp256k1Cip49Digest,
      canonicalInputBytes: digest32,
      prehashAuthorized: true,
      keyId: v1Envelope.keyId,
      keyEpoch: v1Envelope.epoch,
      vaultId: v1Envelope.vaultId,
      publicKeyHex: v1Envelope.publicKeyHex,
      keyBindingDigest: pubDigest,
      secp256k1Envelope: v1Envelope,
      wrappingKey,
      allowLegacyV1Migration: true,
      legacyMigrationConsent: {
        explicitMigration: true,
        vaultId: v1Envelope.vaultId,
        keyId: v1Envelope.keyId,
        epoch: v1Envelope.epoch,
      },
      wal,
      envelopeStore: envStore,
      committedEnvelopeRef: sameRef,
      legacyEnvelopeRef: sameRef,
    });
    assert.equal(v1IntactBeforePublish, true);
    assert.equal(signRes.ok, true);
    assert.equal(signRes.migratedEnvelope.schemaVersion, ENVELOPE_SCHEMA_VERSION_V2);
    assert.notEqual(signRes.walCommit.committedEnvelopeRef, sameRef);
    assert.equal(signRes.walCommit.minEnvelopeVersion, ENVELOPE_SCHEMA_VERSION_V2);
    assert.equal(signRes.walMigrationRetirement.committedEnvelopeRef, signRes.walCommit.committedEnvelopeRef);
    assert.equal(signRes.walMigrationRetirement.bothSlotsLegacyFree, true);
    assert.equal(await envStore.hasEnvelope(sameRef), false);
    assert.equal(await envStore.hasEnvelope(signRes.walCommit.committedEnvelopeRef), true);
    assert.equal(verifySecp256k1LowSP1363(hexToBytes(v1Envelope.publicKeyHex), preimage, signRes.signature).ok, true);

    const walRestart = new OpfsDualSlotWal({
      vaultId: v1Envelope.vaultId,
      slotBackend: slots,
      keyStore: ks,
      locksManager: locks,
    });
    const rec = await walRestart.recover({ envelopeStore: envStore });
    assert.equal(walRestart.fenced, false);
    assert.equal(rec.committedEnvelopeRef, signRes.walCommit.committedEnvelopeRef);
    assert.equal(rec.minEnvelopeVersion, ENVELOPE_SCHEMA_VERSION_V2);
  }
});

// ============================================================================
// 9. Immutable Envelope Staging: Interrupted Mid-Migration Same-Reference Recovers Clean v1
// ============================================================================
await test("Immutable WAL staging (Test 2): interrupted mid-migration same-reference aborts before WAL durability and recovers intact v1 without ERR_VAULT_FENCED", async () => {
  // --- 2a. Explicit v1->v2 migration aborts on WAL publish flush after staging fresh ref ---
  {
    const { v1Envelope, wrappingKey } = await makeV1FixtureWithCiphertext();
    const sameRef = "slot0-interrupt.json";
    const slots = new InMemorySlotBackend();
    const ks = new InMemoryJournalKeyStore();
    const locks = new InMemoryExclusiveLockManager();
    const envStore = new InMemoryEnvelopeStore();
    const wal = new OpfsDualSlotWal({
      vaultId: v1Envelope.vaultId,
      slotBackend: slots,
      keyStore: ks,
      locksManager: locks,
      envelopeStore: envStore,
    });
    const pubDigest = bytesToHex(await sha256(hexToBytes(v1Envelope.publicKeyHex)));
    const v1Digest = await computeEnvelopeDigest(v1Envelope);
    await envStore.stageAndSyncEnvelope(sameRef, v1Envelope, v1Digest);
    await wal.initializeVault({
      keyId: v1Envelope.keyId,
      epoch: v1Envelope.epoch,
      keyBindingDigest: pubDigest,
      minEnvelopeVersion: ENVELOPE_SCHEMA_VERSION_V1,
      committedEnvelopeDigest: v1Digest,
      committedEnvelopeRef: sameRef,
      legacyEnvelopeRef: sameRef,
      envelopeStore: envStore,
    });

    const v1RawBefore = bytesToHex(envStore._files.get(sameRef));
    const validConsent = {
      explicitMigration: true,
      vaultId: v1Envelope.vaultId,
      keyId: v1Envelope.keyId,
      epoch: v1Envelope.epoch,
    };

    // Fault 1: stage flush fails BEFORE WAL publish -> v1 bytes untouched, clean recovery!
    envStore.failNextStageFlush = true;
    await expectErrorCode(
      () =>
        executeExplicitV1ToV2Migration({
          wal,
          envelopeStore: envStore,
          v1Envelope,
          wrappingKey,
          vaultId: v1Envelope.vaultId,
          keyId: v1Envelope.keyId,
          epoch: v1Envelope.epoch,
          allowLegacyV1Migration: true,
          legacyMigrationConsent: validConsent,
          targetEnvelopeRef: sameRef,
          legacyEnvelopeRef: sameRef,
        }),
      ErrorCode.ERR_STORAGE_FAILURE
    );
    assert.equal(bytesToHex(envStore._files.get(sameRef)), v1RawBefore);
    const recAfterStageFail = await wal.recover({ envelopeStore: envStore });
    assert.equal(wal.fenced, false);
    assert.equal(recAfterStageFail.minEnvelopeVersion, ENVELOPE_SCHEMA_VERSION_V1);
    assert.equal(recAfterStageFail.committedEnvelopeRef, sameRef);
    assert.equal(recAfterStageFail.committedEnvelopeDigest, v1Digest);

    // Fault 2: staging fresh ref succeeds, then WAL publish flush fails (torn inactive Slot B)!
    slots.failNextFlush = true;
    await expectErrorCode(
      () =>
        executeExplicitV1ToV2Migration({
          wal,
          envelopeStore: envStore,
          v1Envelope,
          wrappingKey,
          vaultId: v1Envelope.vaultId,
          keyId: v1Envelope.keyId,
          epoch: v1Envelope.epoch,
          allowLegacyV1Migration: true,
          legacyMigrationConsent: validConsent,
          targetEnvelopeRef: sameRef,
          legacyEnvelopeRef: sameRef,
        }),
      ErrorCode.ERR_STORAGE_FAILURE
    );
    assert.equal(bytesToHex(envStore._files.get(sameRef)), v1RawBefore, "Prior v1 bytes MUST remain bit-for-bit intact");
    const refsAfterAbort = envStore.listRefs();
    assert.equal(refsAfterAbort.length, 2, "Fresh staged orphan ref exists alongside intact v1 ref");
    const orphanRef = refsAfterAbort.find((r) => r !== sameRef);
    assert.ok(orphanRef && orphanRef !== sameRef);

    // Fresh WAL restart recovers intact committed v1 cleanly (ZERO ERR_VAULT_FENCED)!
    const walRestart = new OpfsDualSlotWal({
      vaultId: v1Envelope.vaultId,
      slotBackend: slots,
      keyStore: ks,
      locksManager: locks,
      envelopeStore: envStore,
    });
    const rec = await walRestart.recover({ envelopeStore: envStore });
    assert.equal(walRestart.fenced, false);
    assert.equal(rec.recoveredFromTornInactiveSlot, true);
    assert.equal(rec.minEnvelopeVersion, ENVELOPE_SCHEMA_VERSION_V1);
    assert.equal(rec.committedEnvelopeRef, sameRef);
    assert.equal(rec.committedEnvelopeDigest, v1Digest);

    // Retrying same-ref migration after recovery allocates a new distinct ref and completes cleanly!
    const retryRes = await executeExplicitV1ToV2Migration({
      wal: walRestart,
      envelopeStore: envStore,
      v1Envelope,
      wrappingKey,
      vaultId: v1Envelope.vaultId,
      keyId: v1Envelope.keyId,
      epoch: v1Envelope.epoch,
      allowLegacyV1Migration: true,
      legacyMigrationConsent: validConsent,
      targetEnvelopeRef: sameRef,
      legacyEnvelopeRef: sameRef,
    });
    assert.equal(retryRes.ok, true);
    assert.notEqual(retryRes.committedEnvelopeRef, sameRef);
    assert.notEqual(retryRes.committedEnvelopeRef, orphanRef);
    assert.equal(retryRes.minEnvelopeVersion, ENVELOPE_SCHEMA_VERSION_V2);
    assert.equal(retryRes.bothSlotsLegacyFree, true);
    assert.equal(await envStore.hasEnvelope(sameRef), false);
    assert.equal(await envStore.hasEnvelope(retryRes.committedEnvelopeRef), true);
  }

  // --- 2b. executeSingleSigningAttempt same-ref auto-migration aborted before WAL upgrade commit ---
  {
    const { v1Envelope, wrappingKey } = await makeV1FixtureWithCiphertext();
    const sameRef = "sign-interrupt.json";
    const slots = new InMemorySlotBackend();
    const ks = new InMemoryJournalKeyStore();
    const locks = new InMemoryExclusiveLockManager();
    const envStore = new InMemoryEnvelopeStore();
    const wal = new OpfsDualSlotWal({
      vaultId: v1Envelope.vaultId,
      slotBackend: slots,
      keyStore: ks,
      locksManager: locks,
      envelopeStore: envStore,
    });
    const pubDigest = bytesToHex(await sha256(hexToBytes(v1Envelope.publicKeyHex)));
    const v1Digest = await computeEnvelopeDigest(v1Envelope);
    await envStore.stageAndSyncEnvelope(sameRef, v1Envelope, v1Digest);
    await wal.initializeVault({
      keyId: v1Envelope.keyId,
      epoch: v1Envelope.epoch,
      keyBindingDigest: pubDigest,
      minEnvelopeVersion: ENVELOPE_SCHEMA_VERSION_V1,
      committedEnvelopeDigest: v1Digest,
      committedEnvelopeRef: sameRef,
      legacyEnvelopeRef: sameRef,
      envelopeStore: envStore,
    });
    const v1RawBefore = bytesToHex(envStore._files.get(sameRef));

    // Arm flush failure right when publishEnvelopeUpgradeLocked executes (after commitCompletedLocked).
    const origPublish = wal.publishEnvelopeUpgradeLocked.bind(wal);
    wal.publishEnvelopeUpgradeLocked = async (args) => {
      slots.failNextFlush = true;
      return origPublish(args);
    };

    const preimage = TEXT_ENCODER.encode("selune-v040-same-ref-sign-abort");
    const digest32 = await sha256(preimage);
    await expectErrorCode(
      () =>
        executeSingleSigningAttempt({
          workerId: "w-same-ref-abort",
          requestId: generateRandomId128(),
          inputDigestHex: bytesToHex(digest32),
          custodyMode: CustodyMode.PersistentOpfs,
          profile: SigningProfile.Secp256k1Cip49Digest,
          canonicalInputBytes: digest32,
          prehashAuthorized: true,
          keyId: v1Envelope.keyId,
          keyEpoch: v1Envelope.epoch,
          vaultId: v1Envelope.vaultId,
          publicKeyHex: v1Envelope.publicKeyHex,
          keyBindingDigest: pubDigest,
          secp256k1Envelope: v1Envelope,
          wrappingKey,
          allowLegacyV1Migration: true,
          legacyMigrationConsent: {
            explicitMigration: true,
            vaultId: v1Envelope.vaultId,
            keyId: v1Envelope.keyId,
            epoch: v1Envelope.epoch,
          },
          wal,
          envelopeStore: envStore,
          committedEnvelopeRef: sameRef,
          legacyEnvelopeRef: sameRef,
        }),
      ErrorCode.ERR_STORAGE_FAILURE
    );

    assert.equal(bytesToHex(envStore._files.get(sameRef)), v1RawBefore);
    const walRestart = new OpfsDualSlotWal({
      vaultId: v1Envelope.vaultId,
      slotBackend: slots,
      keyStore: ks,
      locksManager: locks,
    });
    const rec = await walRestart.recover({ envelopeStore: envStore });
    assert.equal(walRestart.fenced, false);
    assert.equal(rec.recoveredFromTornInactiveSlot, true);
    assert.equal(rec.minEnvelopeVersion, ENVELOPE_SCHEMA_VERSION_V1);
    assert.equal(rec.committedEnvelopeRef, sameRef);
    assert.equal(rec.committedEnvelopeDigest, v1Digest);
  }

  // --- 2c. Direct write-once immutability on InMemoryEnvelopeStore & OpfsEnvelopeStore + reserved WAL names ---
  {
    const { v1Envelope } = await makeV1FixtureWithCiphertext();
    const v1Digest = await computeEnvelopeDigest(v1Envelope);
    const memStore = new InMemoryEnvelopeStore();
    await memStore.stageAndSyncEnvelope("immut.json", v1Envelope, v1Digest);
    const beforeMem = bytesToHex(memStore._files.get("immut.json"));
    await expectErrorCode(
      () => memStore.stageAndSyncEnvelope("immut.json", { ...v1Envelope, epoch: 99 }),
      ErrorCode.ERR_STORAGE_FAILURE
    );
    assert.equal(bytesToHex(memStore._files.get("immut.json")), beforeMem);

    const browserEnv = createMockBrowserOriginEnv();
    const opfsStore = new OpfsEnvelopeStore(v1Envelope.vaultId, browserEnv.storage);
    await opfsStore.stageAndSyncEnvelope("immut-opfs.json", v1Envelope, v1Digest);
    const beforeOpfs = bytesToHex(browserEnv.readOpfsFileBytes(v1Envelope.vaultId, "immut-opfs.json"));
    await expectErrorCode(
      () => opfsStore.stageAndSyncEnvelope("immut-opfs.json", { ...v1Envelope, epoch: 99 }),
      ErrorCode.ERR_STORAGE_FAILURE
    );
    assert.equal(bytesToHex(browserEnv.readOpfsFileBytes(v1Envelope.vaultId, "immut-opfs.json")), beforeOpfs);

    // Reserved WAL slot filenames and traversal segments are rejected!
    for (const badRef of [WAL_SLOT_FILES.A, WAL_SLOT_FILES.B, ".", ".."]) {
      await expectErrorCode(
        () => opfsStore.stageAndSyncEnvelope(badRef, v1Envelope, v1Digest),
        ErrorCode.ERR_WAL_CORRUPT
      );
      await expectErrorCode(
        () => memStore.stageAndSyncEnvelope(badRef, v1Envelope, v1Digest),
        ErrorCode.ERR_WAL_CORRUPT
      );
    }
  }
});

// ============================================================================
// 10. Worker Enrollment Ordering: Duplicate Enrollment Rejects Before Staging Any Bytes
// ============================================================================
await test("Enrollment ordering (Test 3): duplicate enroll through signing_worker.mjs fails closed with zero mutation of existing committed bytes or WAL slots", async () => {
  const origin = "https://signer.selune.local";
  const rpId = "signer.selune.local";
  const vaultId = "vault-dup-enroll-guard";
  const keyId = "key-dup-enroll-orig";
  const keySlot = "slot-dup-0";
  const customRef = "dup-guard-v3.json";
  const origScalar = new Uint8Array(32).fill(0x27);
  const ecdsaPubHex = "0216345bf831164a03758eaea5e8b66fee2be7710b8f190ee880249032a29ed66e";
  const origPrfMaster = new Uint8Array(32).fill(0x6d);
  const credId = new Uint8Array([0x31, 0x42, 0x53, 0x64, 0x75, 0x86, 0x97, 0xa8]);
  const stableEvalInput = await buildStablePrfEvalInput({ credentialId: credId, keySlot });

  const browserEnv = createMockBrowserOriginEnv();
  const pinnedSignUrl = `${origin}/v/${WORKER_ASSET_BUNDLE_TAG}/src/signing_worker.mjs`;
  const pinnedEnrollUrl = `${origin}/v/${WORKER_ASSET_BUNDLE_TAG}/src/p256_enrollment_worker.mjs`;
  const controller = new BrowserHardenedWasmSignerController({
    expectedOrigin: origin,
    signingWorkerUrl: pinnedSignUrl,
    p256EnrollWorkerUrl: pinnedEnrollUrl,
    enableStandbyWorker: false,
  });
  const isolatedPosture = {
    isolation_posture: IsolationPosture.StrictTopLevelSigner,
    isSecureContext: true,
    documentCrossOriginIsolated: true,
    workerCrossOriginIsolated: true,
    workerProbeVerified: true,
    storage: { persistentCustodyReady: true },
    downgradeReasons: [],
  };

  const prevWorker = globalThis.Worker;
  globalThis.Worker = browserEnv.MockDedicatedSigningWorker;
  try {
    // 1. Initial legitimate enrollment succeeds cleanly.
    const enrollAuth1 = await makeSignedWebAuthnAssertion({
      rpId,
      origin,
      credentialId: credId,
      prfOutputBytes: origPrfMaster,
    });
    const enrollRes1 = await controller.enrollPersistentDirectPrfSecp256k1({
      posture: isolatedPosture,
      vaultId,
      keyId,
      epoch: 1,
      keySlot,
      signingProfile: SigningProfile.Secp256k1Cip49Digest,
      algorithm: KeyAlgorithm.Secp256k1Ecdsa,
      publicKeyHex: ecdsaPubHex,
      secretScalar32: new Uint8Array(origScalar),
      rawPrfOutput: enrollAuth1.verified.prfOutput,
      verifiedPrfAssertion: enrollAuth1.verified,
      prfEvalInput: stableEvalInput,
      committedEnvelopeRef: customRef,
    });
    assert.equal(enrollRes1.ok, true);
    assert.equal(enrollRes1.committedEnvelopeRef, customRef);

    // Snapshot exact OPFS bytes & directory listing after initial enrollment!
    const origEnvBytesHex = bytesToHex(browserEnv.readOpfsFileBytes(vaultId, customRef));
    const origSlotAHex = bytesToHex(browserEnv.readOpfsFileBytes(vaultId, WAL_SLOT_FILES.A));
    const origSlotB = browserEnv.readOpfsFileBytes(vaultId, WAL_SLOT_FILES.B);
    const origSlotBHex = origSlotB ? bytesToHex(origSlotB) : null;
    const origFiles = browserEnv.listOpfsFiles(vaultId);
    assert.ok(origEnvBytesHex.length > 0);
    assert.ok(origSlotAHex.length > 0);

    // 2. Duplicate enroll against existing vault using the SAME committedEnvelopeRef -> fail closed, 0 byte mutation!
    const dupAuthSame = await makeSignedWebAuthnAssertion({
      rpId,
      origin,
      credentialId: credId,
      prfOutputBytes: new Uint8Array(32).fill(0x9a),
      keyPair: enrollAuth1.keyPair,
    });
    const dupPrfSame = dupAuthSame.verified.prfOutput;
    const dupScalarSame = new Uint8Array(32).fill(0x55);
    await expectErrorCode(
      () =>
        controller.enrollPersistentDirectPrfSecp256k1({
          posture: isolatedPosture,
          vaultId,
          keyId: "key-dup-attacker",
          epoch: 2,
          keySlot,
          signingProfile: SigningProfile.Secp256k1Cip49Digest,
          algorithm: KeyAlgorithm.Secp256k1Ecdsa,
          publicKeyHex: ecdsaPubHex,
          secretScalar32: dupScalarSame,
          rawPrfOutput: dupPrfSame,
          verifiedPrfAssertion: dupAuthSame.verified,
          prfEvalInput: stableEvalInput,
          committedEnvelopeRef: customRef,
        }),
      ErrorCode.ERR_WAL_CORRUPT
    );
    assert.equal(dupPrfSame.buffer.byteLength, 0);
    assert.equal(dupScalarSame.buffer.byteLength, 0);
    assert.equal(
      bytesToHex(browserEnv.readOpfsFileBytes(vaultId, customRef)),
      origEnvBytesHex,
      "Duplicate enrollment MUST NOT mutate or truncate existing committed OPFS envelope bytes"
    );
    assert.equal(bytesToHex(browserEnv.readOpfsFileBytes(vaultId, WAL_SLOT_FILES.A)), origSlotAHex);
    const afterSameSlotB = browserEnv.readOpfsFileBytes(vaultId, WAL_SLOT_FILES.B);
    assert.equal(afterSameSlotB ? bytesToHex(afterSameSlotB) : null, origSlotBHex);
    assert.deepEqual(browserEnv.listOpfsFiles(vaultId), origFiles);

    // 3. Duplicate enroll against existing vault using a DIFFERENT committedEnvelopeRef -> fail closed, 0 stray files!
    const dupAuthOther = await makeSignedWebAuthnAssertion({
      rpId,
      origin,
      credentialId: credId,
      prfOutputBytes: new Uint8Array(32).fill(0x8b),
      keyPair: enrollAuth1.keyPair,
    });
    await expectErrorCode(
      () =>
        controller.enrollPersistentDirectPrfSecp256k1({
          posture: isolatedPosture,
          vaultId,
          keyId: "key-dup-other-ref",
          epoch: 3,
          keySlot,
          signingProfile: SigningProfile.Secp256k1Cip49Digest,
          algorithm: KeyAlgorithm.Secp256k1Ecdsa,
          publicKeyHex: ecdsaPubHex,
          secretScalar32: new Uint8Array(32).fill(0x44),
          rawPrfOutput: dupAuthOther.verified.prfOutput,
          verifiedPrfAssertion: dupAuthOther.verified,
          prfEvalInput: stableEvalInput,
          committedEnvelopeRef: "stray-unwanted-v3.json",
        }),
      ErrorCode.ERR_WAL_CORRUPT
    );
    assert.equal(
      browserEnv.readOpfsFileBytes(vaultId, "stray-unwanted-v3.json"),
      null,
      "Duplicate enrollment MUST check existing WAL BEFORE staging any new OPFS file"
    );
    assert.equal(bytesToHex(browserEnv.readOpfsFileBytes(vaultId, customRef)), origEnvBytesHex);
    assert.deepEqual(browserEnv.listOpfsFiles(vaultId), origFiles);

    // 4. Original enrolled vault remains 100% healthy and signs cleanly without ERR_VAULT_FENCED!
    const signAuth = await makeSignedWebAuthnAssertion({
      rpId,
      origin,
      credentialId: credId,
      prfOutputBytes: origPrfMaster,
      keyPair: enrollAuth1.keyPair,
    });
    const preimage = TEXT_ENCODER.encode("selune-v040-post-dup-enroll-sign");
    const digest32 = await sha256(preimage);
    const signRes = await controller.executeSigningAttempt({
      posture: isolatedPosture,
      requestId: generateRandomId128(),
      inputDigestHex: bytesToHex(digest32),
      custodyMode: CustodyMode.PersistentOpfs,
      profile: SigningProfile.Secp256k1Cip49Digest,
      canonicalInputBytes: digest32,
      prehashAuthorized: true,
      keyId,
      keyEpoch: 1,
      vaultId,
      publicKeyHex: ecdsaPubHex,
      keyBindingDigest: enrollRes1.keyBindingDigest,
      secp256k1Envelope: enrollRes1.envelope,
      rawPrfOutput: signAuth.verified.prfOutput,
      verifiedPrfAssertion: signAuth.verified,
      prfEvalInput: stableEvalInput,
      keySlot,
      committedEnvelopeRef: customRef,
    });
    assert.equal(signRes.ok, true);
    assert.equal(signRes.walCommit.committedEnvelopeRef, customRef);
    assert.equal(verifySecp256k1LowSP1363(hexToBytes(ecdsaPubHex), preimage, signRes.signature).ok, true);

    // 5. Direct initializeVault with committedEnvelope against an existing file (even with empty WAL slots) refuses overwrite!
    const orphanStore = new InMemoryEnvelopeStore();
    await orphanStore.stageAndSyncEnvelope(customRef, enrollRes1.envelope, enrollRes1.envelopeDigest);
    const orphanBefore = bytesToHex(orphanStore._files.get(customRef));
    const orphanWal = new OpfsDualSlotWal({
      vaultId: enrollRes1.envelope.vaultId,
      slotBackend: new InMemorySlotBackend(),
      keyStore: new InMemoryJournalKeyStore(),
      locksManager: new InMemoryExclusiveLockManager(),
      envelopeStore: orphanStore,
    });
    await expectErrorCode(
      () =>
        orphanWal.initializeVault({
          keyId: enrollRes1.envelope.keyId,
          epoch: enrollRes1.envelope.epoch,
          keyBindingDigest: enrollRes1.keyBindingDigest,
          minEnvelopeVersion: ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF,
          committedEnvelope: enrollRes1.envelope,
          committedEnvelopeDigest: enrollRes1.envelopeDigest,
          committedEnvelopeRef: customRef,
          envelopeStore: orphanStore,
        }),
      ErrorCode.ERR_STORAGE_FAILURE
    );
    assert.equal(bytesToHex(orphanStore._files.get(customRef)), orphanBefore);
  } finally {
    globalThis.Worker = prevWorker;
    controller.dispose();
  }
});

console.log(`==> ALL ${passed} Silverfire v0.4.0 Cell C07 checks PASSED (${failed} failures)!`);
