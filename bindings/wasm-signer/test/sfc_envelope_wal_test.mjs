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
  computeEnvelopeDigest,
  migrateSecp256k1EnvelopeV1ToV2,
  openSecp256k1Envelope,
  sealSecp256k1DirectPrfEnvelope,
  sealSecp256k1Envelope,
  unwrapDirectPrfEnvelopeForWasm,
  unwrapEnvelopeForWasm,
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
  WalMigrationPhase,
  WalRecordState,
  decodeAndVerifyWalRecord,
} from "../src/opfs_wal.mjs";
import {
  executeExplicitV1ToV2Migration,
  executeSingleSigningAttempt,
  verifyCleanupReceipt,
} from "../src/signing_core.mjs";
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
  const wal = new OpfsDualSlotWal({ vaultId: "vault-direct-prf", slotBackend: slots, keyStore: ks, locksManager: locks });
  const pubDigestHex = bytesToHex(await sha256(hexToBytes(ecdsaPubHex)));
  await wal.initializeVault({
    keyId: "key-direct-prf-1",
    epoch: 1,
    keyBindingDigest: pubDigestHex,
    minEnvelopeVersion: ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF,
    committedEnvelopeDigest: sealed.envelopeDigest,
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
  const bipWal = new OpfsDualSlotWal({
    vaultId: "vault-direct-bip340",
    slotBackend: new InMemorySlotBackend(),
    keyStore: ks,
    locksManager: locks,
  });
  const bipPubDigest = bytesToHex(await sha256(hexToBytes(bipPubHex)));
  await bipWal.initializeVault({
    keyId: "key-direct-bip340",
    epoch: 1,
    keyBindingDigest: bipPubDigest,
    minEnvelopeVersion: ENVELOPE_SCHEMA_VERSION_V3_DIRECT_PRF,
    committedEnvelopeDigest: bipSealed.envelopeDigest,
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

  // Prepare migrated v2 envelope (do NOT stage yet!)
  const migrated = await migrateSecp256k1EnvelopeV1ToV2({
    envelope: v1Envelope,
    wrappingKey,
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
  });
  slotsDel.injectRawSlot("A", new Uint8Array(0));
  slotsDel.injectRawSlot("B", new Uint8Array(0));
  await expectErrorCode(() => walDel.recover(), ErrorCode.ERR_WAL_CORRUPT);
  assert.equal(walDel.fenced, true);
});

console.log(`==> ALL ${passed} Silverfire v0.4.0 Cell C07 checks PASSED (${failed} failures)!`);
