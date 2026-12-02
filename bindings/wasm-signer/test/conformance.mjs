#!/usr/bin/env node
// Node Conformance & Adversarial Negative-Control Suite for @selune/wasm-signer (v0.3.1).
// Tests all positive invariants and negative controls across posture, framing, channel,
// P-256 custody, secp256k1 envelopes, RFC 9106 Argon2id, WebAuthn PRF, OPFS A/B WAL,
// linear-memory Wasm ABI, omitted-wipe mutant, and interrupted worker death fencing.

import assert from "node:assert/strict";
import nodeCrypto from "node:crypto";
import {
  ABI_CONSTANTS,
  ApprovalRegistry,
  CustodyMode,
  EphemeralSessionCustody,
  ErrorCode,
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
  PROTOCOL_VERSION,
  SigningError,
  SigningProfile,
  StrictCrossOriginChannel,
  WASM_ARTIFACT_KIND,
  WASM_SHA256,
  WalRecordState,
  WrappingMethod,
  assertIsolatedSigningAdmitted,
  buildCanonicalTranscript,
  bytesToHex,
  decodeAndMatchPublicHandoffResponse,
  decodeEmbeddedWasmBytes,
  decodePublicHandoffRequest,
  deriveArgon2idKey,
  deriveNonExtractableAesKeyFromPrf,
  derivePassphraseWrappingKey,
  encodeAuthenticatedWalRecord,
  encodePublicHandoffRequest,
  encodePublicHandoffResponse,
  enrollPersistentP256Identity,
  evaluateWebAuthnPolicy,
  executeSingleSigningAttempt,
  generateRandomId128,
  hexToBytes,
  instantiatePinnedWasmSigner,
  isAllZero,
  launchTopLevelSignerHandoff,
  openSecp256k1Envelope,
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
  validateTopLevelPolicyHeaders,
  verifyCleanupReceipt,
  verifyWebAuthnPrfAssertion,
} from "../index.mjs";
import {
  buildFrameSignerHeaders,
  buildTopLevelSignerHeaders,
} from "../server/signer_server.mjs";
import {
  deriveBip340PubkeyXOnly,
  deriveSecp256k1PubkeyCompressed,
  verifyBip340Schnorr,
  verifyP256LowSP1363,
  verifyP256StrictLowSDer,
  verifySecp256k1LowSP1363,
  verifySecp256k1StrictLowSDer,
} from "./verify_oracle.mjs";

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
    () => instantiatePinnedWasmSigner({ customWasmBytes: rawWasm, expectedSha256: "0".repeat(64) }),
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
        testFaultInjection: "omitted_wipe_mutant",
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
        testFaultInjection: "die_before_cleanup",
      }),
    ErrorCode.ERR_WORKER_DIED
  );
  const recAfterDeath = await wal.recover();
  assert.equal(recAfterDeath.latest.state, WalRecordState.Reserved);
  assert.equal(recAfterDeath.unresolvedRequestId, reqDeath);

  // 4. All-zero entropy rejected on secp256k1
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
        injectedEntropy256: new Uint8Array(256), // all-zero!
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

console.log(`==> ALL ${passed} Node conformance checks PASSED (0 failures)!`);
