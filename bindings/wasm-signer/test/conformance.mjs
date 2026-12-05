#!/usr/bin/env node
// Node Conformance & Adversarial Negative-Control Suite for @selune/wasm-signer (v0.3.1).
// Tests all positive invariants and negative controls across posture, framing, channel,
// P-256 custody, secp256k1 envelopes, RFC 9106 Argon2id, WebAuthn PRF, OPFS A/B WAL,
// linear-memory Wasm ABI, omitted-wipe mutant, and interrupted worker death fencing.

import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import nodeCrypto from "node:crypto";
import fs from "node:fs";
import http from "node:http";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  ABI_CONSTANTS,
  ApprovalRegistry,
  BrowserHardenedWasmSignerController,
  BrowserStaticPostureProbe,
  CustodyMode,
  ENVELOPE_SCHEMA_VERSION,
  ENVELOPE_SCHEMA_VERSION_V1,
  ENVELOPE_SCHEMA_VERSION_V2,
  EphemeralSessionCustody,
  ErrorCode,
  InMemoryEnvelopeStore,
  InMemoryExclusiveLockManager,
  InMemoryJournalKeyStore,
  InMemoryP256HandleStore,
  InMemorySlotBackend,
  IsolationPosture,
  KeyAlgorithm,
  NON_UPGRADABLE_BOUNDARIES,
  OpfsDualSlotWal,
  PINNED_ARGON2ID_PARAMS,
  PINNED_PBKDF2_PARAMS,
  PRODUCTION_ARTIFACT_KIND,
  PROTOCOL_VERSION,
  SigningError,
  SigningProfile,
  StrictCrossOriginChannel,
  WASM_ARTIFACT_KIND,
  WASM_SHA256,
  WasmAbiErrorCode,
  WalRecordState,
  WebAuthnPrfRouteScope,
  WrappingMethod,
  WORKER_CLOSURE_ASSETS,
  assertExactWasmSurface,
  assertIsolatedSigningAdmitted,
  buildCanonicalTranscript,
  buildEnvelopeCanonicalAad,
  bytesToHex,
  decodeAndMatchPublicHandoffResponse,
  decodeEmbeddedWasmBytes,
  decodePublicHandoffRequest,
  WORKER_ASSET_BUNDLE_SHA256,
  WORKER_ASSET_BUNDLE_TAG,
  compilePinnedWasmModule,
  computeEnvelopeDigest,
  deriveArgon2idKey,
  deriveNonExtractableAesKeyFromPrf,
  derivePassphraseWrappingKey,
  encodeAuthenticatedWalRecord,
  encodePublicHandoffRequest,
  encodePublicHandoffResponse,
  enrollPersistentP256Identity,
  evaluateProfilePrfQualification,
  evaluateWebAuthnPolicy,
  executeExplicitV1ToV2Migration,
  executeSingleSigningAttempt,
  generateNonExtractableP256KeyPair,
  generateRandomId128,
  hexToBytes,
  instantiatePinnedWasmSigner,
  instantiateVerifiedWasmBytes,
  isAllZero,
  launchTopLevelSignerHandoff,
  migrateSecp256k1EnvelopeV1ToV2,
  openSecp256k1Envelope,
  orReduceRange,
  probeIsolationPosture,
  revokePersistentP256Identity,
  sealSecp256k1Envelope,
  sha256,
  toBase64Url,
  validateAndBindSigningRequest,
  validateArgon2idParams,
  validateFramePolicyHeaders,
  validateId128,
  validateOrigin,
  validatePbkdf2Params,
  validatePinnedWorkerUrl,
  validateTopLevelPolicyHeaders,
  verifyCleanupReceipt,
  verifyWebAuthnPrfAssertion,
  wasmCodeToSigningError,
} from "../index.mjs";
import {
  WORKER_BUNDLE_PIN_ASSET,
  buildFrameSignerHeaders,
  buildTopLevelSignerHeaders,
  computeWorkerAssetBundleSha256,
  formatCanonicalWorkerBundlePinModule,
  getStaticAssetSha256,
  isCanonicalUrlPath,
  parseEsModuleDependencies,
  startSignerTestCluster,
  verifyCanonicalWorkerBundlePinBytes,
  verifyWorkerClosureCompleteness,
} from "../server/signer_server.mjs";
import {
  PINNED_BUILTIN_FORMAT_I32_DIV_REM_EXEMPTIONS,
  PINNED_TLSF_MEMORY_GROW_EXEMPTIONS,
  analyzeWasmBinaryReachability,
  analyzeWatCallGraphReachability,
  assembleUnknownEdgeControlWasm,
  buildDeceptiveWatForFakeControl,
} from "../scripts/sync_wasm.mjs";
import {
  deriveBip340PubkeyXOnly,
  deriveSecp256k1PubkeyCompressed,
  verifyBip340Schnorr,
  verifyP256LowSP1363,
  verifyP256StrictLowSDer,
  verifySecp256k1LowSP1363,
  verifySecp256k1StrictLowSDer,
} from "./verify_oracle.mjs";
import { instantiateTestWasmSigner } from "./test_wasm_loader.mjs";
import { OMITTED_WIPE_MUTANT_ARTIFACT_KIND, OMITTED_WIPE_MUTANT_SHA256 } from "./test_mutant_bytes.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PKG_ROOT = path.resolve(__dirname, "..");

let passed = 0;
async function test(name, fn) {
  try {
    await fn();
    passed += 1;
    console.log(`  PASS ${name}`);
  } catch (err) {
    console.error(`  FAIL ${name}:`, err);
    process.exitCode = 1;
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
  assert.ok(caught, `Expected SigningError(${expectedCode}), but succeeded`);
  assert.equal(caught.code, expectedCode, `Expected error code ${expectedCode}, got ${caught.code}: ${caught.message}`);
  return caught;
}

function p256RawUncompressedToSpkiDer(raw65) {
  // DER SubjectPublicKeyInfo header for P-256 uncompressed 65-byte point
  const spkiPrefix = Buffer.from("3059301306072a8648ce3d020106082a8648ce3d030107034200", "hex");
  return Buffer.concat([spkiPrefix, Buffer.from(raw65)]);
}

async function buildSignedSimulatedWebAuthnAssertion({
  rpId,
  origin,
  challenge,
  credentialId,
  flags,
  prfFirstBytes,
  crossOrigin = false,
  topOrigin = undefined,
  tamperSignature = false,
  overrideType = "webauthn.get",
}) {
  const kp = await globalThis.crypto.subtle.generateKey(
    { name: "ECDSA", namedCurve: "P-256" },
    true,
    ["sign", "verify"]
  );
  const clientDataObj = {
    type: overrideType,
    challenge: toBase64Url(challenge),
    origin,
    crossOrigin,
    ...(topOrigin !== undefined ? { topOrigin } : {}),
  };
  const clientDataJSON = new TextEncoder().encode(JSON.stringify(clientDataObj));
  const rpIdHash = await sha256(new TextEncoder().encode(rpId));
  const authenticatorData = new Uint8Array(37);
  authenticatorData.set(rpIdHash, 0);
  authenticatorData[32] = flags;
  authenticatorData[36] = 1; // signCount = 1

  const clientDataHash = await sha256(clientDataJSON);
  const signedData = new Uint8Array(authenticatorData.byteLength + clientDataHash.byteLength);
  signedData.set(authenticatorData, 0);
  signedData.set(clientDataHash, authenticatorData.byteLength);

  const sig = new Uint8Array(
    await globalThis.crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, kp.privateKey, signedData)
  );
  if (tamperSignature) {
    sig[0] ^= 0xff;
  }

  return {
    verifyKey: kp.publicKey,
    assertion: {
      rawId: credentialId,
      response: {
        clientDataJSON,
        authenticatorData,
        signature: sig,
      },
      getClientExtensionResults() {
        return prfFirstBytes === undefined ? {} : { prf: { results: { first: prfFirstBytes } } };
      },
    },
  };
}

console.log(`==> Running @selune/wasm-signer Node conformance suite (artifact=${WASM_ARTIFACT_KIND})`);

// ==================== 1. Posture & Header Validation ====================

await test("posture: header validation admits exact top-level & frame headers and rejects wildcard/missing", async () => {
  const topHeaders = buildTopLevelSignerHeaders();
  assert.equal(validateTopLevelPolicyHeaders(topHeaders).ok, true);

  const badTop = { ...topHeaders, "Content-Security-Policy": "default-src 'self'" };
  assert.equal(validateTopLevelPolicyHeaders(badTop).ok, false);

  const frameHeaders = buildFrameSignerHeaders(["http://127.0.0.1:4174"]);
  assert.equal(validateFramePolicyHeaders(frameHeaders, ["http://127.0.0.1:4174"]).ok, true);

  const wildcardFrame = {
    ...frameHeaders,
    "Content-Security-Policy": frameHeaders["Content-Security-Policy"].replace("http://127.0.0.1:4174", "*"),
  };
  assert.equal(validateFramePolicyHeaders(wildcardFrame).ok, false);
});

await test("posture: never claims isolated posture from headers alone without live document + worker COI probes", async () => {
  const topHeaders = buildTopLevelSignerHeaders();

  // Headers valid + document COI true, but worker COI false -> MUST downgrade to StaticPublicClient & refuse!
  const headerOnlyPosture = await probeIsolationPosture({
    origin: "https://signer.example",
    route: "/web/signer.html",
    isTopLevel: true,
    openerSevered: true,
    isSecureContext: true,
    documentCrossOriginIsolated: true,
    originAgentCluster: true,
    servedHeaders: topHeaders,
    workerProbe: { available: true, crossOriginIsolated: false, isSecureContext: true, opfsSyncAccessHandle: true, webLocks: true, webCryptoP256: true },
    opfsAvailable: true,
    webLocksAvailable: true,
    webCryptoP256: true,
  });
  assert.equal(headerOnlyPosture.isolation_posture, IsolationPosture.StaticPublicClient);
  assert.equal(headerOnlyPosture.nonUpgradableEvidence.process_placement, "NonUpgradableEvidence");
  assert.equal(headerOnlyPosture.nonUpgradableEvidence.erasure_beyond_observed_memory, "NonUpgradableEvidence");
  assert.equal(headerOnlyPosture.nonUpgradableEvidence.whole_store_freshness, "NonUpgradableEvidence");
  assert.equal(headerOnlyPosture.nonUpgradableEvidence.browser_os_integrity, "NonUpgradableEvidence");
  await expectErrorCode(() => assertIsolatedSigningAdmitted(headerOnlyPosture), ErrorCode.ERR_POSTURE_UNAVAILABLE);

  // Live doc COI + live worker COI + valid headers -> StrictTopLevelSigner admitted
  const strictPosture = await probeIsolationPosture({
    origin: "https://signer.example",
    route: "/web/signer.html",
    isTopLevel: true,
    openerSevered: true,
    isSecureContext: true,
    documentCrossOriginIsolated: true,
    originAgentCluster: true,
    servedHeaders: topHeaders,
    workerProbe: { available: true, crossOriginIsolated: true, isSecureContext: true, opfsSyncAccessHandle: true, webLocks: true, webCryptoP256: true },
    opfsAvailable: true,
    webLocksAvailable: true,
    webCryptoP256: true,
  });
  assert.equal(strictPosture.isolation_posture, IsolationPosture.StrictTopLevelSigner);
  assert.equal(assertIsolatedSigningAdmitted(strictPosture, { custodyMode: CustodyMode.PersistentOpfs }), true);

  // Persistent mode requested without OPFS -> refuses, NEVER silently downgrades to EphemeralSessionMode
  const noOpfsPosture = await probeIsolationPosture({
    origin: "https://signer.example",
    route: "/web/signer.html",
    isTopLevel: true,
    openerSevered: true,
    isSecureContext: true,
    documentCrossOriginIsolated: true,
    originAgentCluster: true,
    servedHeaders: topHeaders,
    workerProbe: { available: true, crossOriginIsolated: true, isSecureContext: true, opfsSyncAccessHandle: false, webLocks: true, webCryptoP256: true },
    opfsAvailable: false,
    webLocksAvailable: true,
    webCryptoP256: true,
  });
  await expectErrorCode(
    () => assertIsolatedSigningAdmitted(noOpfsPosture, { custodyMode: CustodyMode.PersistentOpfs }),
    ErrorCode.ERR_STORAGE_FAILURE
  );

  // Non-secure context -> Unavailable
  const insecure = await probeIsolationPosture({
    origin: "http://example.com",
    isSecureContext: false,
    documentCrossOriginIsolated: false,
  });
  assert.equal(insecure.isolation_posture, IsolationPosture.Unavailable);
});

// ==================== 2. Framing, Transcripts & One-Use Approvals ====================

await test("framing: 128-bit IDs, origin checks, 1 MiB transcript cap, prehash policy & one-use approval", async () => {
  await expectErrorCode(() => validateId128("0".repeat(32)), ErrorCode.ERR_INVALID_REQUEST);
  await expectErrorCode(() => validateId128("f".repeat(32)), ErrorCode.ERR_INVALID_REQUEST);
  await expectErrorCode(() => validateOrigin("null"), ErrorCode.ERR_INVALID_ORIGIN);
  await expectErrorCode(() => validateOrigin("*"), ErrorCode.ERR_INVALID_ORIGIN);
  await expectErrorCode(() => validateOrigin("http://evil.example"), ErrorCode.ERR_INSECURE_CONTEXT);
  assert.equal(validateOrigin("http://127.0.0.1:4174"), "http://127.0.0.1:4174");

  // 1 MiB payload cap enforcement
  await expectErrorCode(
    () =>
      buildCanonicalTranscript({
        algorithm: KeyAlgorithm.P256Ecdsa,
        profile: SigningProfile.P256TranscriptP1363,
        relyingOrigin: "https://dapp.example",
        purpose: "overflow-test",
        payload: new Uint8Array(ABI_CONSTANTS.MAX_TRANSCRIPT_BYTES + 1),
      }),
    ErrorCode.ERR_PAYLOAD_TOO_LARGE
  );

  const sessionId = generateRandomId128();
  const reqId1 = generateRandomId128();
  const now = Date.now();

  // Unknown field rejected
  await expectErrorCode(
    () =>
      validateAndBindSigningRequest({
        version: PROTOCOL_VERSION,
        sessionId,
        requestId: reqId1,
        sequence: 1,
        relyingOrigin: "https://dapp.example",
        keyId: "k1",
        keyEpoch: 1,
        algorithm: KeyAlgorithm.P256Ecdsa,
        profile: SigningProfile.P256TranscriptP1363,
        purpose: "login",
        payload: new Uint8Array([1, 2, 3]),
        deadlineMs: now + 60000,
        extraSneakyField: true,
      }),
    ErrorCode.ERR_INVALID_REQUEST
  );

  // P-256 prehash / raw digest rejected
  await expectErrorCode(
    () =>
      validateAndBindSigningRequest({
        version: PROTOCOL_VERSION,
        sessionId,
        requestId: reqId1,
        sequence: 1,
        relyingOrigin: "https://dapp.example",
        keyId: "k1",
        keyEpoch: 1,
        algorithm: KeyAlgorithm.P256Ecdsa,
        profile: SigningProfile.P256TranscriptP1363,
        purpose: "prehash-attack",
        digest32: new Uint8Array(32).fill(7),
        prehashAuthorized: true,
        deadlineMs: now + 60000,
      }),
    ErrorCode.ERR_UNAUTHORIZED_PREHASH
  );

  // CIP-49 without explicit prehashAuthorized rejected
  await expectErrorCode(
    () =>
      validateAndBindSigningRequest({
        version: PROTOCOL_VERSION,
        sessionId,
        requestId: reqId1,
        sequence: 1,
        relyingOrigin: "https://dapp.example",
        keyId: "k2",
        keyEpoch: 1,
        algorithm: KeyAlgorithm.Secp256k1Ecdsa,
        profile: SigningProfile.Secp256k1Cip49Digest,
        purpose: "cip49",
        digest32: new Uint8Array(32).fill(9),
        prehashAuthorized: false,
        deadlineMs: now + 60000,
      }),
    ErrorCode.ERR_UNAUTHORIZED_PREHASH
  );

  // One-use ApprovalRegistry checks (consume once, reject replay, reject stale epoch, reject tampered digest)
  const bound = await validateAndBindSigningRequest({
    version: PROTOCOL_VERSION,
    sessionId,
    requestId: reqId1,
    sequence: 1,
    relyingOrigin: "https://dapp.example",
    keyId: "k1",
    keyEpoch: 1,
    algorithm: KeyAlgorithm.P256Ecdsa,
    profile: SigningProfile.P256TranscriptP1363,
    purpose: "tx-approve",
    payload: new TextEncoder().encode("hello selune"),
    deadlineMs: now + 60000,
  });

  const liveKey = {
    keyId: "k1",
    epoch: 1,
    algorithm: KeyAlgorithm.P256Ecdsa,
    publicKeyHex: "04" + "11".repeat(64),
    allowedProfiles: [SigningProfile.P256TranscriptP1363],
    custodyMode: CustodyMode.PersistentOpfs,
    active: true,
    revoked: false,
  };

  const registry = new ApprovalRegistry();
  const approval = registry.issueApproval(bound, liveKey, { nowMs: now });

  // Stale epoch rejected before consumption
  await expectErrorCode(
    () => registry.consumeApproval(approval, bound, { ...liveKey, epoch: 2 }, { nowMs: now }),
    ErrorCode.ERR_EPOCH_MISMATCH
  );

  // Tampered digest rejected
  await expectErrorCode(
    () => registry.consumeApproval(approval, { ...bound, inputDigestHex: "a".repeat(64) }, liveKey, { nowMs: now }),
    ErrorCode.ERR_APPROVAL_INVALID
  );

  // First clean consumption succeeds
  const consumed = registry.consumeApproval(approval, bound, liveKey, { nowMs: now });
  assert.equal(consumed.requestId, reqId1);

  // Replay of consumed approval rejected
  await expectErrorCode(
    () => registry.consumeApproval(approval, bound, liveKey, { nowMs: now }),
    ErrorCode.ERR_APPROVAL_CONSUMED
  );
});

// ==================== 3. Strict Cross-Origin Channel & Handoff ====================

await test("channel: pins WindowProxy, origin, sessionId, monotonic sequence, rejects private fields & handles popup fallback", async () => {
  const sessionId = generateRandomId128();
  const reqId = generateRandomId128();
  const fakeWin = { postMessageCalls: [], postMessage(m, targetOrigin) { this.postMessageCalls.push({ m, targetOrigin }); } };
  const otherWin = {};

  const chan = new StrictCrossOriginChannel({
    expectedOrigin: "http://127.0.0.1:4174",
    expectedSourceWindow: fakeWin,
    sessionId,
  });

  const validMsg = {
    version: PROTOCOL_VERSION,
    sessionId,
    requestId: reqId,
    sequence: 1,
    inputDigestHex: "b".repeat(64),
    type: "public_request",
  };

  // Opaque "null" origin rejected
  await expectErrorCode(
    () => chan.validateWindowEvent({ origin: "null", source: fakeWin, data: validMsg }),
    ErrorCode.ERR_INVALID_ORIGIN
  );
  // Wrong origin rejected
  await expectErrorCode(
    () => chan.validateWindowEvent({ origin: "http://127.0.0.1:9999", source: fakeWin, data: validMsg }),
    ErrorCode.ERR_INVALID_ORIGIN
  );
  // Wrong WindowProxy rejected
  await expectErrorCode(
    () => chan.validateWindowEvent({ origin: "http://127.0.0.1:4174", source: otherWin, data: validMsg }),
    ErrorCode.ERR_INVALID_CHANNEL
  );
  // Private field rejected
  await expectErrorCode(
    () => chan.validateWindowEvent({ origin: "http://127.0.0.1:4174", source: fakeWin, data: { ...validMsg, secret: "nope" } }),
    ErrorCode.ERR_INVALID_CHANNEL
  );

  // Valid event accepted; exact targetOrigin used on send (never "*")
  const accepted = chan.validateWindowEvent({ origin: "http://127.0.0.1:4174", source: fakeWin, data: validMsg });
  assert.equal(accepted.requestId, reqId);
  chan.postToWindow({ ok: true, requestId: reqId });
  assert.equal(fakeWin.postMessageCalls[0].targetOrigin, "http://127.0.0.1:4174");

  // Replay rejected
  await expectErrorCode(
    () => chan.validateWindowEvent({ origin: "http://127.0.0.1:4174", source: fakeWin, data: validMsg }),
    ErrorCode.ERR_REPLAY_DETECTED
  );

  // Retirement prevents further sends/receives
  chan.retire("navigation");
  await expectErrorCode(() => chan.postToWindow({ ok: true }), ErrorCode.ERR_INVALID_CHANNEL);

  // Opener-independent handoff + direct-navigation fallback when popup blocked
  const handoffReq = {
    sessionId,
    requestId: generateRandomId128(),
    relyingOrigin: "http://127.0.0.1:4174",
    returnUrl: "http://127.0.0.1:4174/web/dapp_harness.html",
    keyId: "k1",
    keyEpoch: 1,
    algorithm: KeyAlgorithm.P256Ecdsa,
    profile: SigningProfile.P256TranscriptP1363,
    purpose: "handoff",
    inputDigestHex: "c".repeat(64),
    payload: new Uint8Array([9, 8, 7]),
    deadlineMs: Date.now() + 60000,
  };
  const encoded = encodePublicHandoffRequest(handoffReq);
  const decoded = decodePublicHandoffRequest(`#${encoded}`);
  assert.equal(decoded.requestId, handoffReq.requestId);
  assert.deepEqual(Array.from(decoded.payload), [9, 8, 7]);

  const resFrag = encodePublicHandoffResponse({
    sessionId,
    requestId: handoffReq.requestId,
    inputDigestHex: handoffReq.inputDigestHex,
    ok: true,
    signatureHex: "ab".repeat(64),
    isolation_posture: IsolationPosture.StrictTopLevelSigner,
  });
  const matched = decodeAndMatchPublicHandoffResponse(`#${resFrag}`, handoffReq);
  assert.equal(matched.ok, true);
  // Unsolicited response rejected
  await expectErrorCode(() => decodeAndMatchPublicHandoffResponse(`#${resFrag}`, null), ErrorCode.ERR_INVALID_CHANNEL);

  // Popup blocked -> direct navigation fallback
  let navigatedUrl = null;
  const launch = launchTopLevelSignerHandoff({
    signerUrl: "http://localhost:4173/web/signer.html",
    handoffRequest: handoffReq,
    windowObj: {
      open: () => null,
      location: { assign: (u) => { navigatedUrl = u; } },
    },
  });
  assert.equal(launch.popupBlocked, true);
  assert.equal(launch.mode, "direct_navigation_fallback");
  launch.navigate();
  assert.ok(navigatedUrl.startsWith("http://localhost:4173/web/signer.html#selune_req="));
});

// ==================== 4. WebCrypto P-256 Custody & Node Crypto Cross-Verify ====================

await test("p256: non-extractable enroll -> reopen verify -> activate -> linear-memory sign -> Node crypto verify -> revoke-before-delete", async () => {
  const vaultId = "vault-p256-conformance";
  const keyId = "p256-key-1";
  const slots = new InMemorySlotBackend();
  const keyStore = new InMemoryJournalKeyStore();
  const locks = new InMemoryExclusiveLockManager();
  const wal = new OpfsDualSlotWal({ vaultId, slotBackend: slots, keyStore, locksManager: locks });
  const handleStore = new InMemoryP256HandleStore();

  const enrolled = await enrollPersistentP256Identity({
    vaultId,
    keyId,
    epoch: 1,
    wal,
    handleStore,
  });
  assert.equal(enrolled.nonExtractableCheck.exportRejected, true);
  assert.equal(enrolled.nonExtractableCheck.wrapRejected, true);
  assert.equal(enrolled.reopenResult.verified, true);
  assert.equal(enrolled.reopenResult.challengeSignatureLeaked, false);

  const canonical = buildCanonicalTranscript({
    algorithm: KeyAlgorithm.P256Ecdsa,
    profile: SigningProfile.P256TranscriptP1363,
    relyingOrigin: "https://dapp.example",
    purpose: "conformance-sign",
    payload: new TextEncoder().encode("selune-p256-message-preimage"),
  });
  const digestHex = bytesToHex(await sha256(canonical));
  const reqId = generateRandomId128();

  const signed = await executeSingleSigningAttempt({
    workerId: "node-p256-worker-1",
    requestId: reqId,
    inputDigestHex: digestHex,
    custodyMode: CustodyMode.PersistentOpfs,
    profile: SigningProfile.P256TranscriptP1363,
    canonicalInputBytes: canonical,
    prehashAuthorized: false,
    keyId,
    keyEpoch: 1,
    vaultId,
    publicKeyHex: enrolled.registeredKey.publicKeyHex,
    keyBindingDigest: enrolled.registeredKey.publicKeyDigestHex,
    p256HandleStore: handleStore,
    wal,
  });

  assert.equal(signed.ok, true);
  assert.equal(signed.signature.byteLength, 64);
  verifyCleanupReceipt(signed.cleanupReceipt, { requestId: reqId, wasmSha256: WASM_SHA256 });

  // Cross-verify the emitted 64-byte P1363 signature independently with Node OpenSSL `node:crypto`!
  const spkiDer = p256RawUncompressedToSpkiDer(hexToBytes(enrolled.registeredKey.publicKeyHex));
  const nodePubKey = nodeCrypto.createPublicKey({ key: spkiDer, format: "der", type: "spki" });
  const nodeVerified = nodeCrypto.verify(
    "sha256",
    Buffer.from(canonical),
    { key: nodePubKey, dsaEncoding: "ieee-p1363" },
    Buffer.from(signed.signature)
  );
  assert.equal(nodeVerified, true, "Independent Node OpenSSL verification of P-256 signature failed!");

  // Revoke-before-delete: simulate crash after journal revocation flush -> orphan IDB handle must be unusable!
  const crashRevoke = await revokePersistentP256Identity({
    vaultId,
    keyId,
    epoch: 1,
    wal,
    handleStore,
    simulateCrashAfterJournalFlush: true,
  });
  assert.equal(crashRevoke.journalRevoked, true);
  assert.equal(crashRevoke.orphanHandleRemaining, true);
  assert.ok(await handleStore.getIdentity(vaultId, keyId));

  // Attempting to sign with the orphaned handle MUST fail with ERR_KEY_REVOKED!
  await expectErrorCode(
    () =>
      executeSingleSigningAttempt({
        workerId: "node-p256-worker-2",
        requestId: generateRandomId128(),
        inputDigestHex: digestHex,
        custodyMode: CustodyMode.PersistentOpfs,
        profile: SigningProfile.P256TranscriptP1363,
        canonicalInputBytes: canonical,
        keyId,
        keyEpoch: 1,
        vaultId,
        publicKeyHex: enrolled.registeredKey.publicKeyHex,
        keyBindingDigest: enrolled.registeredKey.publicKeyDigestHex,
        p256HandleStore: handleStore,
        wal,
      }),
    ErrorCode.ERR_KEY_REVOKED
  );

  // Full deletion completes revocation cleanly
  await handleStore.deleteIdentity(vaultId, keyId);
  assert.equal(await handleStore.getIdentity(vaultId, keyId), null);
});

// ==================== 5. secp256k1 Envelopes, RFC 9106 Argon2id & PBKDF2 ====================

await test("argon2id: pure-ESM implementation matches Node OpenSSL RFC 9106 bit-for-bit (including pinned 64 MiB/3/4) & rejects out-of-bound params", async () => {
  const pwd = new TextEncoder().encode("selune-recovery-passphrase-2026");
  const salt = new Uint8Array([10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 110, 120, 130, 140, 150, 160]);

  // Verify reduced test vector AND full pinned production 64 MiB / 3 passes / 4 lanes against Node OpenSSL!
  const fullOurs = deriveArgon2idKey(pwd, salt, PINNED_ARGON2ID_PARAMS);
  const fullRef = nodeCrypto.argon2Sync("argon2id", {
    message: pwd,
    nonce: salt,
    parallelism: 4,
    tagLength: 32,
    memory: 65536,
    passes: 3,
  });
  assert.equal(bytesToHex(fullOurs), fullRef.toString("hex"), "Pinned 64 MiB Argon2id mismatch against Node OpenSSL!");

  // Excessive or non-pinned params rejected fail-closed BEFORE allocation
  await expectErrorCode(
    () => validateArgon2idParams({ memoryKiB: 131072, passes: 3, lanes: 4, saltBytes: 16, keyBytes: 32 }),
    ErrorCode.ERR_KDF_PARAMS_UNSUPPORTED
  );
  await expectErrorCode(
    () => validateArgon2idParams({ memoryKiB: 1024, passes: 1, lanes: 1, saltBytes: 16, keyBytes: 32 }),
    ErrorCode.ERR_KDF_PARAMS_UNSUPPORTED
  );
});

await test("envelope: AES-256-GCM AAD binding, IV/salt uniqueness, explicit passphrase consent, no PRF auto-fallback, ECDSA vs BIP-340 separation", async () => {
  const salt = new Uint8Array(16).fill(0x42);
  const pwd = new TextEncoder().encode("strong-selune-passphrase!");

  // Automatic fallback after PRF failure MUST be rejected
  await expectErrorCode(
    () =>
      derivePassphraseWrappingKey({
        passphraseBytes: pwd,
        salt,
        wrappingMethod: WrappingMethod.Pbkdf2Sha256V1,
        passphraseRecoveryOptIn: true,
        managedDomInputExceptionApproved: true,
        prfFailedAutoFallback: true,
      }),
    ErrorCode.ERR_PASSPHRASE_NOT_OPTED_IN
  );

  // Missing managed DOM input exception approval MUST be rejected
  await expectErrorCode(
    () =>
      derivePassphraseWrappingKey({
        passphraseBytes: pwd,
        salt,
        wrappingMethod: WrappingMethod.Pbkdf2Sha256V1,
        passphraseRecoveryOptIn: true,
        managedDomInputExceptionApproved: false,
      }),
    ErrorCode.ERR_PASSPHRASE_NOT_OPTED_IN
  );

  // Pinned PBKDF2-SHA256 600,000 iterations succeeds when explicitly opted in
  const { wrappingKey, kdfParams } = await derivePassphraseWrappingKey({
    passphraseBytes: pwd,
    salt,
    wrappingMethod: WrappingMethod.Pbkdf2Sha256V1,
    kdfParams: PINNED_PBKDF2_PARAMS,
    passphraseRecoveryOptIn: true,
    managedDomInputExceptionApproved: true,
  });
  assert.equal(wrappingKey.extractable, false);

  const secretScalar = new Uint8Array(32).fill(0x21);
  const retainedSalts = new Set();
  const retainedIvs = new Set();
  const pubHex = "02" + "33".repeat(32);

  const envelope = await sealSecp256k1Envelope({
    secretScalar32: secretScalar,
    wrappingKey,
    wrappingMethod: WrappingMethod.Pbkdf2Sha256V1,
    vaultId: "vault-secp-1",
    keyId: "secp-ecdsa-1",
    epoch: 1,
    algorithm: KeyAlgorithm.Secp256k1Ecdsa,
    kdfParams,
    publicKeyHex: pubHex,
    salt,
    retainedSalts,
    retainedIvs,
  });

  // Salt reuse against retained metadata rejected
  await expectErrorCode(
    () =>
      sealSecp256k1Envelope({
        secretScalar32: secretScalar,
        wrappingKey,
        wrappingMethod: WrappingMethod.Pbkdf2Sha256V1,
        vaultId: "vault-secp-1",
        keyId: "secp-ecdsa-1",
        epoch: 1,
        algorithm: KeyAlgorithm.Secp256k1Ecdsa,
        kdfParams,
        publicKeyHex: pubHex,
        salt,
        retainedSalts,
        retainedIvs,
      }),
    ErrorCode.ERR_ENTROPY_INVALID
  );

  // Clean unwrap matches scalar
  const opened = await openSecp256k1Envelope({
    envelope,
    wrappingKey,
    expected: { vaultId: "vault-secp-1", keyId: "secp-ecdsa-1", epoch: 1, algorithm: KeyAlgorithm.Secp256k1Ecdsa },
  });
  assert.equal(bytesToHex(opened), bytesToHex(secretScalar));

  // Cross-algorithm misuse (ECDSA envelope used for BIP-340) rejected
  await expectErrorCode(
    () =>
      openSecp256k1Envelope({
        envelope,
        wrappingKey,
        expected: { algorithm: KeyAlgorithm.Secp256k1Bip340 },
      }),
    ErrorCode.ERR_KEY_MISMATCH
  );

  // Tampered AAD (epoch modified) rejected
  await expectErrorCode(
    () => openSecp256k1Envelope({ envelope: { ...envelope, epoch: 2 }, wrappingKey }),
    ErrorCode.ERR_ENVELOPE_AUTH_FAILED
  );

  // Corrupted GCM auth tag rejected
  const badCt = envelope.ciphertextHex.slice(0, -2) + (envelope.ciphertextHex.endsWith("ff") ? "00" : "ff");
  await expectErrorCode(
    () => openSecp256k1Envelope({ envelope: { ...envelope, ciphertextHex: badCt }, wrappingKey }),
    ErrorCode.ERR_ENVELOPE_AUTH_FAILED
  );

  // Wrong passphrase rejected
  const { wrappingKey: wrongKey } = await derivePassphraseWrappingKey({
    passphraseBytes: new TextEncoder().encode("wrong-passphrase-attempt!"),
    salt,
    wrappingMethod: WrappingMethod.Pbkdf2Sha256V1,
    kdfParams: PINNED_PBKDF2_PARAMS,
    passphraseRecoveryOptIn: true,
    managedDomInputExceptionApproved: true,
  });
  await expectErrorCode(() => openSecp256k1Envelope({ envelope, wrappingKey: wrongKey }), ErrorCode.ERR_ENVELOPE_AUTH_FAILED);
});

// ==================== 6. WebAuthn PRF Admission Boundary ====================

await test("webauthn_prf: strict assertion verification, exact 32B PRF, HKDF unwrap + PRF buffer wipe, Permissions Policy checks", async () => {
  const rpId = "signer.example";
  const origin = "https://signer.example";
  const challenge = new Uint8Array(32).fill(0x55);
  const credentialId = new Uint8Array(16).fill(0xaa);
  const prf32 = new Uint8Array(32);
  globalThis.crypto.getRandomValues(prf32);
  prf32[0] |= 1;

  // Positive simulated assertion boundary (explicitly labeled simulated_test_boundary)
  const good = await buildSignedSimulatedWebAuthnAssertion({
    rpId,
    origin,
    challenge,
    credentialId,
    flags: 0x05, // UP | UV
    prfFirstBytes: new Uint8Array(prf32),
  });
  const verified = await verifyWebAuthnPrfAssertion({
    assertion: good.assertion,
    expectedRpId: rpId,
    expectedOrigin: origin,
    expectedChallenge: challenge,
    expectedCredentialId: credentialId,
    assertionVerifyKey: good.verifyKey,
    authenticatorKind: "simulated_test_boundary",
  });
  assert.equal(verified.verified, true);
  assert.equal(verified.authenticatorKind, "simulated_test_boundary");
  assert.equal(verified.signatureVerified, true);

  // Derive non-extractable AES-GCM key via HKDF-SHA-256 and confirm PRF ArrayBuffer is wiped & OR-verified
  const salt = new Uint8Array(16).fill(0x77);
  const { wrappingKey, prfClearReceipt } = await deriveNonExtractableAesKeyFromPrf({
    prfOutput: verified.prfOutput,
    salt,
    vaultId: "vault-prf-1",
    keyId: "key-prf-1",
    epoch: 1,
  });
  assert.equal(wrappingKey.extractable, false);
  assert.equal(prfClearReceipt.orReduction, 0);
  assert.equal(isAllZero(verified.prfOutput), true, "Owned PRF buffer was not zeroed!");

  // Negative controls:
  // 1. Absent PRF output
  const noPrf = await buildSignedSimulatedWebAuthnAssertion({ rpId, origin, challenge, credentialId, flags: 0x05, prfFirstBytes: undefined });
  await expectErrorCode(
    () => verifyWebAuthnPrfAssertion({ assertion: noPrf.assertion, expectedRpId: rpId, expectedOrigin: origin, expectedChallenge: challenge, expectedCredentialId: credentialId, assertionVerifyKey: noPrf.verifyKey, authenticatorKind: "simulated_test_boundary" }),
    ErrorCode.ERR_WEBAUTHN_PRF_INVALID
  );
  // 2. Wrong PRF length (16B instead of 32B)
  const shortPrf = await buildSignedSimulatedWebAuthnAssertion({ rpId, origin, challenge, credentialId, flags: 0x05, prfFirstBytes: new Uint8Array(16).fill(1) });
  await expectErrorCode(
    () => verifyWebAuthnPrfAssertion({ assertion: shortPrf.assertion, expectedRpId: rpId, expectedOrigin: origin, expectedChallenge: challenge, expectedCredentialId: credentialId, assertionVerifyKey: shortPrf.verifyKey, authenticatorKind: "simulated_test_boundary" }),
    ErrorCode.ERR_WEBAUTHN_PRF_INVALID
  );
  // 3. Missing UV flag (only UP=0x01)
  const noUv = await buildSignedSimulatedWebAuthnAssertion({ rpId, origin, challenge, credentialId, flags: 0x01, prfFirstBytes: new Uint8Array(prf32) });
  await expectErrorCode(
    () => verifyWebAuthnPrfAssertion({ assertion: noUv.assertion, expectedRpId: rpId, expectedOrigin: origin, expectedChallenge: challenge, expectedCredentialId: credentialId, assertionVerifyKey: noUv.verifyKey, authenticatorKind: "simulated_test_boundary" }),
    ErrorCode.ERR_WEBAUTHN_FAILED
  );
  // 4. Wrong origin
  const wrongOrigin = await buildSignedSimulatedWebAuthnAssertion({ rpId, origin: "https://evil.example", challenge, credentialId, flags: 0x05, prfFirstBytes: new Uint8Array(prf32) });
  await expectErrorCode(
    () => verifyWebAuthnPrfAssertion({ assertion: wrongOrigin.assertion, expectedRpId: rpId, expectedOrigin: origin, expectedChallenge: challenge, expectedCredentialId: credentialId, assertionVerifyKey: wrongOrigin.verifyKey, authenticatorKind: "simulated_test_boundary" }),
    ErrorCode.ERR_WEBAUTHN_FAILED
  );
  // 5. Tampered signature
  const badSig = await buildSignedSimulatedWebAuthnAssertion({ rpId, origin, challenge, credentialId, flags: 0x05, prfFirstBytes: new Uint8Array(prf32), tamperSignature: true });
  await expectErrorCode(
    () => verifyWebAuthnPrfAssertion({ assertion: badSig.assertion, expectedRpId: rpId, expectedOrigin: origin, expectedChallenge: challenge, expectedCredentialId: credentialId, assertionVerifyKey: badSig.verifyKey, authenticatorKind: "simulated_test_boundary" }),
    ErrorCode.ERR_WEBAUTHN_FAILED
  );
  // 6. Framed assertion with unallowlisted topOrigin rejected; allowlisted topOrigin admitted
  const framedBad = await buildSignedSimulatedWebAuthnAssertion({ rpId, origin, challenge, credentialId, flags: 0x05, prfFirstBytes: new Uint8Array(prf32), crossOrigin: true, topOrigin: "https://unlisted.example" });
  await expectErrorCode(
    () => verifyWebAuthnPrfAssertion({ assertion: framedBad.assertion, expectedRpId: rpId, expectedOrigin: origin, expectedChallenge: challenge, expectedCredentialId: credentialId, isFramed: true, allowlistedTopOrigins: ["https://dapp.example"], assertionVerifyKey: framedBad.verifyKey, authenticatorKind: "simulated_test_boundary" }),
    ErrorCode.ERR_WEBAUTHN_FAILED
  );
  const framedGood = await buildSignedSimulatedWebAuthnAssertion({ rpId, origin, challenge, credentialId, flags: 0x05, prfFirstBytes: new Uint8Array(prf32), crossOrigin: true, topOrigin: "https://dapp.example" });
  const framedRes = await verifyWebAuthnPrfAssertion({ assertion: framedGood.assertion, expectedRpId: rpId, expectedOrigin: origin, expectedChallenge: challenge, expectedCredentialId: credentialId, isFramed: true, allowlistedTopOrigins: ["https://dapp.example"], assertionVerifyKey: framedGood.verifyKey, authenticatorKind: "simulated_test_boundary" });
  assert.equal(framedRes.verified, true);

  // 7. Separate create vs get Permissions Policy & framed conditional creation rejected
  assert.equal(evaluateWebAuthnPolicy({ operation: "create", isTopLevel: false, permissionsPolicy: { publickeyCredentialsCreate: true }, conditional: true, hasTransientActivation: true }).admitted, false);
  assert.equal(evaluateWebAuthnPolicy({ operation: "create", isTopLevel: false, permissionsPolicy: { publickeyCredentialsCreate: false, publickeyCredentialsGet: true }, conditional: false, hasTransientActivation: true }).fallbackToTopLevel, true);
  assert.equal(evaluateWebAuthnPolicy({ operation: "get", isTopLevel: false, permissionsPolicy: { publickeyCredentialsGet: true }, hasTransientActivation: true }).admitted, true);
});

// ==================== 7. OPFS Dual-Slot A/B WAL & Exclusive Lock ====================

await test("opfs_wal: exclusive lock contention, torn inactive slot recovery, corrupt MAC, divergent equal gen, regression, unresolved reservation fence", async () => {
  const vaultId = "vault-wal-test";
  const slots = new InMemorySlotBackend();
  const keyStore = new InMemoryJournalKeyStore();
  const locks = new InMemoryExclusiveLockManager();
  const wal = new OpfsDualSlotWal({ vaultId, slotBackend: slots, keyStore, locksManager: locks });

  await wal.initializeVault({ keyId: "k-wal", epoch: 1, keyBindingDigest: "1".repeat(64) });

  // Concurrent lock contention serialized strictly (maxConcurrentObserved === 1)
  await Promise.all([
    wal.withExclusiveVaultLock(() => new Promise((r) => setTimeout(r, 40))),
    wal.withExclusiveVaultLock(() => new Promise((r) => setTimeout(r, 40))),
  ]);
  assert.equal(locks.maxConcurrentObserved, 1);

  // Torn inactive slot write on failed flush recovers cleanly to intact active slot A
  slots.failNextFlush = true;
  await expectErrorCode(
    () => wal.withExclusiveVaultLock(() => wal.reserveAttemptLocked({ requestId: generateRandomId128(), inputDigest: "2".repeat(64), keyId: "k-wal", epoch: 1, keyBindingDigest: "1".repeat(64) })),
    ErrorCode.ERR_STORAGE_FAILURE
  );
  const recTorn = await wal.recover();
  assert.equal(recTorn.activeSlot, "A");
  assert.equal(recTorn.recoveredFromTornInactiveSlot, true);
  assert.equal(recTorn.wholeStoreFreshness, "NonUpgradableEvidence");

  // Unresolved Reserved attempt survives recovery as consumed & fenced
  const reqUnresolved = generateRandomId128();
  await wal.withExclusiveVaultLock(() =>
    wal.reserveAttemptLocked({ requestId: reqUnresolved, inputDigest: "3".repeat(64), keyId: "k-wal", epoch: 1, keyBindingDigest: "1".repeat(64) })
  );
  const recUnres = await wal.recover();
  assert.equal(recUnres.unresolvedReserved, true);
  assert.equal(recUnres.unresolvedRequestId, reqUnresolved);
  assert.ok(recUnres.replayFenceIds.includes(reqUnresolved));
  // Retrying the unresolved requestId MUST be rejected with ERR_REPLAY_DETECTED
  await expectErrorCode(
    () => wal.withExclusiveVaultLock(() => wal.reserveAttemptLocked({ requestId: reqUnresolved, inputDigest: "3".repeat(64), keyId: "k-wal", epoch: 1, keyBindingDigest: "1".repeat(64) })),
    ErrorCode.ERR_REPLAY_DETECTED
  );

  // Snapshot older slots before advancing -> simulate whole-store rollback regression detection when trustedMinGeneration known
  const snapA = new Uint8Array(slots.slots.A);
  const snapB = new Uint8Array(slots.slots.B);
  const reqNext = generateRandomId128();
  await wal.withExclusiveVaultLock(() =>
    wal.reserveAttemptLocked({ requestId: reqNext, inputDigest: "4".repeat(64), keyId: "k-wal", epoch: 1, keyBindingDigest: "1".repeat(64) })
  );

  // Restore older slots into the SAME live wal instance (which holds trustedMinGeneration=3) -> regression rejected!
  slots.injectRawSlot("A", snapA);
  slots.injectRawSlot("B", snapB);
  await expectErrorCode(() => wal.recover(), ErrorCode.ERR_WAL_REGRESSION);

  // Fresh WAL instance on divergent equal-generation slots -> ERR_WAL_DIVERGENT
  const divSlots = new InMemorySlotBackend();
  const divWal = new OpfsDualSlotWal({ vaultId: "vault-div", slotBackend: divSlots, keyStore, locksManager: locks });
  const macKey = await keyStore.provisionKey("vault-div");
  const rec1 = await encodeAuthenticatedWalRecord({ vaultId: "vault-div", keyId: "k", epoch: 1, generation: 2n, attemptCounter: 1n, prevRecordDigest: "0".repeat(64), requestId: generateRandomId128(), inputDigest: "a".repeat(64), state: WalRecordState.Reserved, keyBindingDigest: "1".repeat(64), replayFenceIds: [] }, macKey);
  const rec2 = await encodeAuthenticatedWalRecord({ vaultId: "vault-div", keyId: "k", epoch: 1, generation: 2n, attemptCounter: 2n, prevRecordDigest: "0".repeat(64), requestId: generateRandomId128(), inputDigest: "b".repeat(64), state: WalRecordState.Reserved, keyBindingDigest: "1".repeat(64), replayFenceIds: [] }, macKey);
  divSlots.injectRawSlot("A", rec1.frame);
  divSlots.injectRawSlot("B", rec2.frame);
  await expectErrorCode(() => divWal.recover(), ErrorCode.ERR_WAL_DIVERGENT);

  // Corrupted HMAC tag -> ERR_WAL_CORRUPT
  const badMacSlots = new InMemorySlotBackend();
  const badMacWal = new OpfsDualSlotWal({ vaultId: "vault-mac", slotBackend: badMacSlots, keyStore, locksManager: locks });
  await badMacWal.initializeVault({ keyId: "k", epoch: 1, keyBindingDigest: "1".repeat(64) });
  badMacSlots.slots.A[badMacSlots.slots.A.byteLength - 1] ^= 0xff;
  await expectErrorCode(() => badMacWal.recover(), ErrorCode.ERR_WAL_CORRUPT);

  // Missing journal key -> ERR_WAL_MISSING_KEY
  await keyStore.deleteKey("vault-mac");
  const missingKeyWal = new OpfsDualSlotWal({ vaultId: "vault-mac", slotBackend: badMacSlots, keyStore, locksManager: locks });
  await expectErrorCode(() => missingKeyWal.recover(), ErrorCode.ERR_WAL_MISSING_KEY);

  // EphemeralSessionMode touches zero OPFS/IDB and enforces single attempt
  const eph = new EphemeralSessionCustody("eph-1");
  const rep = eph.consumeSingleAttempt(generateRandomId128());
  assert.equal(rep.opfsTouched, false);
  assert.equal(rep.indexedDbTouched, false);
  assert.equal(rep.transientScope, true);
  await expectErrorCode(() => eph.consumeSingleAttempt(generateRandomId128()), ErrorCode.ERR_SINGLE_ATTEMPT_VIOLATION);
});

// ==================== 8. Wasm Linear-Memory Mutants (Omitted-Wipe, Worker Death, Zero Entropy, Re-entry) ====================

await test("wasm_mutants: catches omitted_wipe BEFORE host fallback, fences worker death, rejects zero entropy & manifest mismatch", async () => {
  // 1. Manifest SHA-256 tamper rejected
  const rawWasm = decodeEmbeddedWasmBytes();
  await expectErrorCode(
    () =>
      instantiateVerifiedWasmBytes({
        wasmBytes: rawWasm,
        expectedSha256: "0".repeat(64),
        artifactKind: PRODUCTION_ARTIFACT_KIND,
      }),
    ErrorCode.ERR_WASM_MANIFEST_MISMATCH
  );

  // 2. Omitted-wipe mutant caught BEFORE host fallback (no signature, no Completed commit!)
  const vaultId = "vault-mutants";
  const slots = new InMemorySlotBackend();
  const keyStore = new InMemoryJournalKeyStore();
  const locks = new InMemoryExclusiveLockManager();
  const wal = new OpfsDualSlotWal({ vaultId, slotBackend: slots, keyStore, locksManager: locks });
  const handleStore = new InMemoryP256HandleStore();
  const enrolled = await enrollPersistentP256Identity({ vaultId, keyId: "k-mut", epoch: 1, wal, handleStore });

  const canonical = buildCanonicalTranscript({
    algorithm: KeyAlgorithm.P256Ecdsa,
    profile: SigningProfile.P256TranscriptP1363,
    relyingOrigin: "https://dapp.example",
    purpose: "mutant-test",
    payload: new TextEncoder().encode("test-omitted-wipe"),
  });
  const digestHex = bytesToHex(await sha256(canonical));

  const reqOmit = generateRandomId128();
  const omitErr = await expectErrorCode(
    () =>
      executeSingleSigningAttempt({
        workerId: "w-omit",
        requestId: reqOmit,
        inputDigestHex: digestHex,
        custodyMode: CustodyMode.PersistentOpfs,
        profile: SigningProfile.P256TranscriptP1363,
        canonicalInputBytes: canonical,
        keyId: "k-mut",
        keyEpoch: 1,
        vaultId,
        publicKeyHex: enrolled.registeredKey.publicKeyHex,
        keyBindingDigest: enrolled.registeredKey.publicKeyDigestHex,
        p256HandleStore: handleStore,
        wal,
        wasmLoader: (opts) => instantiateTestWasmSigner({ ...opts, useOmittedWipeMutant: true }),
      }),
    ErrorCode.ERR_OMITTED_WIPE_DETECTED
  );
  assert.ok(omitErr.details.preFallbackSecretOr !== 0);
  assert.equal(omitErr.details.fullMemoryOr, 0, "Host fallback must still zero full 4 MiB memory on error!");

  // Verify WAL stayed in Reserved (NOT Completed!) and fenced reqOmit
  const recAfterOmit = await wal.recover();
  assert.equal(recAfterOmit.latest.state, WalRecordState.Reserved);
  assert.equal(recAfterOmit.unresolvedRequestId, reqOmit);

  // 3. Worker death before cleanup -> ERR_WORKER_DIED, no signature, attempt fenced in WAL
  const reqDeath = generateRandomId128();
  await expectErrorCode(
    () =>
      executeSingleSigningAttempt({
        workerId: "w-death",
        requestId: reqDeath,
        inputDigestHex: digestHex,
        custodyMode: CustodyMode.PersistentOpfs,
        profile: SigningProfile.P256TranscriptP1363,
        canonicalInputBytes: canonical,
        keyId: "k-mut",
        keyEpoch: 1,
        vaultId,
        publicKeyHex: enrolled.registeredKey.publicKeyHex,
        keyBindingDigest: enrolled.registeredKey.publicKeyDigestHex,
        p256HandleStore: handleStore,
        wal,
        wasmLoader: async (opts) => {
          const inst = await instantiatePinnedWasmSigner(opts);
          return {
            ...inst,
            exports: {
              ...inst.exports,
              ws_clear() {
                throw new SigningError(
                  ErrorCode.ERR_WORKER_DIED,
                  "Simulated worker death before cleanup acknowledgment",
                  { requestId: reqDeath }
                );
              },
            },
          };
        },
      }),
    ErrorCode.ERR_WORKER_DIED
  );
  const recAfterDeath = await wal.recover();
  assert.equal(recAfterDeath.latest.state, WalRecordState.Reserved);
  assert.equal(recAfterDeath.unresolvedRequestId, reqDeath);

  // 4. All-zero entropy rejected on secp256k1 (via zero-returning test cryptoObj, zero production hook!)
  const zeroEntropyCrypto = {
    subtle: globalThis.crypto.subtle,
    getRandomValues(arr) {
      if (arr.byteLength === 256) {
        arr.fill(0);
        return arr;
      }
      return globalThis.crypto.getRandomValues(arr);
    },
  };
  await expectErrorCode(
    () =>
      executeSingleSigningAttempt({
        workerId: "w-zero-ent",
        requestId: generateRandomId128(),
        inputDigestHex: "9".repeat(64),
        custodyMode: CustodyMode.EphemeralSessionMode,
        profile: SigningProfile.Bip340Message32,
        canonicalInputBytes: new Uint8Array(32).fill(5),
        keyId: "eph-bip340",
        keyEpoch: 1,
        cryptoObj: zeroEntropyCrypto,
      }),
    ErrorCode.ERR_ENTROPY_INVALID
  );
});

// ==================== 9. All 6 Signing Profiles Cross-Verified Independently ====================

await test("all_six_profiles: real MoonBit Wasm signatures across P-256, secp256k1 ECDSA, CIP-49 & BIP-340 cross-verify independently", async () => {
  if (WASM_ARTIFACT_KIND !== "moonbit_production_wasm") {
    console.log("    (skipping live crypto cross-verify in abi_harness_wasm mode)");
    return;
  }

  // 1 & 2: P-256 P1363 + Strict DER
  const p256MsgP1363 = buildCanonicalTranscript({
    algorithm: KeyAlgorithm.P256Ecdsa,
    profile: SigningProfile.P256TranscriptP1363,
    relyingOrigin: "https://dapp.example",
    purpose: "all-six-p256-p1363",
    payload: new TextEncoder().encode("p256-p1363-payload"),
  });
  const resP256P1363 = await executeSingleSigningAttempt({
    workerId: "w-all6-p1",
    requestId: generateRandomId128(),
    inputDigestHex: bytesToHex(await sha256(p256MsgP1363)),
    custodyMode: CustodyMode.EphemeralSessionMode,
    profile: SigningProfile.P256TranscriptP1363,
    canonicalInputBytes: p256MsgP1363,
    keyId: "eph-p256-1",
    keyEpoch: 1,
  });
  assert.equal(verifyP256LowSP1363(hexToBytes(resP256P1363.publicKeyHex), p256MsgP1363, resP256P1363.signature).ok, true);

  const p256MsgDer = buildCanonicalTranscript({
    algorithm: KeyAlgorithm.P256Ecdsa,
    profile: SigningProfile.P256TranscriptStrictDer,
    relyingOrigin: "https://dapp.example",
    purpose: "all-six-p256-der",
    payload: new TextEncoder().encode("p256-der-payload"),
  });
  const resP256Der = await executeSingleSigningAttempt({
    workerId: "w-all6-p2",
    requestId: generateRandomId128(),
    inputDigestHex: bytesToHex(await sha256(p256MsgDer)),
    custodyMode: CustodyMode.EphemeralSessionMode,
    profile: SigningProfile.P256TranscriptStrictDer,
    canonicalInputBytes: p256MsgDer,
    keyId: "eph-p256-2",
    keyEpoch: 1,
  });
  assert.equal(verifyP256StrictLowSDer(hexToBytes(resP256Der.publicKeyHex), p256MsgDer, resP256Der.signature).ok, true);

  // 3, 4, 5: Persistent secp256k1 ECDSA (P1363, Strict DER, CIP-49 authorized digest) via encrypted envelope + OPFS WAL
  const secretEcdsa = new Uint8Array(32);
  globalThis.crypto.getRandomValues(secretEcdsa);
  secretEcdsa[0] &= 0x7f;
  secretEcdsa[31] |= 0x01;
  const pubEcdsa33 = deriveSecp256k1PubkeyCompressed(secretEcdsa);
  const pubEcdsaHex = bytesToHex(pubEcdsa33);

  const prf32 = new Uint8Array(32);
  globalThis.crypto.getRandomValues(prf32);
  prf32[0] |= 1;
  const envSalt = new Uint8Array(16);
  globalThis.crypto.getRandomValues(envSalt);
  envSalt[0] |= 1;
  const { wrappingKey } = await deriveNonExtractableAesKeyFromPrf({
    prfOutput: prf32,
    salt: envSalt,
    vaultId: "vault-secp-all6",
    keyId: "secp-ecdsa-all6",
    epoch: 1,
  });
  const retainedSaltsAll6 = new Set();
  const retainedIvsAll6 = new Set();
  const ecdsaEnv = await sealSecp256k1Envelope({
    secretScalar32: secretEcdsa,
    wrappingKey,
    wrappingMethod: WrappingMethod.WebAuthnPrfV1,
    vaultId: "vault-secp-all6",
    keyId: "secp-ecdsa-all6",
    epoch: 1,
    algorithm: KeyAlgorithm.Secp256k1Ecdsa,
    kdfParams: { hkdf: "SHA-256" },
    publicKeyHex: pubEcdsaHex,
    salt: envSalt,
    retainedSalts: retainedSaltsAll6,
    retainedIvs: retainedIvsAll6,
  });

  const slots = new InMemorySlotBackend();
  const keyStore = new InMemoryJournalKeyStore();
  const locks = new InMemoryExclusiveLockManager();
  const wal = new OpfsDualSlotWal({ vaultId: "vault-secp-all6", slotBackend: slots, keyStore, locksManager: locks });
  const keyBindingDigest = bytesToHex(await sha256(pubEcdsa33));
  await wal.initializeVault({ keyId: "secp-ecdsa-all6", epoch: 1, keyBindingDigest });

  // Profile 3: Secp256k1TranscriptP1363
  const secpTxP1363 = buildCanonicalTranscript({
    algorithm: KeyAlgorithm.Secp256k1Ecdsa,
    profile: SigningProfile.Secp256k1TranscriptP1363,
    relyingOrigin: "https://dapp.example",
    purpose: "all-six-secp-p1363",
    payload: new TextEncoder().encode("secp256k1-p1363-payload"),
  });
  const resSecpP1363 = await executeSingleSigningAttempt({
    workerId: "w-all6-s3",
    requestId: generateRandomId128(),
    inputDigestHex: bytesToHex(await sha256(secpTxP1363)),
    custodyMode: CustodyMode.PersistentOpfs,
    profile: SigningProfile.Secp256k1TranscriptP1363,
    canonicalInputBytes: secpTxP1363,
    keyId: "secp-ecdsa-all6",
    keyEpoch: 1,
    vaultId: "vault-secp-all6",
    publicKeyHex: pubEcdsaHex,
    keyBindingDigest,
    secp256k1Envelope: ecdsaEnv,
    wrappingKey,
    wal,
  });
  assert.equal(verifySecp256k1LowSP1363(pubEcdsa33, secpTxP1363, resSecpP1363.signature).ok, true);

  // Profile 4: Secp256k1TranscriptStrictDer
  const secpTxDer = buildCanonicalTranscript({
    algorithm: KeyAlgorithm.Secp256k1Ecdsa,
    profile: SigningProfile.Secp256k1TranscriptStrictDer,
    relyingOrigin: "https://dapp.example",
    purpose: "all-six-secp-der",
    payload: new TextEncoder().encode("secp256k1-der-payload"),
  });
  const resSecpDer = await executeSingleSigningAttempt({
    workerId: "w-all6-s4",
    requestId: generateRandomId128(),
    inputDigestHex: bytesToHex(await sha256(secpTxDer)),
    custodyMode: CustodyMode.PersistentOpfs,
    profile: SigningProfile.Secp256k1TranscriptStrictDer,
    canonicalInputBytes: secpTxDer,
    keyId: "secp-ecdsa-all6",
    keyEpoch: 1,
    vaultId: "vault-secp-all6",
    publicKeyHex: pubEcdsaHex,
    keyBindingDigest,
    secp256k1Envelope: ecdsaEnv,
    wrappingKey,
    wal,
  });
  assert.equal(verifySecp256k1StrictLowSDer(pubEcdsa33, secpTxDer, resSecpDer.signature).ok, true);

  // Profile 5: Secp256k1Cip49Digest (authorized 32-byte digest, NOT re-hashed)
  const cip49Preimage = new TextEncoder().encode("cardano-cip49-authorized-digest-preimage");
  const cip49Digest32 = await sha256(cip49Preimage);
  const resCip49 = await executeSingleSigningAttempt({
    workerId: "w-all6-s5",
    requestId: generateRandomId128(),
    inputDigestHex: bytesToHex(cip49Digest32),
    custodyMode: CustodyMode.PersistentOpfs,
    profile: SigningProfile.Secp256k1Cip49Digest,
    canonicalInputBytes: cip49Digest32,
    prehashAuthorized: true,
    keyId: "secp-ecdsa-all6",
    keyEpoch: 1,
    vaultId: "vault-secp-all6",
    publicKeyHex: pubEcdsaHex,
    keyBindingDigest,
    secp256k1Envelope: ecdsaEnv,
    wrappingKey,
    wal,
  });
  assert.equal(verifySecp256k1LowSP1363(pubEcdsa33, cip49Preimage, resCip49.signature).ok, true);

  // Profile 6: Bip340Message32 (separate enrollment key!)
  const secretBip340 = new Uint8Array(32);
  globalThis.crypto.getRandomValues(secretBip340);
  secretBip340[0] &= 0x7f;
  secretBip340[31] |= 0x01;
  const pubBip340 = deriveBip340PubkeyXOnly(secretBip340);
  const pubBip340Hex = bytesToHex(pubBip340);
  const msg32 = await sha256(new TextEncoder().encode("bip340-schnorr-32b-message"));

  const resBip340 = await executeSingleSigningAttempt({
    workerId: "w-all6-s6",
    requestId: generateRandomId128(),
    inputDigestHex: bytesToHex(msg32),
    custodyMode: CustodyMode.EphemeralSessionMode,
    profile: SigningProfile.Bip340Message32,
    canonicalInputBytes: msg32,
    keyId: "eph-bip340-all6",
    keyEpoch: 1,
  });
  assert.equal(verifyBip340Schnorr(hexToBytes(resBip340.publicKeyHex), msg32, resBip340.signature).ok, true);

  // Also test persistent BIP-340 envelope signing against derived x-only pubkey
  const prfBip = new Uint8Array(32);
  globalThis.crypto.getRandomValues(prfBip);
  prfBip[0] |= 1;
  const saltBip = new Uint8Array(16);
  globalThis.crypto.getRandomValues(saltBip);
  saltBip[0] |= 1;
  const { wrappingKey: wrapBip } = await deriveNonExtractableAesKeyFromPrf({
    prfOutput: prfBip,
    salt: saltBip,
    vaultId: "vault-bip340-all6",
    keyId: "bip340-key-all6",
    epoch: 1,
  });
  const bipEnv = await sealSecp256k1Envelope({
    secretScalar32: secretBip340,
    wrappingKey: wrapBip,
    wrappingMethod: WrappingMethod.WebAuthnPrfV1,
    vaultId: "vault-bip340-all6",
    keyId: "bip340-key-all6",
    epoch: 1,
    algorithm: KeyAlgorithm.Secp256k1Bip340,
    kdfParams: { hkdf: "SHA-256" },
    publicKeyHex: pubBip340Hex,
    salt: saltBip,
    retainedSalts: retainedSaltsAll6,
    retainedIvs: retainedIvsAll6,
  });
  const bipWal = new OpfsDualSlotWal({ vaultId: "vault-bip340-all6", slotBackend: new InMemorySlotBackend(), keyStore, locksManager: locks });
  const bipBind = bytesToHex(await sha256(pubBip340));
  await bipWal.initializeVault({ keyId: "bip340-key-all6", epoch: 1, keyBindingDigest: bipBind });
  const resBipPersist = await executeSingleSigningAttempt({
    workerId: "w-all6-s6p",
    requestId: generateRandomId128(),
    inputDigestHex: bytesToHex(msg32),
    custodyMode: CustodyMode.PersistentOpfs,
    profile: SigningProfile.Bip340Message32,
    canonicalInputBytes: msg32,
    keyId: "bip340-key-all6",
    keyEpoch: 1,
    vaultId: "vault-bip340-all6",
    publicKeyHex: pubBip340Hex,
    keyBindingDigest: bipBind,
    secp256k1Envelope: bipEnv,
    wrappingKey: wrapBip,
    wal: bipWal,
  });
  assert.equal(verifyBip340Schnorr(pubBip340, msg32, resBipPersist.signature).ok, true);
});

// ==================== 10. Round-1 Audit Hardening Regressions ====================

await test("round1_regressions_entropy_and_wasm_surface: keygen consumes entropy (-16 without refill), independent ephemeral bridges, exact export set equality, receipt pinning", async () => {
  // 1. Calling ws_keygen_secp256k1 followed by ws_begin + ws_sign_once WITHOUT refilling ENTROPY_PTR MUST return -16!
  const inst = await instantiatePinnedWasmSigner();
  const u8 = new Uint8Array(inst.memory.buffer);
  const kgEnt = new Uint8Array(256);
  globalThis.crypto.getRandomValues(kgEnt);
  for (let i = 0; i < 256; i += 16) kgEnt[i] = (kgEnt[i] & 0x7f) | 1;
  u8.set(kgEnt, ABI_CONSTANTS.ENTROPY_PTR);
  assert.equal(inst.exports.ws_keygen_secp256k1(3), 0);
  // ENTROPY_PTR must now be completely zeroed inside linear memory
  assert.equal(isAllZero(u8.subarray(ABI_CONSTANTS.ENTROPY_PTR, ABI_CONSTANTS.ENTROPY_PTR + 256)), true);
  const pkLen = inst.exports.ws_last_pubkey_len();
  assert.equal(pkLen, 33);
  const pk33 = new Uint8Array(u8.subarray(ABI_CONSTANTS.PUBKEY_OUT_PTR, ABI_CONSTANTS.PUBKEY_OUT_PTR + 33));
  const msg = new TextEncoder().encode("keygen-no-refill-regression");
  u8.set(pk33, ABI_CONSTANTS.PUBKEY_IN_PTR);
  u8.set(msg, ABI_CONSTANTS.TRANSCRIPT_PTR);
  assert.equal(inst.exports.ws_begin(3, 33, msg.byteLength, 256, 0), 0);
  assert.equal(inst.exports.ws_sign_once(), -16, "ws_sign_once without fresh entropy refill after keygen MUST return -16");
  assert.equal(inst.exports.ws_clear(), 0);
  // Terminal CLEARED state invariant (ws_begin after ws_clear stays state 3)
  assert.equal(inst.exports.ws_begin(3, 33, msg.byteLength, 256, 0), -10);
  assert.equal(inst.exports.ws_state(), 3);

  // 2. Ephemeral secp256k1 executeSingleSigningAttempt draws TWO independent entropy bridges and clears both!
  const ephemTx = buildCanonicalTranscript({
    algorithm: KeyAlgorithm.Secp256k1Ecdsa,
    profile: SigningProfile.Secp256k1TranscriptP1363,
    relyingOrigin: "https://dapp.example",
    purpose: "ephemeral-dual-entropy-regression",
    payload: new TextEncoder().encode("independent-keygen-and-sign-entropy"),
  });
  const ephemRes = await executeSingleSigningAttempt({
    workerId: "w-ephem-dual",
    requestId: generateRandomId128(),
    inputDigestHex: bytesToHex(await sha256(ephemTx)),
    custodyMode: CustodyMode.EphemeralSessionMode,
    profile: SigningProfile.Secp256k1TranscriptP1363,
    canonicalInputBytes: ephemTx,
    keyId: "eph-secp-dual",
    keyEpoch: 1,
  });
  const bridgeLabels = ephemRes.cleanupReceipt.bridgeBufferReceipts.map((r) => r.label);
  assert.ok(bridgeLabels.includes("keygen_entropy_256_bridge"), "missing keygen_entropy_256_bridge receipt");
  assert.ok(bridgeLabels.includes("signing_entropy_256_bridge"), "missing signing_entropy_256_bridge receipt");
  assert.equal(
    verifySecp256k1LowSP1363(hexToBytes(ephemRes.publicKeyHex), ephemTx, ephemRes.signature).ok,
    true
  );

  // 3. Extra Wasm export rejected by assertExactWasmSurface
  // Minimal valid Wasm module importing ("env","memory") 64..64 and exporting one extra symbol "ws_debug_leak"
  const extraExportWasm = new Uint8Array([
    0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00,
    // Type section: () -> i32
    0x01, 0x05, 0x01, 0x60, 0x00, 0x01, 0x7f,
    // Import section: ("env","memory") min=64 max=64
    0x02, 0x10, 0x01, 0x03, 0x65, 0x6e, 0x76, 0x06, 0x6d, 0x65, 0x6d, 0x6f, 0x72, 0x79, 0x02, 0x01, 0x40, 0x40,
    // Function section: 1 func of type 0
    0x03, 0x02, 0x01, 0x00,
    // Export section: "ws_debug_leak" -> func 0
    0x07, 0x11, 0x01, 0x0d, 0x77, 0x73, 0x5f, 0x64, 0x65, 0x62, 0x75, 0x67, 0x5f, 0x6c, 0x65, 0x61, 0x6b, 0x00, 0x00,
    // Code section: i32.const 0; end
    0x0a, 0x06, 0x01, 0x04, 0x00, 0x41, 0x00, 0x0b,
  ]);
  const extraMod = await WebAssembly.compile(extraExportWasm);
  await expectErrorCode(() => assertExactWasmSurface(extraMod), ErrorCode.ERR_WASM_MANIFEST_MISMATCH);

  // 4. verifyCleanupReceipt rejects mutant wasmSha256 and non-production artifactKind!
  await expectErrorCode(
    () =>
      verifyCleanupReceipt(
        { ...ephemRes.cleanupReceipt, wasmSha256: OMITTED_WIPE_MUTANT_SHA256 },
        { wasmSha256: WASM_SHA256, artifactKind: PRODUCTION_ARTIFACT_KIND }
      ),
    ErrorCode.ERR_WASM_MANIFEST_MISMATCH
  );
  await expectErrorCode(
    () =>
      verifyCleanupReceipt(
        { ...ephemRes.cleanupReceipt, artifactKind: OMITTED_WIPE_MUTANT_ARTIFACT_KIND },
        { wasmSha256: WASM_SHA256, artifactKind: PRODUCTION_ARTIFACT_KIND }
      ),
    ErrorCode.ERR_WASM_MANIFEST_MISMATCH
  );

  // 5. Production worker, controller, loader, and dist/wasm_bytes.mjs strictly exclude test hooks & mutants
  const prodWorkerSrc = fs.readFileSync(path.join(PKG_ROOT, "src/signing_worker.mjs"), "utf8");
  for (const forbidden of [
    "wal_write_raw_slot",
    "wal_inject_divergent_equal_gen",
    "wal_dump_raw_slots",
    "wal_hold_lock_contention",
    "testFaultInjection",
    "injectedEntropy256",
    "initialState",
  ]) {
    assert.equal(prodWorkerSrc.includes(forbidden), false, `Production signing_worker.mjs must not contain ${forbidden}`);
  }
  const prodCoreSrc = fs.readFileSync(path.join(PKG_ROOT, "src/signing_core.mjs"), "utf8");
  for (const forbidden of [
    "testFaultInjection",
    "injectedEntropy256",
    "injectedKeygenEntropy256",
    "onSimulateDeath",
    "openSecp256k1Envelope",
    "preFallbackSecretOr: 0",
    "fullMemoryOr: 0",
  ]) {
    assert.equal(prodCoreSrc.includes(forbidden), false, `Production signing_core.mjs must not contain ${forbidden}`);
  }
  const prodControllerSrc = fs.readFileSync(path.join(PKG_ROOT, "src/worker_controller.mjs"), "utf8");
  assert.equal(prodControllerSrc.includes("keepAliveForReuseTest"), false, "Production worker_controller.mjs must not contain keepAliveForReuseTest");
  const distBytesSrc = fs.readFileSync(path.join(PKG_ROOT, "dist/wasm_bytes.mjs"), "utf8");
  assert.equal(distBytesSrc.includes("OMITTED_WIPE_MUTANT"), false, "Production dist/wasm_bytes.mjs must not ship mutant bytes");
});

await test("round1_regressions_wal_envelope_prf_server: WAL no-eviction fence, mandatory keyBindingDigest & swap rejection, re-init refusal, commit consistency, envelope recoveryRoutes AAD, mandatory retained sets, KDF downgrade ban, physical WebAuthn key requirement, canonical server paths", async () => {
  const keyStore = new InMemoryJournalKeyStore();
  const locks = new InMemoryExclusiveLockManager();

  // 1. WAL initializeVault refuses re-initialization when either slot is non-empty!
  const reinitSlots = new InMemorySlotBackend();
  const reinitWal = new OpfsDualSlotWal({ vaultId: "vault-reinit", slotBackend: reinitSlots, keyStore, locksManager: locks });
  await reinitWal.initializeVault({ keyId: "k-reinit", epoch: 1, keyBindingDigest: "a".repeat(64) });
  const slotABefore = new Uint8Array(reinitSlots.slots.A);
  const slotBBefore = new Uint8Array(reinitSlots.slots.B);
  await expectErrorCode(
    () => reinitWal.initializeVault({ keyId: "k-reinit", epoch: 1, keyBindingDigest: "b".repeat(64) }),
    ErrorCode.ERR_WAL_CORRUPT
  );
  assert.equal(bytesToHex(reinitSlots.slots.A), bytesToHex(slotABefore));
  assert.equal(bytesToHex(reinitSlots.slots.B), bytesToHex(slotBBefore));

  // 2. WAL replay fence never silently evicts: reserve ID X + 65 further reservations -> X still rejected!
  const fenceSlots = new InMemorySlotBackend();
  const fenceWal = new OpfsDualSlotWal({ vaultId: "vault-fence-65", slotBackend: fenceSlots, keyStore, locksManager: locks });
  const bindDig = "c".repeat(64);
  await fenceWal.initializeVault({ keyId: "k-fence", epoch: 1, keyBindingDigest: bindDig });
  const firstReqId = generateRandomId128();
  await fenceWal.withExclusiveVaultLock(() =>
    fenceWal.reserveAttemptLocked({ requestId: firstReqId, inputDigest: "d".repeat(64), keyId: "k-fence", epoch: 1, keyBindingDigest: bindDig })
  );
  for (let i = 0; i < 65; i += 1) {
    await fenceWal.withExclusiveVaultLock(() =>
      fenceWal.reserveAttemptLocked({ requestId: generateRandomId128(), inputDigest: "e".repeat(64), keyId: "k-fence", epoch: 1, keyBindingDigest: bindDig })
    );
  }
  await expectErrorCode(
    () =>
      fenceWal.withExclusiveVaultLock(() =>
        fenceWal.reserveAttemptLocked({ requestId: firstReqId, inputDigest: "d".repeat(64), keyId: "k-fence", epoch: 1, keyBindingDigest: bindDig })
      ),
    ErrorCode.ERR_REPLAY_DETECTED
  );

  // Strict cap fail-closed: maxReplayFenceIds=64 refuses 65th with ERR_REPLAY_FENCE_FULL (no silent eviction!)
  const capWal = new OpfsDualSlotWal({
    vaultId: "vault-fence-cap",
    slotBackend: new InMemorySlotBackend(),
    keyStore,
    locksManager: locks,
    maxReplayFenceIds: 64,
  });
  await capWal.initializeVault({ keyId: "k-cap", epoch: 1, keyBindingDigest: bindDig });
  const capFirst = generateRandomId128();
  await capWal.withExclusiveVaultLock(() =>
    capWal.reserveAttemptLocked({ requestId: capFirst, inputDigest: "1".repeat(64), keyId: "k-cap", epoch: 1, keyBindingDigest: bindDig })
  );
  for (let i = 1; i < 64; i += 1) {
    await capWal.withExclusiveVaultLock(() =>
      capWal.reserveAttemptLocked({ requestId: generateRandomId128(), inputDigest: "1".repeat(64), keyId: "k-cap", epoch: 1, keyBindingDigest: bindDig })
    );
  }
  await expectErrorCode(
    () =>
      capWal.withExclusiveVaultLock(() =>
        capWal.reserveAttemptLocked({ requestId: generateRandomId128(), inputDigest: "1".repeat(64), keyId: "k-cap", epoch: 1, keyBindingDigest: bindDig })
      ),
    ErrorCode.ERR_REPLAY_FENCE_FULL
  );
  await expectErrorCode(
    () =>
      capWal.withExclusiveVaultLock(() =>
        capWal.reserveAttemptLocked({ requestId: capFirst, inputDigest: "1".repeat(64), keyId: "k-cap", epoch: 1, keyBindingDigest: bindDig })
      ),
    ErrorCode.ERR_REPLAY_DETECTED
  );

  // 3. Mandatory keyBindingDigest in reserveAttemptLocked & swapped P-256 handle detection before signing
  await expectErrorCode(
    () =>
      reinitWal.withExclusiveVaultLock(() =>
        reinitWal.reserveAttemptLocked({ requestId: generateRandomId128(), inputDigest: "1".repeat(64), keyId: "k-reinit", epoch: 1, keyBindingDigest: null })
      ),
    ErrorCode.ERR_KEY_MISMATCH
  );

  const swapWal = new OpfsDualSlotWal({ vaultId: "vault-swap", slotBackend: new InMemorySlotBackend(), keyStore, locksManager: locks });
  const swapStore = new InMemoryP256HandleStore();
  const enrolledOrig = await enrollPersistentP256Identity({ vaultId: "vault-swap", keyId: "k-swap", epoch: 1, wal: swapWal, handleStore: swapStore });
  // Swap stored IndexedDB handle with a different P-256 keypair!
  const imposter = await generateNonExtractableP256KeyPair();
  await swapStore.putIdentity({
    vaultId: "vault-swap",
    keyId: "k-swap",
    epoch: 1,
    algorithm: KeyAlgorithm.P256Ecdsa,
    privateKey: imposter.privateKey,
    publicKey: imposter.publicKey,
    publicKeyHex: imposter.publicKeyHex,
    publicKeyDigestHex: imposter.publicKeyDigestHex,
    createdAt: new Date().toISOString(),
  });
  const swapMsg = buildCanonicalTranscript({
    algorithm: KeyAlgorithm.P256Ecdsa,
    profile: SigningProfile.P256TranscriptP1363,
    relyingOrigin: "https://dapp.example",
    purpose: "swap-check",
    payload: new TextEncoder().encode("must-fail-key-binding"),
  });
  const swapDigestHex = bytesToHex(await sha256(swapMsg));
  await expectErrorCode(
    () =>
      executeSingleSigningAttempt({
        workerId: "w-swap",
        requestId: generateRandomId128(),
        inputDigestHex: swapDigestHex,
        custodyMode: CustodyMode.PersistentOpfs,
        profile: SigningProfile.P256TranscriptP1363,
        canonicalInputBytes: swapMsg,
        keyId: "k-swap",
        keyEpoch: 1,
        vaultId: "vault-swap",
        publicKeyHex: enrolledOrig.registeredKey.publicKeyHex,
        p256HandleStore: swapStore,
        wal: swapWal,
      }),
    ErrorCode.ERR_KEY_MISMATCH
  );

  // 4. commitCompletedLocked checks inputDigest and attemptCounter against reserved record!
  const commitWal = new OpfsDualSlotWal({ vaultId: "vault-commit-chk", slotBackend: new InMemorySlotBackend(), keyStore, locksManager: locks });
  await commitWal.initializeVault({ keyId: "k-chk", epoch: 1, keyBindingDigest: bindDig });
  const reqChk = generateRandomId128();
  const resv = await commitWal.withExclusiveVaultLock(() =>
    commitWal.reserveAttemptLocked({ requestId: reqChk, inputDigest: "1".repeat(64), keyId: "k-chk", epoch: 1, keyBindingDigest: bindDig })
  );
  const fakeReceipt = { preFallbackSecretOr: 0, fullMemoryOr: 0 };
  await expectErrorCode(
    () =>
      commitWal.withExclusiveVaultLock(() =>
        commitWal.commitCompletedLocked({
          requestId: reqChk,
          inputDigest: "2".repeat(64), // mismatched inputDigest!
          reservedAttemptCounter: resv.record.attemptCounter,
          cleanupReceipt: fakeReceipt,
        })
      ),
    ErrorCode.ERR_WAL_CORRUPT
  );
  await expectErrorCode(
    () =>
      commitWal.withExclusiveVaultLock(() =>
        commitWal.commitCompletedLocked({
          requestId: reqChk,
          inputDigest: "1".repeat(64),
          reservedAttemptCounter: resv.record.attemptCounter + 1n, // mismatched counter!
          cleanupReceipt: fakeReceipt,
        })
      ),
    ErrorCode.ERR_WAL_CORRUPT
  );

  // 5. Envelope: recoveryRoutes tampering fails AES-GCM AAD, missing retained sets throws, KDF downgrade rejected!
  const saltEnv = new Uint8Array(16).fill(0x42);
  const { wrappingKey: kdfKey, kdfParams } = await derivePassphraseWrappingKey({
    passphraseBytes: new TextEncoder().encode("selune-envelope-hardening-pass"),
    salt: saltEnv,
    wrappingMethod: WrappingMethod.Pbkdf2Sha256V1,
    kdfParams: PINNED_PBKDF2_PARAMS,
    passphraseRecoveryOptIn: true,
    managedDomInputExceptionApproved: true,
  });
  const pubHex = "02" + "44".repeat(32);
  const rSalts = new Set();
  const rIvs = new Set();
  await expectErrorCode(
    () =>
      sealSecp256k1Envelope({
        secretScalar32: new Uint8Array(32).fill(7),
        wrappingKey: kdfKey,
        wrappingMethod: WrappingMethod.Pbkdf2Sha256V1,
        vaultId: "v-aad",
        keyId: "k-aad",
        epoch: 1,
        algorithm: KeyAlgorithm.Secp256k1Ecdsa,
        kdfParams,
        publicKeyHex: pubHex,
        salt: saltEnv,
      }),
    ErrorCode.ERR_INVALID_REQUEST
  );
  const envRoutes = await sealSecp256k1Envelope({
    secretScalar32: new Uint8Array(32).fill(7),
    wrappingKey: kdfKey,
    wrappingMethod: WrappingMethod.Pbkdf2Sha256V1,
    vaultId: "v-aad",
    keyId: "k-aad",
    epoch: 1,
    algorithm: KeyAlgorithm.Secp256k1Ecdsa,
    kdfParams,
    publicKeyHex: pubHex,
    salt: saltEnv,
    retainedSalts: rSalts,
    retainedIvs: rIvs,
    recoveryRoutes: [WrappingMethod.Pbkdf2Sha256V1],
  });
  // Mutating recoveryRoutes MUST fail AES-GCM authentication!
  await expectErrorCode(
    () =>
      openSecp256k1Envelope({
        envelope: { ...envRoutes, recoveryRoutes: [WrappingMethod.Pbkdf2Sha256V1, WrappingMethod.WebAuthnPrfV1] },
        wrappingKey: kdfKey,
      }),
    ErrorCode.ERR_ENVELOPE_AUTH_FAILED
  );
  // Reduced KDF params rejected unconditionally (no allowTestReduced backdoor!)
  await expectErrorCode(
    () => validatePbkdf2Params({ hash: "SHA-256", iterations: 1000, saltBytes: 16, keyBits: 256 }, { allowTestReduced: true }),
    ErrorCode.ERR_KDF_PARAMS_UNSUPPORTED
  );
  await expectErrorCode(
    () => validateArgon2idParams({ memoryKiB: 1024, passes: 1, lanes: 1, saltBytes: 16, keyBits: 32 }, { allowTestReduced: true }),
    ErrorCode.ERR_KDF_PARAMS_UNSUPPORTED
  );

  // 6. Physical WebAuthn assertion without assertionVerifyKey throws ERR_WEBAUTHN_FAILED!
  const phys = await buildSignedSimulatedWebAuthnAssertion({
    rpId: "signer.example",
    origin: "https://signer.example",
    challenge: new Uint8Array(32).fill(9),
    credentialId: new Uint8Array(16).fill(8),
    flags: 0x05,
    prfFirstBytes: new Uint8Array(32).fill(5),
  });
  await expectErrorCode(
    () =>
      verifyWebAuthnPrfAssertion({
        assertion: phys.assertion,
        expectedRpId: "signer.example",
        expectedOrigin: "https://signer.example",
        expectedChallenge: new Uint8Array(32).fill(9),
        expectedCredentialId: new Uint8Array(16).fill(8),
        assertionVerifyKey: null,
        authenticatorKind: "physical",
      }),
    ErrorCode.ERR_WEBAUTHN_FAILED
  );

  // 7. Signer server rejects non-canonical URLs with 404 (no header downgrade via /web//signer.html or /web/frame%2Ehtml!)
  assert.equal(isCanonicalUrlPath("/web/signer.html"), true);
  assert.equal(isCanonicalUrlPath("/web//signer.html"), false);
  assert.equal(isCanonicalUrlPath("/web/frame%2Ehtml"), false);
  assert.equal(isCanonicalUrlPath("/web/..%2fweb/signer.html"), false);
  const srvCluster = await startSignerTestCluster();
  try {
    const rawHttpGetStatus = (host, port, rawPath) =>
      new Promise((resolve, reject) => {
        const req = http.request({ host, port, path: rawPath, method: "GET" }, (res) => {
          res.resume();
          resolve({ status: res.statusCode, headers: res.headers });
        });
        req.on("error", reject);
        req.end();
      });
    const rDoubleSlash = await rawHttpGetStatus("localhost", srvCluster.signerPort, "/web//signer.html");
    const rEncodedDot = await rawHttpGetStatus("localhost", srvCluster.signerPort, "/web/frame%2Ehtml");
    const rDotSeg = await rawHttpGetStatus("localhost", srvCluster.signerPort, "/web/./signer.html");
    const rCanonicalSigner = await rawHttpGetStatus("localhost", srvCluster.signerPort, "/web/signer.html");
    const rCanonicalFrame = await rawHttpGetStatus("localhost", srvCluster.signerPort, "/web/frame.html");
    assert.equal(rDoubleSlash.status, 404, "/web//signer.html MUST return 404");
    assert.equal(rEncodedDot.status, 404, "/web/frame%2Ehtml MUST return 404");
    assert.equal(rDotSeg.status, 404, "/web/./signer.html MUST return 404");
    assert.equal(rCanonicalSigner.status, 200);
    assert.ok(String(rCanonicalSigner.headers["content-security-policy"]).includes("frame-ancestors 'none'"));
    assert.equal(rCanonicalSigner.headers["cross-origin-opener-policy"], "same-origin");
    assert.equal(rCanonicalFrame.status, 200);
    assert.ok(String(rCanonicalFrame.headers["content-security-policy"]).includes(`frame-ancestors ${srvCluster.dappOrigin}`));
  } finally {
    await srvCluster.close();
  }
});

// ==================== 11. Hillclimb R7: BigUint64Array Wipe, Precompiled Module & Immutable Hashed Assets ====================

await test("r7_orReduceRange_biguint64: exact alignment/head/tail handling across all offsets & 4 MiB wipe", async () => {
  // Verify exact byte-OR equivalence across all 8 byteOffset alignments and tricky lengths
  const backing = new Uint8Array(256);
  for (let viewOff = 0; viewOff < 8; viewOff += 1) {
    for (const len of [0, 1, 2, 7, 8, 9, 15, 16, 17, 63, 64, 65, 71, 72, 73, 129, 200]) {
      backing.fill(0);
      const view = backing.subarray(viewOff, viewOff + len);
      assert.equal(orReduceRange(view, 0, len), 0, `expected 0 for off=${viewOff} len=${len}`);
      if (len > 0) {
        for (const pos of new Set([0, Math.min(7, len - 1), Math.floor(len / 2), len - 1])) {
          backing.fill(0);
          view[pos] = 0x81;
          assert.equal(orReduceRange(view, 0, len), 0x81, `missed byte at pos=${pos} (off=${viewOff}, len=${len})`);
        }
      }
    }
  }
  // 4 MiB full buffer wipe + single trailing/middle/leading non-zero byte detection
  const mem4M = new Uint8Array(ABI_CONSTANTS.WASM_MEMORY_BYTES);
  assert.equal(orReduceRange(mem4M, 0, mem4M.byteLength), 0);
  for (const idx of [0, 7, 4096, 12287, 2097151, 4194303]) {
    mem4M[idx] = 0x40;
    assert.equal(orReduceRange(mem4M, 0, mem4M.byteLength), 0x40, `missed 4MiB non-zero at ${idx}`);
    mem4M[idx] = 0;
  }
  assert.equal(orReduceRange(mem4M, 0, mem4M.byteLength), 0);
});

await test("r7_precompiled_module_and_immutable_asset_headers: module transfer isolation & exact cache-control policy", async () => {
  // 1. Pre-compiled WebAssembly.Module creates fresh isolated unshared 4 MiB instances
  const compiled = await compilePinnedWasmModule();
  assert.equal(compiled.wasmSha256, WASM_SHA256);
  assert.equal(compiled.artifactKind, PRODUCTION_ARTIFACT_KIND);
  assert.ok(compiled.module instanceof WebAssembly.Module);

  const instA = await instantiatePinnedWasmSigner({
    compiledModule: compiled.module,
    compiledWasmSha256: compiled.wasmSha256,
  });
  const instB = await instantiatePinnedWasmSigner({
    compiledModule: compiled.module,
    compiledWasmSha256: compiled.wasmSha256,
  });
  assert.notEqual(instA.memory.buffer, instB.memory.buffer, "precompiled instances must have distinct linear memories");
  assert.equal(instA.memory.buffer.byteLength, ABI_CONSTANTS.WASM_MEMORY_BYTES);
  assert.equal(instB.memory.buffer.byteLength, ABI_CONSTANTS.WASM_MEMORY_BYTES);

  // Mismatched SHA-256 or non-Module fails closed
  await expectErrorCode(
    () => instantiatePinnedWasmSigner({ compiledModule: compiled.module, compiledWasmSha256: "0".repeat(64) }),
    ErrorCode.ERR_WASM_MANIFEST_MISMATCH
  );
  await expectErrorCode(
    () => instantiatePinnedWasmSigner({ compiledModule: {}, compiledWasmSha256: WASM_SHA256 }),
    ErrorCode.ERR_WASM_MANIFEST_MISMATCH
  );

  // 2. Worker asset bundle hash matches live disk closure (zero drift!)
  const liveBundleSha = computeWorkerAssetBundleSha256();
  assert.equal(
    WORKER_ASSET_BUNDLE_SHA256,
    liveBundleSha,
    `WORKER_ASSET_BUNDLE_SHA256 drift: pinned=${WORKER_ASSET_BUNDLE_SHA256} live=${liveBundleSha}`
  );

  // 3. Server cache headers: HTML strictly no-store, content-hashed static .mjs/.wasm immutable, stale/HTML hashed rejected!
  const srvCluster = await startSignerTestCluster();
  try {
    const rawGet = (host, port, rawPath) =>
      new Promise((resolve, reject) => {
        const req = http.request({ host, port, path: rawPath, method: "GET" }, (res) => {
          res.resume();
          resolve({ status: res.statusCode, headers: res.headers });
        });
        req.on("error", reject);
        req.end();
      });

    const rSignerHtml = await rawGet("localhost", srvCluster.signerPort, "/web/signer.html");
    const rFrameHtml = await rawGet("localhost", srvCluster.signerPort, "/web/frame.html");
    assert.equal(rSignerHtml.headers["cache-control"], "no-store");
    assert.equal(rFrameHtml.headers["cache-control"], "no-store");

    const rHashedWorker = await rawGet(
      "localhost",
      srvCluster.signerPort,
      `/v/${WORKER_ASSET_BUNDLE_TAG}/src/signing_worker.mjs`
    );
    assert.equal(rHashedWorker.status, 200);
    assert.equal(rHashedWorker.headers["cache-control"], "public, max-age=31536000, immutable");
    assert.equal(rHashedWorker.headers["cross-origin-embedder-policy"], "require-corp");
    assert.equal(rHashedWorker.headers["cross-origin-resource-policy"], "same-origin");
    assert.ok(String(rHashedWorker.headers["content-security-policy"]).includes("worker-src 'self'"));

    const rHashedWasm = await rawGet(
      "localhost",
      srvCluster.signerPort,
      `/v/${WORKER_ASSET_BUNDLE_TAG}/dist/crypto_wasm_signer.wasm`
    );
    assert.equal(rHashedWasm.status, 200);
    assert.equal(rHashedWasm.headers["cache-control"], "public, max-age=31536000, immutable");

    const workerFileShaFull = getStaticAssetSha256(path.join(PKG_ROOT, "src/signing_worker.mjs"));
    const rQueryHashed = await rawGet(
      "localhost",
      srvCluster.signerPort,
      `/src/signing_worker.mjs?v=${workerFileShaFull}`
    );
    assert.equal(rQueryHashed.status, 200);
    assert.equal(rQueryHashed.headers["cache-control"], "public, max-age=31536000, immutable");

    // R1-12: Unlisted assets outside WORKER_CLOSURE_ASSETS MUST be rejected under /v/ (404) and NEVER immutable under ?v=!
    const rUnlistedHashed = await rawGet(
      "localhost",
      srvCluster.signerPort,
      `/v/${WORKER_ASSET_BUNDLE_TAG}/src/channel.mjs`
    );
    assert.equal(rUnlistedHashed.status, 404);
    assert.equal(rUnlistedHashed.headers["cache-control"], "no-store");

    const rUnlistedQuery = await rawGet(
      "localhost",
      srvCluster.signerPort,
      `/src/channel.mjs?v=${WORKER_ASSET_BUNDLE_TAG}`
    );
    assert.equal(rUnlistedQuery.status, 200);
    assert.equal(rUnlistedQuery.headers["cache-control"], "no-store");

    // Truncated 16-hex prefix MUST NOT be admitted as a pinned 256-bit digest (`B-10`, `R1-12`)!
    const rShortPrefixPath = await rawGet(
      "localhost",
      srvCluster.signerPort,
      `/v/${WORKER_ASSET_BUNDLE_TAG.slice(0, 16)}/src/signing_worker.mjs`
    );
    assert.equal(rShortPrefixPath.status, 404);
    assert.equal(rShortPrefixPath.headers["cache-control"], "no-store");

    // Unhashed, mismatched hash, dynamic allowlist, and HTML under /v/ NEVER get immutable!
    const rUnhashedWorker = await rawGet("localhost", srvCluster.signerPort, "/src/signing_worker.mjs");
    assert.equal(rUnhashedWorker.status, 200);
    assert.equal(rUnhashedWorker.headers["cache-control"], "no-store");

    const rBadQueryHash = await rawGet("localhost", srvCluster.signerPort, "/src/signing_worker.mjs?v=0000000000000000");
    assert.equal(rBadQueryHash.status, 200);
    assert.equal(rBadQueryHash.headers["cache-control"], "no-store");

    const rBadPathHash = await rawGet("localhost", srvCluster.signerPort, "/v/0000000000000000/src/signing_worker.mjs");
    assert.equal(rBadPathHash.status, 404);
    assert.equal(rBadPathHash.headers["cache-control"], "no-store");

    const rHashedHtml = await rawGet("localhost", srvCluster.signerPort, `/v/${WORKER_ASSET_BUNDLE_TAG}/web/signer.html`);
    assert.equal(rHashedHtml.status, 404);
    assert.equal(rHashedHtml.headers["cache-control"], "no-store");

    const rDynamicAllowlist = await rawGet("localhost", srvCluster.signerPort, "/web/frame_allowlist.mjs");
    assert.equal(rDynamicAllowlist.status, 200);
    assert.equal(rDynamicAllowlist.headers["cache-control"], "no-store");
  } finally {
    await srvCluster.close();
  }
});

await test("r1_m2_compiled_module_provenance_and_worker_byte_binding: reject same-surface foreign modules, missing/null/mismatched/spoofed hashes, and external worker compiledModule", async () => {
  // 1. Construct a valid same-surface foreign WebAssembly.Module (identical imports,
  //    identical 14 exports, identical ABI constants, different SHA-256 via custom section).
  const pinnedBytes = decodeEmbeddedWasmBytes();
  const customSection = new Uint8Array([
    0x00, // custom section id
    0x07, // section byte length
    0x06, // name length
    0x66, 0x6f, 0x72, 0x67, 0x65, 0x64, // "forged"
  ]);
  const forgedBytes = new Uint8Array(pinnedBytes.byteLength + customSection.byteLength);
  forgedBytes.set(pinnedBytes, 0);
  forgedBytes.set(customSection, pinnedBytes.byteLength);
  const forgedSha256 = bytesToHex(await sha256(forgedBytes));
  assert.notEqual(forgedSha256, WASM_SHA256);

  const foreignSameSurfaceMod = await WebAssembly.compile(forgedBytes);
  // Prove the foreign module genuinely matches the exact production import/export surface!
  assertExactWasmSurface(foreignSameSurfaceMod);

  const compiled = await compilePinnedWasmModule();

  // 2. instantiatePinnedWasmSigner MUST reject missing/null/empty/mismatched hashes even on legit module
  await expectErrorCode(
    () => instantiatePinnedWasmSigner({ compiledModule: compiled.module }),
    ErrorCode.ERR_WASM_MANIFEST_MISMATCH
  );
  await expectErrorCode(
    () => instantiatePinnedWasmSigner({ compiledModule: compiled.module, compiledWasmSha256: null }),
    ErrorCode.ERR_WASM_MANIFEST_MISMATCH
  );
  await expectErrorCode(
    () => instantiatePinnedWasmSigner({ compiledModule: compiled.module, compiledWasmSha256: "" }),
    ErrorCode.ERR_WASM_MANIFEST_MISMATCH
  );
  await expectErrorCode(
    () => instantiatePinnedWasmSigner({ compiledModule: compiled.module, compiledWasmSha256: "f".repeat(64) }),
    ErrorCode.ERR_WASM_MANIFEST_MISMATCH
  );

  // 3. instantiatePinnedWasmSigner MUST reject same-surface foreign module under ALL hash permutations
  //    (missing, null, mismatched, AND spoofed matching WASM_SHA256!)
  await expectErrorCode(
    () => instantiatePinnedWasmSigner({ compiledModule: foreignSameSurfaceMod }),
    ErrorCode.ERR_WASM_MANIFEST_MISMATCH
  );
  await expectErrorCode(
    () => instantiatePinnedWasmSigner({ compiledModule: foreignSameSurfaceMod, compiledWasmSha256: null }),
    ErrorCode.ERR_WASM_MANIFEST_MISMATCH
  );
  await expectErrorCode(
    () => instantiatePinnedWasmSigner({ compiledModule: foreignSameSurfaceMod, compiledWasmSha256: forgedSha256 }),
    ErrorCode.ERR_WASM_MANIFEST_MISMATCH
  );
  await expectErrorCode(
    () => instantiatePinnedWasmSigner({ compiledModule: foreignSameSurfaceMod, compiledWasmSha256: WASM_SHA256 }),
    ErrorCode.ERR_WASM_MANIFEST_MISMATCH
  );

  // Even a module compiled outside compilePinnedWasmModule from real bytes lacks local WeakMap provenance!
  const unverifiedExternalMod = await WebAssembly.compile(pinnedBytes);
  await expectErrorCode(
    () => instantiatePinnedWasmSigner({ compiledModule: unverifiedExternalMod, compiledWasmSha256: WASM_SHA256 }),
    ErrorCode.ERR_WASM_MANIFEST_MISMATCH
  );

  // 4. compilePinnedWasmModule({ wasmBytes }) rejects forged bytes, ignores untrusted
  //    caller cryptoObj overrides (D-07), clones wasmBytes privately, and admits pinned bytes
  const spoofedCrypto = {
    subtle: {
      async digest() {
        const out = new Uint8Array(32);
        for (let i = 0; i < 32; i += 1) {
          out[i] = parseInt(WASM_SHA256.slice(i * 2, i * 2 + 2), 16);
        }
        return out.buffer;
      },
    },
  };
  await expectErrorCode(
    () => compilePinnedWasmModule({ wasmBytes: forgedBytes }),
    ErrorCode.ERR_WASM_MANIFEST_MISMATCH
  );
  await expectErrorCode(
    () => compilePinnedWasmModule({ wasmBytes: forgedBytes, cryptoObj: spoofedCrypto }),
    ErrorCode.ERR_WASM_MANIFEST_MISMATCH
  );
  const mutablePinnedCopy = new Uint8Array(pinnedBytes);
  const compilePromise = compilePinnedWasmModule({ wasmBytes: mutablePinnedCopy });
  mutablePinnedCopy.fill(0);
  const compiledFromBytes = await compilePromise;
  assert.equal(compiledFromBytes.wasmSha256, WASM_SHA256);
  const instFromBytes = await instantiatePinnedWasmSigner({
    compiledModule: compiledFromBytes.module,
    compiledWasmSha256: compiledFromBytes.wasmSha256,
  });
  assert.equal(instFromBytes.wasmSha256, WASM_SHA256);

  // 5. Production signing_worker.mjs message-level enforcement (isolated subprocess per scenario):
  //    - rejects caller-supplied compiledModule on warmup (missing hash OR spoofed hash)
  //    - rejects forged wasmBytes on warmup
  //    - rejects caller-supplied compiledModule on sign_once (missing hash OR spoofed hash)
  //    - admits worker-owned warmup (embedded pinned bytes OR verified wasmBytes)
  const workerScriptUrl = new URL("../src/signing_worker.mjs", import.meta.url).href;
  const wasmBytesUrl = new URL("../dist/wasm_bytes.mjs", import.meta.url).href;
  const workerHarness = `
    import { WASM_SHA256, decodeEmbeddedWasmBytes } from ${JSON.stringify(wasmBytesUrl)};
    const scenario = process.argv[1];
    let onMsg = null;
    const replies = [];
    let replyResolve = null;
    globalThis.self = {
      crypto: globalThis.crypto,
      isSecureContext: true,
      crossOriginIsolated: true,
      addEventListener(type, fn) { if (type === "message") onMsg = fn; },
      postMessage(data) {
        replies.push(data);
        if (replyResolve) { const r = replyResolve; replyResolve = null; r(data); }
      },
    };
    await import(${JSON.stringify(workerScriptUrl)});
    const send = (data) => new Promise((resolve) => {
      replyResolve = resolve;
      onMsg({ data });
    });
    const pinned = decodeEmbeddedWasmBytes();
    const customSec = new Uint8Array([0x00, 0x07, 0x06, 0x66, 0x6f, 0x72, 0x67, 0x65, 0x64]);
    const forged = new Uint8Array(pinned.byteLength + customSec.byteLength);
    forged.set(pinned, 0);
    forged.set(customSec, pinned.byteLength);
    const foreignMod = await WebAssembly.compile(forged);

    let out;
    if (scenario === "warmup_foreign_no_hash") {
      out = await send({ type: "warmup", compiledModule: foreignMod });
    } else if (scenario === "warmup_foreign_spoofed_hash") {
      out = await send({ type: "warmup", compiledModule: foreignMod, compiledWasmSha256: WASM_SHA256 });
    } else if (scenario === "warmup_forged_bytes") {
      out = await send({ type: "warmup", wasmBytes: forged });
    } else if (scenario === "sign_once_foreign_no_hash") {
      out = await send({
        type: "sign_once",
        requestId: "11".repeat(16),
        inputDigestHex: "aa".repeat(32),
        custodyMode: "EphemeralSessionMode",
        profile: "Secp256k1TranscriptP1363",
        canonicalInputHex: "01020304",
        keyId: "k-neg",
        keyEpoch: 1,
        compiledModule: foreignMod,
      });
    } else if (scenario === "sign_once_foreign_spoofed_hash") {
      out = await send({
        type: "sign_once",
        requestId: "22".repeat(16),
        inputDigestHex: "bb".repeat(32),
        custodyMode: "EphemeralSessionMode",
        profile: "Secp256k1TranscriptP1363",
        canonicalInputHex: "01020304",
        keyId: "k-neg-2",
        keyEpoch: 1,
        compiledModule: foreignMod,
        compiledWasmSha256: WASM_SHA256,
      });
    } else if (scenario === "warmup_worker_owned_embedded") {
      out = await send({ type: "warmup" });
    } else if (scenario === "warmup_worker_owned_pinned_bytes") {
      out = await send({ type: "warmup", wasmBytes: pinned });
    }
    console.log(JSON.stringify(out));
  `;

  const runWorkerScenario = (scenario) => {
    const raw = execFileSync(process.execPath, ["--input-type=module", "-e", workerHarness, scenario], {
      encoding: "utf8",
      timeout: 15000,
    }).trim();
    return JSON.parse(raw);
  };

  for (const negScenario of [
    "warmup_foreign_no_hash",
    "warmup_foreign_spoofed_hash",
    "warmup_forged_bytes",
    "sign_once_foreign_no_hash",
    "sign_once_foreign_spoofed_hash",
  ]) {
    const res = runWorkerScenario(negScenario);
    assert.equal(res.ok, false, `${negScenario} must fail closed`);
    assert.equal(res.type, "worker_error");
    assert.equal(
      res.code,
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH,
      `${negScenario} expected ERR_WASM_MANIFEST_MISMATCH, got ${String(res.code)}`
    );
  }

  for (const posScenario of ["warmup_worker_owned_embedded", "warmup_worker_owned_pinned_bytes"]) {
    const res = runWorkerScenario(posScenario);
    assert.equal(res.ok, true, `${posScenario} must succeed`);
    assert.equal(res.type, "warmup_result");
    assert.equal(res.ready, true);
    assert.equal(res.hasSecretState, false);
    assert.equal(res.attemptConsumed, false);
    assert.equal(res.hasCompiledModule, true);
  }
});

await test("v032_h035_h036_h038: pinned 13-file worker closure, hardened URL gate, envelope/status routing, WAT reachability & PRF scope separation", async () => {
  // === V032-H-035: Pinned 13-file closure including p256_enrollment_worker.mjs ===
  assert.equal(WORKER_CLOSURE_ASSETS.length, 13);
  assert.ok(WORKER_CLOSURE_ASSETS.includes("src/p256_enrollment_worker.mjs"));
  const closureRes = verifyWorkerClosureCompleteness();
  assert.equal(closureRes.complete, true);
  assert.equal(closureRes.assetCount, 13);
  assert.equal(closureRes.missingFiles.length, 0);
  assert.equal(closureRes.missingImports.length, 0);

  // Negative control (V032-H-035): omitting an enrollment dependency fails closure check!
  const truncatedClosure = WORKER_CLOSURE_ASSETS.filter((a) => a !== "src/p256_custody.mjs");
  const badClosureRes = verifyWorkerClosureCompleteness(truncatedClosure);
  assert.equal(badClosureRes.complete, false);
  assert.ok(
    badClosureRes.missingImports.some(
      (e) => e.from === "src/p256_enrollment_worker.mjs" && e.resolved === "src/p256_custody.mjs"
    ),
    "omitted p256_enrollment_worker dependency MUST be flagged"
  );

  // R1-12: Full ES-module parser catches multiline re-exports, export *, dynamic import(), importScripts(), and ignores comments!
  const parsedDeps = parseEsModuleDependencies(`
    // import "./ignored_comment.mjs";
    /* export * from "./ignored_block.mjs"; */
    import {
      a,
      b
    } from "./types.mjs";
    export {
      foo,
      bar as baz
    } from "./reexported.mjs";
    export * from "./star_reexport.mjs";
    export * as ns from "./ns_reexport.mjs";
    const dyn = () => import("./dynamic_escape.mjs");
    importScripts("./classic.js");
  `);
  assert.deepEqual(
    parsedDeps.staticSpecifiers.map((s) => s.specifier),
    ["./types.mjs", "./reexported.mjs", "./star_reexport.mjs", "./ns_reexport.mjs"]
  );
  assert.equal(parsedDeps.forbiddenEdges.length, 2);
  assert.ok(parsedDeps.forbiddenEdges.some((e) => e.reason === "dynamic_import_forbidden"));
  assert.ok(parsedDeps.forbiddenEdges.some((e) => e.reason === "import_scripts_forbidden"));

  // Hardened controller accepts pinned /v/<64-hex>/... URLs with valid origin and refuses unpinned/null-origin/insecure/truncated/blob URLs (`R1-11`, `B-10`)!
  const pinnedSignUrl = `https://signer.example/v/${WORKER_ASSET_BUNDLE_TAG}/src/signing_worker.mjs`;
  const pinnedEnrollUrl = `https://signer.example/v/${WORKER_ASSET_BUNDLE_TAG}/src/p256_enrollment_worker.mjs`;
  const hardenedCtrl = new BrowserHardenedWasmSignerController({
    expectedOrigin: "https://signer.example",
    signingWorkerUrl: pinnedSignUrl,
    p256EnrollWorkerUrl: pinnedEnrollUrl,
  });
  assert.equal(hardenedCtrl.signingWorkerUrl.href, pinnedSignUrl);
  assert.equal(hardenedCtrl.p256EnrollWorkerUrl.href, pinnedEnrollUrl);
  hardenedCtrl.dispose();

  // Loopback http://localhost is admitted; non-loopback http://signer.example is REFUSED (`B-10`)!
  const loopbackCtrl = new BrowserHardenedWasmSignerController({
    expectedOrigin: "http://localhost:4173",
  });
  assert.equal(
    loopbackCtrl.signingWorkerUrl.href,
    `http://localhost:4173/v/${WORKER_ASSET_BUNDLE_TAG}/src/signing_worker.mjs`
  );
  loopbackCtrl.dispose();

  for (const badOpts of [
    { expectedOrigin: "https://signer.example", requirePinnedWorkerUrls: false },
    { expectedOrigin: "https://signer.example", useImmutableWorkerUrl: false },
    { signingWorkerUrl: pinnedSignUrl, p256EnrollWorkerUrl: pinnedEnrollUrl }, // missing/null baseOrigin!
    { expectedOrigin: "null", signingWorkerUrl: pinnedSignUrl },
    { expectedOrigin: "http://signer.example", signingWorkerUrl: `http://signer.example/v/${WORKER_ASSET_BUNDLE_TAG}/src/signing_worker.mjs` },
    { expectedOrigin: "https://signer.example", signingWorkerUrl: "https://signer.example/src/signing_worker.mjs" },
    { expectedOrigin: "https://signer.example", p256EnrollWorkerUrl: "https://signer.example/src/p256_enrollment_worker.mjs" },
    { expectedOrigin: "https://signer.example", signingWorkerUrl: `https://signer.example/v/${WORKER_ASSET_BUNDLE_TAG.slice(0, 16)}/src/signing_worker.mjs` },
    { expectedOrigin: "https://signer.example", signingWorkerUrl: `https://signer.example/v/${"0".repeat(64)}/src/signing_worker.mjs` },
    { expectedOrigin: "https://signer.example", p256EnrollWorkerUrl: `https://signer.example/v/${"0".repeat(64)}/src/p256_enrollment_worker.mjs` },
    { expectedOrigin: "https://signer.example", signingWorkerUrl: "blob:https://signer.example/1234" },
  ]) {
    await expectErrorCode(
      async () => new BrowserHardenedWasmSignerController(badOpts),
      ErrorCode.ERR_WASM_MANIFEST_MISMATCH
    );
  }
  await expectErrorCode(
    async () => validatePinnedWorkerUrl("https://signer.example/src/other.mjs", "src/other.mjs", { baseOrigin: "https://signer.example" }),
    ErrorCode.ERR_WASM_MANIFEST_MISMATCH
  );
  await expectErrorCode(
    async () => validatePinnedWorkerUrl(pinnedSignUrl, "src/signing_worker.mjs", { baseOrigin: null }),
    ErrorCode.ERR_WASM_MANIFEST_MISMATCH
  );

  // R1-11: Separate probe-only capability strictly refuses ALL secret operations (`sign`, `enroll`, `revoke`)!
  const probeCap = new BrowserStaticPostureProbe({ expectedOrigin: "http://localhost:4175" });
  assert.equal(probeCap.probeOnly, true);
  await expectErrorCode(() => probeCap.executeSigningAttempt(), ErrorCode.ERR_WASM_MANIFEST_MISMATCH);
  await expectErrorCode(() => probeCap.enrollPersistentP256(), ErrorCode.ERR_WASM_MANIFEST_MISMATCH);
  await expectErrorCode(() => probeCap.revokePersistentP256(), ErrorCode.ERR_WASM_MANIFEST_MISMATCH);
  probeCap.dispose();

  // Server serves /v/<tag>/src/p256_enrollment_worker.mjs with immutable headers and rejects bad hash (404).
  const srvCluster = await startSignerTestCluster();
  try {
    const rawGet = (host, port, rawPath) =>
      new Promise((resolve, reject) => {
        const req = http.request({ host, port, path: rawPath, method: "GET" }, (res) => {
          res.resume();
          resolve({ status: res.statusCode, headers: res.headers });
        });
        req.on("error", reject);
        req.end();
      });
    const rPinnedEnroll = await rawGet(
      "localhost",
      srvCluster.signerPort,
      `/v/${WORKER_ASSET_BUNDLE_TAG}/src/p256_enrollment_worker.mjs`
    );
    assert.equal(rPinnedEnroll.status, 200);
    assert.equal(rPinnedEnroll.headers["cache-control"], "public, max-age=31536000, immutable");
    assert.equal(rPinnedEnroll.headers["cross-origin-embedder-policy"], "require-corp");
    assert.equal(rPinnedEnroll.headers["cross-origin-resource-policy"], "same-origin");

    const rBadEnroll = await rawGet(
      "localhost",
      srvCluster.signerPort,
      "/v/0000000000000000/src/p256_enrollment_worker.mjs"
    );
    assert.equal(rBadEnroll.status, 404);
  } finally {
    await srvCluster.close();
  }

  // W-04: production signing_worker.mjs MUST NOT use Math.random().
  const signingWorkerSrc = fs.readFileSync(path.join(PKG_ROOT, "src/signing_worker.mjs"), "utf8");
  assert.equal(signingWorkerSrc.includes("Math.random"), false, "signing_worker.mjs must use CSPRNG, not Math.random");

  // === V032-H-036: Distinct ERR_INVALID_STATE routing & hardened secp256k1 envelope wipe gate ===
  const eSingle = wasmCodeToSigningError(WasmAbiErrorCode.ERR_SINGLE_ATTEMPT_VIOLATION, "ws_begin");
  const eInvalid = wasmCodeToSigningError(WasmAbiErrorCode.ERR_INVALID_STATE, "ws_sign_once");
  assert.equal(eSingle.code, ErrorCode.ERR_SINGLE_ATTEMPT_VIOLATION);
  assert.equal(eInvalid.code, ErrorCode.ERR_INVALID_STATE);

  const secret32 = new Uint8Array(32);
  secret32[31] = 0x29;
  const pubHex = bytesToHex(deriveSecp256k1PubkeyCompressed(secret32));
  const pubDigestHex = bytesToHex(await sha256(hexToBytes(pubHex)));
  const prfRaw = new Uint8Array(32).fill(0x55);
  const salt16 = new Uint8Array(16).fill(0x33);
  const { wrappingKey } = await deriveNonExtractableAesKeyFromPrf({
    prfOutput: prfRaw,
    salt: salt16,
    vaultId: "v-h036",
    keyId: "k-h036",
    epoch: 1,
  });
  const env = await sealSecp256k1Envelope({
    secretScalar32: secret32,
    wrappingKey,
    wrappingMethod: WrappingMethod.WebAuthnPrfV1,
    vaultId: "v-h036",
    keyId: "k-h036",
    epoch: 1,
    algorithm: KeyAlgorithm.Secp256k1Ecdsa,
    publicKeyHex: pubHex,
    retainedSalts: new Set(),
    retainedIvs: new Set(),
  });
  const wal = new OpfsDualSlotWal({
    vaultId: "v-h036",
    slotBackend: new InMemorySlotBackend(),
    keyStore: new InMemoryJournalKeyStore(),
    locksManager: new InMemoryExclusiveLockManager(),
  });
  await wal.initializeVault({
    keyId: "k-h036",
    epoch: 1,
    keyBindingDigest: pubDigestHex,
    initialState: WalRecordState.Active,
  });

  // Positive control: persistent secp256k1 signing produces verified memoryBoundaryInventory.
  const input32 = new Uint8Array(32).fill(0x44);
  const inputDigestHex = bytesToHex(await sha256(input32));
  const reqOk = generateRandomId128();
  const signOk = await executeSingleSigningAttempt({
    workerId: "w-h036-ok",
    requestId: reqOk,
    inputDigestHex,
    custodyMode: CustodyMode.PersistentOpfs,
    profile: SigningProfile.Secp256k1Cip49Digest,
    canonicalInputBytes: input32,
    prehashAuthorized: true,
    keyId: "k-h036",
    keyEpoch: 1,
    vaultId: "v-h036",
    publicKeyHex: pubHex,
    keyBindingDigest: pubDigestHex,
    secp256k1Envelope: env,
    wrappingKey,
    wal,
  });
  assert.equal(signOk.ok, true);
  assert.equal(signOk.cleanupReceipt.memoryBoundaryInventory.outputGatePassed, true);
  assert.equal(signOk.cleanupReceipt.memoryBoundaryInventory.authenticatedUnwrapCompletedBeforeUse, true);
  assert.equal(signOk.cleanupReceipt.memoryBoundaryInventory.scalarPlaintextHeldInJs, false);
  assert.equal(signOk.cleanupReceipt.memoryBoundaryInventory.keyEquivalentDekTransitedJs, true);
  assert.equal(signOk.cleanupReceipt.memoryBoundaryInventory.dekBridgeWipeVerifiedBeforeUnwrap, true);
  assert.equal(signOk.cleanupReceipt.memoryBoundaryInventory.dekResidualBoundary, "WasmSign048ErasureBoundary");
  assert.equal(signOk.cleanupReceipt.memoryBoundaryInventory.envelopeSchemaVersion, ENVELOPE_SCHEMA_VERSION_V2);
  assert.equal(signOk.cleanupReceipt.memoryBoundaryInventory.migratedFromEnvelopeVersion, null);
  assert.equal("plaintextSecretHeldInJs" in signOk.cleanupReceipt.memoryBoundaryInventory, false);
  assert.equal(signOk.cleanupReceipt.memoryBoundaryInventory.envelopeUnwrapMode, "wasm_in_module_aes256_gcm_unwrap");
  assert.equal(verifyCleanupReceipt(signOk.cleanupReceipt, { requestId: reqOk, wasmSha256: WASM_SHA256 }), true);

  // Negative controls (`R1-14`): corrupted granular memoryBoundaryInventory OR legacy blanket field OR removed fault-injection keys fail loudly!
  await expectErrorCode(
    async () =>
      verifyCleanupReceipt({
        ...signOk.cleanupReceipt,
        memoryBoundaryInventory: { ...signOk.cleanupReceipt.memoryBoundaryInventory, outputGatePassed: false },
      }),
    ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED
  );
  await expectErrorCode(
    async () =>
      verifyCleanupReceipt({
        ...signOk.cleanupReceipt,
        memoryBoundaryInventory: { ...signOk.cleanupReceipt.memoryBoundaryInventory, scalarPlaintextHeldInJs: true },
      }),
    ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED
  );
  await expectErrorCode(
    async () =>
      verifyCleanupReceipt({
        ...signOk.cleanupReceipt,
        memoryBoundaryInventory: { ...signOk.cleanupReceipt.memoryBoundaryInventory, keyEquivalentDekTransitedJs: false },
      }),
    ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED
  );
  await expectErrorCode(
    async () =>
      verifyCleanupReceipt({
        ...signOk.cleanupReceipt,
        memoryBoundaryInventory: { ...signOk.cleanupReceipt.memoryBoundaryInventory, plaintextSecretHeldInJs: false },
      }),
    ErrorCode.ERR_CLEANUP_VERIFICATION_FAILED
  );
  await expectErrorCode(
    () =>
      executeSingleSigningAttempt({
        workerId: "w-h036-bad-opt-1",
        requestId: generateRandomId128(),
        inputDigestHex,
        custodyMode: CustodyMode.EphemeralSessionMode,
        profile: SigningProfile.Secp256k1Cip49Digest,
        canonicalInputBytes: input32,
        prehashAuthorized: true,
        keyId: "k-h036",
        keyEpoch: 1,
        testFaultInjection: "omitted_wipe_mutant",
      }),
    ErrorCode.ERR_INVALID_REQUEST
  );
  await expectErrorCode(
    () =>
      executeSingleSigningAttempt({
        workerId: "w-h036-bad-opt-2",
        requestId: generateRandomId128(),
        inputDigestHex,
        custodyMode: CustodyMode.EphemeralSessionMode,
        profile: SigningProfile.Secp256k1Cip49Digest,
        canonicalInputBytes: input32,
        prehashAuthorized: true,
        keyId: "k-h036",
        keyEpoch: 1,
        onSimulateDeath: () => {},
      }),
    ErrorCode.ERR_INVALID_REQUEST
  );

  // Negative control (`R1-14`): failed in-WASM envelope authentication / tampered ciphertext withholds output & leaves WAL Reserved/fenced!
  const reqBadWipe = generateRandomId128();
  const badEnvCt = env.ciphertextHex.slice(0, -2) + (env.ciphertextHex.endsWith("ff") ? "00" : "ff");
  await expectErrorCode(
    () =>
      executeSingleSigningAttempt({
        workerId: "w-h036-unwrap-fail",
        requestId: reqBadWipe,
        inputDigestHex,
        custodyMode: CustodyMode.PersistentOpfs,
        profile: SigningProfile.Secp256k1Cip49Digest,
        canonicalInputBytes: input32,
        prehashAuthorized: true,
        keyId: "k-h036",
        keyEpoch: 1,
        vaultId: "v-h036",
        publicKeyHex: pubHex,
        keyBindingDigest: pubDigestHex,
        secp256k1Envelope: { ...env, ciphertextHex: badEnvCt },
        wrappingKey,
        wal,
      }),
    ErrorCode.ERR_ENVELOPE_AUTH_FAILED
  );
  const recAfterFail = await wal.recover();
  assert.equal(recAfterFail.unresolvedReserved, true);
  assert.equal(recAfterFail.unresolvedRequestId, reqBadWipe);

  // Permanent non-upgradable boundaries (WasmSign030/047/048/049) stay strictly preserved.
  assert.equal(NON_UPGRADABLE_BOUNDARIES.process_placement, "NonUpgradableEvidence");
  assert.equal(NON_UPGRADABLE_BOUNDARIES.erasure_beyond_observed_memory, "NonUpgradableEvidence");
  assert.equal(NON_UPGRADABLE_BOUNDARIES.whole_store_freshness, "NonUpgradableEvidence");
  assert.equal(NON_UPGRADABLE_BOUNDARIES.authenticator_semantics, "NonUpgradableEvidence");

  // === V032-H-038 & R1-13: Binary-derived Wasm call-graph instruction reachability, 1-to-1 binary-to-WAT check & negative controls ===
  const wasmPath = path.resolve(PKG_ROOT, "../../libs/crypto_wasm_signer/dist/crypto_wasm_signer.wasm");
  const watPath = path.resolve(PKG_ROOT, "../../libs/crypto_wasm_signer/dist/crypto_wasm_signer.wat");
  const wasmBytesBin = new Uint8Array(fs.readFileSync(wasmPath));
  const watText = fs.readFileSync(watPath, "utf8");
  const reachOk = analyzeWasmBinaryReachability(wasmBytesBin, watText);
  assert.equal(reachOk.verified, true, `Binary Wasm reachability failed: ${JSON.stringify(reachOk.reasons)}`);
  assert.equal(reachOk.graphComplete, true);
  assert.equal(reachOk.binaryDerived, true);
  assert.equal(reachOk.binaryToWatVerified, true);
  assert.equal(reachOk.unresolvedEdges.length, 0);
  assert.equal(reachOk.i64DivRemSites.length, 0);
  assert.equal(reachOk.cryptoDivRemSites.length, 0);
  assert.equal(reachOk.nonTlsfMemoryGrowSites.length, 0);
  assert.equal(reachOk.wsClearMemoryFillReachable, true);
  assert.equal(reachOk.fixedMemoryImport64PagesUnshared, true);

  // Negative controls (R1-13 / V032-H-038): crossed-artifact mismatch, unknown indirect call, and table mutation fail closed!
  const watMissingEdge = watText.replace(
    '(export "ws_clear" (func $_M0FP29hoskinson37agentic__crypto__wasm__signer__export9ws__clear))',
    '(export "ws_clear" (func $missing_fn_edge))'
  );
  const reachMissing = analyzeWasmBinaryReachability(wasmBytesBin, watMissingEdge);
  assert.equal(reachMissing.verified, false);
  assert.equal(reachMissing.binaryToWatVerified, false);
  assert.ok(reachMissing.reasons.includes("wasm_wat_correspondence_mismatch"));

  const watWithCryptoDiv = watText.replace(
    "(func $_M0FP29hoskinson37agentic__crypto__wasm__signer__export9ws__clear",
    "(func $_M0FP29hoskinson37agentic__crypto__wasm__signer__export9ws__clear\n (i32.div_u)"
  );
  const reachDiv = analyzeWasmBinaryReachability(wasmBytesBin, watWithCryptoDiv);
  assert.equal(reachDiv.verified, false);
  assert.ok(reachDiv.reasons.includes("wasm_wat_correspondence_mismatch"));

  // Crossed-artifact negative control: different Wasm binary paired with production WAT
  const crossedRes = analyzeWasmBinaryReachability(
    assembleUnknownEdgeControlWasm({ mode: "empty_call_indirect" }),
    watText
  );
  assert.equal(crossedRes.verified, false);
  assert.ok(crossedRes.reasons.includes("wasm_wat_correspondence_mismatch"));

  // Unknown indirect edge & mutable table.set inert binary fixtures MUST fail closed!
  const unkIndirect = analyzeWasmBinaryReachability(
    assembleUnknownEdgeControlWasm({ mode: "empty_call_indirect" }),
    null,
    ["ws_clear"]
  );
  assert.equal(unkIndirect.verified, false);
  assert.equal(unkIndirect.graphComplete, false);
  assert.ok(unkIndirect.unresolvedEdges.some((e) => e.kind === "call_indirect_unknown_table"));

  const unkTableSet = analyzeWasmBinaryReachability(
    assembleUnknownEdgeControlWasm({ mode: "table_set" }),
    null,
    ["ws_clear"]
  );
  assert.equal(unkTableSet.verified, false);
  assert.equal(unkTableSet.graphComplete, false);
  assert.ok(unkTableSet.unresolvedEdges.some((e) => e.kind === "unsupported_table_access"));

  // PRF scope separation: physical admitted; simulated & unsupported blocked for physical-PRF claims!
  const prfPhysical = evaluateProfilePrfQualification({
    prfRouteScope: WebAuthnPrfRouteScope.Physical,
    requirePhysicalPrf: true,
    liveEnrollmentVerified: true,
    liveReopenVerified: true,
    livePostureStrict: true,
    watReachabilityVerified: true,
  });
  assert.equal(prfPhysical.qualified, true);
  assert.equal(prfPhysical.physicalPrfExercised, true);
  assert.equal(prfPhysical.evidenceLevel, "L0");

  const prfSimBlocked = evaluateProfilePrfQualification({
    prfRouteScope: WebAuthnPrfRouteScope.SimulatedTestBoundary,
    requirePhysicalPrf: true,
    liveEnrollmentVerified: true,
    liveReopenVerified: true,
    livePostureStrict: true,
    watReachabilityVerified: true,
  });
  assert.equal(prfSimBlocked.qualified, false);
  assert.equal(prfSimBlocked.simulatedOnly, true);
  assert.ok(prfSimBlocked.reasons.includes("physical_prf_not_exercised"));

  const prfUnsupBlocked = evaluateProfilePrfQualification({
    prfRouteScope: WebAuthnPrfRouteScope.Unsupported,
    requirePhysicalPrf: false,
    liveEnrollmentVerified: true,
    liveReopenVerified: true,
    livePostureStrict: true,
    watReachabilityVerified: true,
  });
  assert.equal(prfUnsupBlocked.qualified, false);
  assert.equal(prfUnsupBlocked.unsupported, true);
  assert.ok(prfUnsupBlocked.reasons.includes("prf_route_unsupported"));
});

await test("round3_closure_r2_b01_v1_to_v2_migration_and_r1_12_pin_and_r1_13_binary_exemptions: unchanged v0.3.1 v1 persisted fixture recovery/migration/signing, 1-byte worker_bundle_pin mutation rejection in verifier+HTTP server, and binary-only Wasm exemption enforcement", async () => {
  // === 1. R2-B01: Unchanged v0.3.1 schemaVersion=1 persisted fixture ===
  assert.equal(ENVELOPE_SCHEMA_VERSION, 2);
  assert.equal(ENVELOPE_SCHEMA_VERSION_V1, 1);
  assert.equal(ENVELOPE_SCHEMA_VERSION_V2, 2);

  // Exact persisted Selune v0.3.1 (schemaVersion=1) envelope JSON (NO wrapIvHex, NO wrappedKeyHex).
  const v031PersistedFixture = Object.freeze({
    schemaVersion: 1,
    wrappingMethod: WrappingMethod.WebAuthnPrfV1,
    vaultId: "vault-v031-legacy",
    keyId: "key-v031-ecdsa-1",
    epoch: 3,
    algorithm: KeyAlgorithm.Secp256k1Ecdsa,
    kdfParams: null,
    publicKeyHex: "0216345bf831164a03758eaea5e8b66fee2be7710b8f190ee880249032a29ed66e",
    recoveryRoutes: [WrappingMethod.WebAuthnPrfV1],
    saltHex: "41414141414141414141414141414141",
    ivHex: "525252525252525252525252",
    ciphertextHex: "6808d9018f33eff50421935bb267987680dfbb213c4b91d8c00dc48a6464d6fe9e69670f8a1eb93d2388d20ddcf0364d",
  });
  const expectedScalar = new Uint8Array(32).fill(0x27);
  const { wrappingKey: v1WrapKey } = await deriveNonExtractableAesKeyFromPrf({
    prfOutput: new Uint8Array(32).fill(0x63),
    salt: hexToBytes(v031PersistedFixture.saltHex),
    vaultId: v031PersistedFixture.vaultId,
    keyId: v031PersistedFixture.keyId,
    epoch: v031PersistedFixture.epoch,
  });

  // 1a. Offline recovery on unchanged v0.3.1 v1 fixture requires explicit scoped consent, then matches exact scalar.
  const v1ExplicitConsent = {
    explicitMigration: true,
    vaultId: v031PersistedFixture.vaultId,
    keyId: v031PersistedFixture.keyId,
    epoch: v031PersistedFixture.epoch,
  };
  await expectErrorCode(
    () =>
      openSecp256k1Envelope({
        envelope: v031PersistedFixture,
        wrappingKey: v1WrapKey,
        expected: {
          vaultId: v031PersistedFixture.vaultId,
          keyId: v031PersistedFixture.keyId,
          epoch: v031PersistedFixture.epoch,
          algorithm: v031PersistedFixture.algorithm,
          publicKeyHex: v031PersistedFixture.publicKeyHex,
        },
      }),
    ErrorCode.ERR_ENVELOPE_AUTH_FAILED
  );
  const recoveredV1 = await openSecp256k1Envelope({
    envelope: v031PersistedFixture,
    wrappingKey: v1WrapKey,
    allowLegacyV1Migration: true,
    legacyMigrationConsent: v1ExplicitConsent,
    expected: {
      vaultId: v031PersistedFixture.vaultId,
      keyId: v031PersistedFixture.keyId,
      epoch: v031PersistedFixture.epoch,
      algorithm: v031PersistedFixture.algorithm,
      publicKeyHex: v031PersistedFixture.publicKeyHex,
    },
  });
  assert.equal(bytesToHex(recoveredV1), bytesToHex(expectedScalar));

  // 1b. Tampered v1 fixture bindings or tag fail closed BEFORE migration!
  await expectErrorCode(
    () =>
      migrateSecp256k1EnvelopeV1ToV2({
        envelope: v031PersistedFixture,
        wrappingKey: v1WrapKey,
        allowLegacyV1Migration: true,
        legacyMigrationConsent: v1ExplicitConsent,
        expected: { vaultId: "wrong-vault", keyId: v031PersistedFixture.keyId, epoch: v031PersistedFixture.epoch },
      }),
    ErrorCode.ERR_ENVELOPE_AUTH_FAILED
  );
  await expectErrorCode(
    () =>
      migrateSecp256k1EnvelopeV1ToV2({
        envelope: v031PersistedFixture,
        wrappingKey: v1WrapKey,
        allowLegacyV1Migration: true,
        legacyMigrationConsent: v1ExplicitConsent,
        expected: { vaultId: v031PersistedFixture.vaultId, keyId: "wrong-key", epoch: v031PersistedFixture.epoch },
      }),
    ErrorCode.ERR_KEY_MISMATCH
  );
  await expectErrorCode(
    () =>
      migrateSecp256k1EnvelopeV1ToV2({
        envelope: v031PersistedFixture,
        wrappingKey: v1WrapKey,
        allowLegacyV1Migration: true,
        legacyMigrationConsent: v1ExplicitConsent,
        expected: { vaultId: v031PersistedFixture.vaultId, keyId: v031PersistedFixture.keyId, epoch: 99 },
      }),
    ErrorCode.ERR_EPOCH_MISMATCH
  );
  await expectErrorCode(
    () =>
      migrateSecp256k1EnvelopeV1ToV2({
        envelope: { ...v031PersistedFixture, epoch: 4 },
        wrappingKey: v1WrapKey,
        allowLegacyV1Migration: true,
        legacyMigrationConsent: { ...v1ExplicitConsent, epoch: 4 },
      }),
    ErrorCode.ERR_ENVELOPE_AUTH_FAILED
  );
  await expectErrorCode(
    () =>
      migrateSecp256k1EnvelopeV1ToV2({
        envelope: { ...v031PersistedFixture, wrapIvHex: "11".repeat(12) },
        wrappingKey: v1WrapKey,
        allowLegacyV1Migration: true,
        legacyMigrationConsent: v1ExplicitConsent,
      }),
    ErrorCode.ERR_ENVELOPE_MALFORMED
  );

  // 1c. Authenticated v1 -> v2 migration preserves vault/key/epoch/algorithm/pubKey/salt with fresh IVs!
  const migRes = await migrateSecp256k1EnvelopeV1ToV2({
    envelope: v031PersistedFixture,
    wrappingKey: v1WrapKey,
    allowLegacyV1Migration: true,
    legacyMigrationConsent: v1ExplicitConsent,
    expected: {
      vaultId: v031PersistedFixture.vaultId,
      keyId: v031PersistedFixture.keyId,
      epoch: v031PersistedFixture.epoch,
      algorithm: v031PersistedFixture.algorithm,
      publicKeyHex: v031PersistedFixture.publicKeyHex,
    },
    retainedIvs: new Set(),
  });
  assert.equal(migRes.migratedFromVersion, 1);
  assert.equal(migRes.migratedToVersion, 2);
  assert.equal(migRes.migrationWipeReceipt.orReduction, 0);
  assert.equal(migRes.migrationWipeReceipt.cleared, true);
  const v2Env = migRes.envelope;
  assert.equal(v2Env.schemaVersion, 2);
  assert.equal(v2Env.vaultId, v031PersistedFixture.vaultId);
  assert.equal(v2Env.keyId, v031PersistedFixture.keyId);
  assert.equal(v2Env.epoch, v031PersistedFixture.epoch);
  assert.equal(v2Env.algorithm, v031PersistedFixture.algorithm);
  assert.equal(v2Env.publicKeyHex, v031PersistedFixture.publicKeyHex);
  assert.equal(v2Env.saltHex, v031PersistedFixture.saltHex);
  assert.notEqual(v2Env.ivHex, v031PersistedFixture.ivHex);
  assert.notEqual(v2Env.wrapIvHex, v031PersistedFixture.ivHex);
  assert.notEqual(v2Env.wrapIvHex, v2Env.ivHex);
  // Migrated v2 envelope recovers exact same scalar under same PRF wrappingKey!
  const recoveredV2 = await openSecp256k1Envelope({ envelope: v2Env, wrappingKey: v1WrapKey });
  assert.equal(bytesToHex(recoveredV2), bytesToHex(expectedScalar));

  // 1d. Live signing with migrated v2 envelope AND direct auto-migration signing with unchanged v1 fixture!
  const slots = new InMemorySlotBackend();
  const ks = new InMemoryJournalKeyStore();
  const locks = new InMemoryExclusiveLockManager();
  const envStore = new InMemoryEnvelopeStore();
  await envStore.stageAndSyncEnvelope("envelope-v1.json", v031PersistedFixture);
  const wal = new OpfsDualSlotWal({
    vaultId: v031PersistedFixture.vaultId,
    slotBackend: slots,
    keyStore: ks,
    locksManager: locks,
    envelopeStore: envStore,
  });
  const pubDigestHex = bytesToHex(await sha256(hexToBytes(v031PersistedFixture.publicKeyHex)));
  await wal.initializeVault({
    keyId: v031PersistedFixture.keyId,
    epoch: v031PersistedFixture.epoch,
    keyBindingDigest: pubDigestHex,
    initialState: WalRecordState.Active,
  });
  const msgDigest = new Uint8Array(32).fill(0x39);
  const msgDigestHex = bytesToHex(await sha256(msgDigest));

  // Sign directly with unchanged v0.3.1 v1 fixture -> explicit SFC-027 migration consent migrates and verifies signature!
  const directV1Sign = await executeSingleSigningAttempt({
    workerId: "w-r2b01-v1",
    requestId: generateRandomId128(),
    inputDigestHex: msgDigestHex,
    custodyMode: CustodyMode.PersistentOpfs,
    profile: SigningProfile.Secp256k1Cip49Digest,
    canonicalInputBytes: msgDigest,
    prehashAuthorized: true,
    keyId: v031PersistedFixture.keyId,
    keyEpoch: v031PersistedFixture.epoch,
    vaultId: v031PersistedFixture.vaultId,
    publicKeyHex: v031PersistedFixture.publicKeyHex,
    keyBindingDigest: pubDigestHex,
    secp256k1Envelope: v031PersistedFixture,
    wrappingKey: v1WrapKey,
    allowLegacyV1Migration: true,
    legacyMigrationConsent: v1ExplicitConsent,
    envelopeStore: envStore,
    committedEnvelopeRef: "envelope-v2.json",
    legacyEnvelopeRef: "envelope-v1.json",
    wal,
  });
  assert.equal(directV1Sign.ok, true);
  assert.equal(directV1Sign.migratedEnvelope.schemaVersion, 2);
  assert.equal(directV1Sign.cleanupReceipt.memoryBoundaryInventory.migratedFromEnvelopeVersion, 1);
  assert.equal(directV1Sign.cleanupReceipt.memoryBoundaryInventory.scalarPlaintextHeldInJs, true);
  assert.equal(directV1Sign.cleanupReceipt.memoryBoundaryInventory.v1MigrationScalarWipedAndVerified, true);
  assert.equal(directV1Sign.cleanupReceipt.memoryBoundaryInventory.keyEquivalentDekTransitedJs, true);
  assert.equal(verifyCleanupReceipt(directV1Sign.cleanupReceipt, { wasmSha256: WASM_SHA256 }), true);

  // Subsequent sign with persisted migrated v2 envelope has scalarPlaintextHeldInJs=false!
  const v2Sign = await executeSingleSigningAttempt({
    workerId: "w-r2b01-v2",
    requestId: generateRandomId128(),
    inputDigestHex: msgDigestHex,
    custodyMode: CustodyMode.PersistentOpfs,
    profile: SigningProfile.Secp256k1Cip49Digest,
    canonicalInputBytes: msgDigest,
    prehashAuthorized: true,
    keyId: v031PersistedFixture.keyId,
    keyEpoch: v031PersistedFixture.epoch,
    vaultId: v031PersistedFixture.vaultId,
    publicKeyHex: v031PersistedFixture.publicKeyHex,
    keyBindingDigest: pubDigestHex,
    secp256k1Envelope: directV1Sign.migratedEnvelope,
    wrappingKey: v1WrapKey,
    envelopeStore: envStore,
    committedEnvelopeRef: "envelope-v2.json",
    wal,
  });
  assert.equal(v2Sign.ok, true);
  assert.equal(v2Sign.migratedEnvelope, null);
  assert.equal(v2Sign.cleanupReceipt.memoryBoundaryInventory.envelopeSchemaVersion, 2);
  assert.equal(v2Sign.cleanupReceipt.memoryBoundaryInventory.migratedFromEnvelopeVersion, null);
  assert.equal(v2Sign.cleanupReceipt.memoryBoundaryInventory.scalarPlaintextHeldInJs, false);
  assert.equal(v2Sign.cleanupReceipt.memoryBoundaryInventory.keyEquivalentDekTransitedJs, true);
  assert.equal(verifyCleanupReceipt(v2Sign.cleanupReceipt, { wasmSha256: WASM_SHA256 }), true);

  // === 2. R1-12: Exact canonical full-file bytes SHA-256 on dist/worker_bundle_pin.mjs ===
  const liveBundleSha = computeWorkerAssetBundleSha256();
  const livePinPath = path.join(PKG_ROOT, WORKER_BUNDLE_PIN_ASSET);
  const livePinBuf = fs.readFileSync(livePinPath);
  const livePinOk = verifyCanonicalWorkerBundlePinBytes(livePinBuf, liveBundleSha, WASM_SHA256);
  assert.equal(livePinOk.ok, true);

  // 1-byte mutation (even preserving both SHA-256 substrings!) MUST fail admission!
  const mutatedPinInjected = Buffer.from(livePinBuf.toString("utf8") + " ", "utf8");
  assert.equal(verifyCanonicalWorkerBundlePinBytes(mutatedPinInjected, liveBundleSha, WASM_SHA256).ok, false);
  const mutatedPinCode = Buffer.from(livePinBuf.toString("utf8") + ";void 0;\n", "utf8");
  assert.equal(verifyCanonicalWorkerBundlePinBytes(mutatedPinCode, liveBundleSha, WASM_SHA256).ok, false);

  // Live HTTP server negative control: serve a temp pkg copy with a 1-byte mutated pin file -> HTTP 404!
  const tmpPkgRoot = fs.mkdtempSync(path.join(os.tmpdir(), "selune-r1-12-pin-"));
  try {
    for (const rel of [...WORKER_CLOSURE_ASSETS, WORKER_BUNDLE_PIN_ASSET]) {
      const dst = path.join(tmpPkgRoot, rel);
      fs.mkdirSync(path.dirname(dst), { recursive: true });
      fs.copyFileSync(path.join(PKG_ROOT, rel), dst);
    }
    const tmpPinFile = path.join(tmpPkgRoot, WORKER_BUNDLE_PIN_ASSET);
    const tmpClosureBefore = verifyWorkerClosureCompleteness(WORKER_CLOSURE_ASSETS, tmpPkgRoot, {
      verifyCanonicalPin: true,
    });
    assert.equal(tmpClosureBefore.complete, true);

    // Mutate 1 byte while keeping both SHA-256 substrings intact!
    fs.writeFileSync(tmpPinFile, formatCanonicalWorkerBundlePinModule(liveBundleSha, WASM_SHA256) + " ", "utf8");
    const tmpClosureAfter = verifyWorkerClosureCompleteness(WORKER_CLOSURE_ASSETS, tmpPkgRoot, {
      verifyCanonicalPin: true,
    });
    assert.equal(tmpClosureAfter.complete, false);
    assert.equal(tmpClosureAfter.bundlePinCanonicalOk, false);

    const cluster = await startSignerTestCluster({ pkgRoot: tmpPkgRoot });
    try {
      const fetchStatus = (urlStr) =>
        new Promise((resolve, reject) => {
          http.get(urlStr, (res) => {
            res.resume();
            res.on("end", () => resolve(res.statusCode));
          }).on("error", reject);
        });
      const hashedStatus = await fetchStatus(`${cluster.signerOrigin}/v/${liveBundleSha}/${WORKER_BUNDLE_PIN_ASSET}`);
      const directStatus = await fetchStatus(`${cluster.signerOrigin}/${WORKER_BUNDLE_PIN_ASSET}`);
      assert.equal(hashedStatus, 404, "1-byte mutated worker_bundle_pin.mjs must be rejected on /v/<hash>/ route");
      assert.equal(directStatus, 404, "1-byte mutated worker_bundle_pin.mjs must be rejected on direct route");
    } finally {
      await cluster.close();
    }
  } finally {
    fs.rmSync(tmpPkgRoot, { recursive: true, force: true });
  }

  // === 3. R1-13: Binary-only instruction exemption binding (ZERO WAT name reliance) ===
  const wasmPath = path.resolve(PKG_ROOT, "../../libs/crypto_wasm_signer/dist/crypto_wasm_signer.wasm");
  const watPath = path.resolve(PKG_ROOT, "../../libs/crypto_wasm_signer/dist/crypto_wasm_signer.wat");
  const wasmBytesBin = new Uint8Array(fs.readFileSync(wasmPath));
  const watText = fs.readFileSync(watPath, "utf8");
  const reachBinaryOnly = analyzeWasmBinaryReachability(wasmBytesBin, null);
  assert.equal(reachBinaryOnly.verified, true, "Binary-only reachability must verify WITHOUT WAT text!");
  assert.equal(reachBinaryOnly.binaryOnlyExemptions, true);
  assert.equal(
    reachBinaryOnly.binaryExemptionBindings.length,
    PINNED_TLSF_MEMORY_GROW_EXEMPTIONS.size + PINNED_BUILTIN_FORMAT_I32_DIV_REM_EXEMPTIONS.size
  );

  // Deceptive WAT naming on unpinned binary functions MUST NOT grant exemptions!
  const fakeDivRes = analyzeWasmBinaryReachability(
    assembleUnknownEdgeControlWasm({ mode: "fake_wat_i32_div" }),
    buildDeceptiveWatForFakeControl("fake_wat_i32_div"),
    ["ws_clear"]
  );
  assert.equal(fakeDivRes.verified, false);
  assert.equal(fakeDivRes.builtinFormattingDivRemSites.length, 0);
  assert.ok(fakeDivRes.reasons.includes("reachable_crypto_i32_div_rem_forbidden"));

  const fakeGrowRes = analyzeWasmBinaryReachability(
    assembleUnknownEdgeControlWasm({ mode: "fake_wat_memory_grow" }),
    buildDeceptiveWatForFakeControl("fake_wat_memory_grow"),
    ["ws_clear"]
  );
  assert.equal(fakeGrowRes.verified, false);
  assert.equal(fakeGrowRes.tlsfMemoryGrowSites.length, 0);
  assert.ok(fakeGrowRes.reasons.includes("reachable_non_tlsf_memory_grow_forbidden"));

  // Mismatched binary body at a pinned exempted index (builtin_hex_count32) with unchanged WAT MUST fail exemption check!
  const hexCountPinEntry = [...PINNED_BUILTIN_FORMAT_I32_DIV_REM_EXEMPTIONS.entries()].find(
    ([, spec]) => spec.role === "builtin_hex_count32"
  );
  assert.ok(hexCountPinEntry, "Expected pinned builtin_hex_count32 exemption entry");
  const pinnedHexCountIdx = hexCountPinEntry[0];
  const mutatedWasm = new Uint8Array(wasmBytesBin);
  // Locate code section (id=10) function body #pinnedHexCountIdx and flip a harmless i32.const immediate inside it
  let p = 8;
  const readUlebAt = () => {
    let r = 0;
    let s = 0;
    while (true) {
      const b = mutatedWasm[p++];
      r |= (b & 0x7f) << s;
      if ((b & 0x80) === 0) return r >>> 0;
      s += 7;
    }
  };
  let mutatedPinnedFunc = false;
  while (p < mutatedWasm.length) {
    const secId = mutatedWasm[p++];
    const secLen = readUlebAt();
    const secEnd = p + secLen;
    if (secId === 10) {
      const cnt = readUlebAt();
      for (let fi = 0; fi < cnt; fi += 1) {
        const blen = readUlebAt();
        const bStart = p;
        if (fi === pinnedHexCountIdx) {
          // Find i32.const (0x41) opcode inside pinned function and perturb its immediate by 1
          for (let k = bStart + 2; k < bStart + blen - 2; k += 1) {
            if (mutatedWasm[k] === 0x41 && (mutatedWasm[k + 1] & 0x80) === 0) {
              mutatedWasm[k + 1] ^= 0x01;
              mutatedPinnedFunc = true;
              break;
            }
          }
          break;
        }
        p += blen;
      }
      break;
    }
    p = secEnd;
  }
  assert.equal(mutatedPinnedFunc, true, `Expected to locate and perturb binary body of pinned func#${pinnedHexCountIdx}`);
  const reachMutatedPin = analyzeWasmBinaryReachability(mutatedWasm, watText);
  assert.equal(reachMutatedPin.verified, false, `Perturbed binary body at pinned index ${pinnedHexCountIdx} MUST fail exemption!`);
  assert.ok(
    reachMutatedPin.reasons.includes("reachable_crypto_i32_div_rem_forbidden"),
    `Expected reachable_crypto_i32_div_rem_forbidden, got ${JSON.stringify(reachMutatedPin.reasons)}`
  );
});

await test("opfs_wal_immutable_staging_and_enrollment_ordering: same-ref v1->v2 migration allocates fresh immutable ref, interrupted migration preserves intact v1, and duplicate vault init refuses before staging", async () => {
  const v1Fixture = Object.freeze({
    schemaVersion: 1,
    wrappingMethod: WrappingMethod.WebAuthnPrfV1,
    vaultId: "vault-conformance-immut",
    keyId: "key-conformance-immut-1",
    epoch: 3,
    algorithm: KeyAlgorithm.Secp256k1Ecdsa,
    kdfParams: null,
    publicKeyHex: "0216345bf831164a03758eaea5e8b66fee2be7710b8f190ee880249032a29ed66e",
    recoveryRoutes: [WrappingMethod.WebAuthnPrfV1],
    saltHex: "41414141414141414141414141414141",
    ivHex: "525252525252525252525252",
    ciphertextHex: "",
  });
  const { wrappingKey } = await deriveNonExtractableAesKeyFromPrf({
    prfOutput: new Uint8Array(32).fill(0x63),
    salt: hexToBytes(v1Fixture.saltHex),
    vaultId: v1Fixture.vaultId,
    keyId: v1Fixture.keyId,
    epoch: v1Fixture.epoch,
  });
  // Seal a genuine v1 ciphertext matching v1Fixture canonical AAD.
  const aadBytes = buildEnvelopeCanonicalAad(v1Fixture);
  const ctBuf = await globalThis.crypto.subtle.encrypt(
    { name: "AES-GCM", iv: hexToBytes(v1Fixture.ivHex), additionalData: aadBytes, tagLength: 128 },
    wrappingKey,
    new Uint8Array(32).fill(0x27)
  );
  const v1Env = Object.freeze({ ...v1Fixture, ciphertextHex: bytesToHex(new Uint8Array(ctBuf)) });
  const v1Digest = await computeEnvelopeDigest(v1Env);
  const pubDigest = bytesToHex(await sha256(hexToBytes(v1Env.publicKeyHex)));
  const sameRef = "shared-slot0.json";

  const slots = new InMemorySlotBackend();
  const ks = new InMemoryJournalKeyStore();
  const locks = new InMemoryExclusiveLockManager();
  const envStore = new InMemoryEnvelopeStore();
  const wal = new OpfsDualSlotWal({
    vaultId: v1Env.vaultId,
    slotBackend: slots,
    keyStore: ks,
    locksManager: locks,
    envelopeStore: envStore,
  });

  // 1. Atomic locked initializeVault stages committedEnvelope and rejects duplicate init before touching store.
  await wal.initializeVault({
    keyId: v1Env.keyId,
    epoch: v1Env.epoch,
    keyBindingDigest: pubDigest,
    minEnvelopeVersion: ENVELOPE_SCHEMA_VERSION_V1,
    committedEnvelope: v1Env,
    committedEnvelopeDigest: v1Digest,
    committedEnvelopeRef: sameRef,
    legacyEnvelopeRef: sameRef,
    envelopeStore: envStore,
  });
  const v1BytesBefore = bytesToHex(envStore._files.get(sameRef));
  const stageCountBeforeDup = envStore.stageFlushCount;
  await expectErrorCode(
    () =>
      wal.initializeVault({
        keyId: v1Env.keyId,
        epoch: v1Env.epoch,
        keyBindingDigest: pubDigest,
        minEnvelopeVersion: ENVELOPE_SCHEMA_VERSION_V1,
        committedEnvelope: v1Env,
        committedEnvelopeDigest: v1Digest,
        committedEnvelopeRef: sameRef,
        legacyEnvelopeRef: sameRef,
        envelopeStore: envStore,
      }),
    ErrorCode.ERR_WAL_CORRUPT
  );
  assert.equal(envStore.stageFlushCount, stageCountBeforeDup);
  assert.equal(bytesToHex(envStore._files.get(sameRef)), v1BytesBefore);

  // 2. Interrupted same-ref migration before WAL publish preserves intact v1 and recovers cleanly.
  const consent = {
    explicitMigration: true,
    vaultId: v1Env.vaultId,
    keyId: v1Env.keyId,
    epoch: v1Env.epoch,
  };
  slots.failNextFlush = true;
  await expectErrorCode(
    () =>
      executeExplicitV1ToV2Migration({
        wal,
        envelopeStore: envStore,
        v1Envelope: v1Env,
        wrappingKey,
        vaultId: v1Env.vaultId,
        keyId: v1Env.keyId,
        epoch: v1Env.epoch,
        allowLegacyV1Migration: true,
        legacyMigrationConsent: consent,
        targetEnvelopeRef: sameRef,
        legacyEnvelopeRef: sameRef,
      }),
    ErrorCode.ERR_STORAGE_FAILURE
  );
  assert.equal(bytesToHex(envStore._files.get(sameRef)), v1BytesBefore);
  const recIntact = await wal.recover({ envelopeStore: envStore });
  assert.equal(wal.fenced, false);
  assert.equal(recIntact.minEnvelopeVersion, ENVELOPE_SCHEMA_VERSION_V1);
  assert.equal(recIntact.committedEnvelopeRef, sameRef);

  // 3. Retry same-ref migration succeeds cleanly on a fresh immutable ref and retires superseded ref post-commit.
  const migRes = await executeExplicitV1ToV2Migration({
    wal,
    envelopeStore: envStore,
    v1Envelope: v1Env,
    wrappingKey,
    vaultId: v1Env.vaultId,
    keyId: v1Env.keyId,
    epoch: v1Env.epoch,
    allowLegacyV1Migration: true,
    legacyMigrationConsent: consent,
    targetEnvelopeRef: sameRef,
    legacyEnvelopeRef: sameRef,
  });
  assert.equal(migRes.ok, true);
  assert.notEqual(migRes.committedEnvelopeRef, sameRef);
  assert.equal(migRes.minEnvelopeVersion, ENVELOPE_SCHEMA_VERSION_V2);
  assert.equal(migRes.bothSlotsLegacyFree, true);
  assert.equal(await envStore.hasEnvelope(sameRef), false);
  assert.equal(await envStore.hasEnvelope(migRes.committedEnvelopeRef), true);
});

console.log(`==> ALL ${passed} Node conformance checks PASSED (0 failures)!`);
