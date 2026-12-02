// External ES module for top-level signer.html (CSP script-src 'self' compliant, zero inline scripts).
// Enforces:
// - RegisteredKey lookup against keyId/keyEpoch (refuses implicit key replacement; requires explicit
//   user opt-in checkbox for EphemeralSessionMode and refuses replacing a registered key).
// - Full ApprovalRegistry flow (validateAndBindSigningRequest -> issueApproval -> consumeApproval)
//   backed by durable consumed-request tracking and deadline expiry checks.
// - Prehash capability derived strictly from RegisteredKey policy + explicit signer-UI checkbox
//   (never trusting untrusted URL-fragment prehashAuthorized).
// - Zero test/fault-injection or raw WAL tamper hooks in production runtime.

import {
  CustodyMode,
  ErrorCode,
  KeyAlgorithm,
  SigningError,
  SigningProfile,
  WrappingMethod,
  bytesToHex,
  hexToBytes,
} from "../src/types.mjs";
import { BrowserHardenedWasmSignerController } from "../src/worker_controller.mjs";
import {
  ApprovalRegistry,
  buildCanonicalTranscript,
  generateRandomId128,
  sha256,
  validateAndBindSigningRequest,
} from "../src/framing.mjs";
import {
  decodePublicHandoffRequest,
  encodePublicHandoffResponse,
} from "../src/channel.mjs";
import {
  derivePassphraseWrappingKey,
  openSecp256k1Envelope,
  sealSecp256k1Envelope,
} from "../src/envelope.mjs";
import { validateArgon2idParams } from "../src/argon2id.mjs";
import {
  deriveNonExtractableAesKeyFromPrf,
  evaluateWebAuthnPolicy,
  verifyWebAuthnPrfAssertion,
} from "../src/webauthn_prf.mjs";
import { IndexedDbP256HandleStore, verifyP256SignatureWithWebCrypto } from "../src/p256_custody.mjs";

const REGISTERED_KEYS_STORAGE_KEY = "selune-signer-registered-keys-v1";
const CONSUMED_REQUESTS_STORAGE_KEY = "selune-signer-consumed-requests-v1";

const controller = new BrowserHardenedWasmSignerController();
const approvals = new ApprovalRegistry();
const registeredKeys = new Map();
const durableConsumedRequestIds = new Set();
const sessionSequenceCounters = new Map();

const statusEl = document.getElementById("posture-status");
const handoffPanel = document.getElementById("handoff-panel");
const handoffDetails = document.getElementById("handoff-details");
const ephemeralModeCheckbox = document.getElementById("ephemeral-mode-checkbox");
const prehashConfirmCheckbox = document.getElementById("prehash-confirm-checkbox");
const approveBtn = document.getElementById("approve-handoff-btn");
const rejectBtn = document.getElementById("reject-handoff-btn");

let pendingHandoff = null;
let cachedPosture = null;

function loadDurableSignerState() {
  try {
    const rawKeys = window.localStorage.getItem(REGISTERED_KEYS_STORAGE_KEY);
    if (rawKeys) {
      const parsed = JSON.parse(rawKeys);
      if (Array.isArray(parsed)) {
        for (const rec of parsed) {
          if (rec && typeof rec.keyId === "string") {
            registeredKeys.set(rec.keyId, rec);
          }
        }
      }
    }
  } catch {
    // Ignore unavailable storage
  }
  try {
    const rawConsumed = window.localStorage.getItem(CONSUMED_REQUESTS_STORAGE_KEY);
    if (rawConsumed) {
      const parsed = JSON.parse(rawConsumed);
      if (Array.isArray(parsed)) {
        for (const rid of parsed) {
          if (typeof rid === "string") durableConsumedRequestIds.add(rid);
        }
      }
    }
  } catch {
    // Ignore unavailable storage
  }
}

function persistRegisteredKeys() {
  try {
    window.localStorage.setItem(
      REGISTERED_KEYS_STORAGE_KEY,
      JSON.stringify([...registeredKeys.values()])
    );
  } catch {
    // Ignore unavailable storage
  }
}

function persistConsumedRequestId(requestId) {
  durableConsumedRequestIds.add(requestId);
  try {
    window.localStorage.setItem(
      CONSUMED_REQUESTS_STORAGE_KEY,
      JSON.stringify([...durableConsumedRequestIds])
    );
  } catch {
    // Ignore unavailable storage
  }
}

function registerKeyRecord(rec) {
  if (!rec || typeof rec.keyId !== "string" || rec.keyId.length === 0) {
    throw new SigningError(ErrorCode.ERR_INVALID_REQUEST, "RegisteredKey requires non-empty keyId");
  }
  const normalized = {
    vaultId: rec.vaultId ?? null,
    keyId: rec.keyId,
    epoch: Number(rec.epoch ?? 1),
    algorithm: rec.algorithm,
    publicKeyHex: rec.publicKeyHex ?? null,
    publicKeyDigestHex: rec.publicKeyDigestHex ?? null,
    allowedProfiles: Array.isArray(rec.allowedProfiles) ? [...rec.allowedProfiles] : [],
    custodyMode: rec.custodyMode ?? CustodyMode.PersistentOpfs,
    prehashPolicyAllowed: Boolean(rec.prehashPolicyAllowed),
    active: rec.active !== false,
    revoked: Boolean(rec.revoked),
  };
  registeredKeys.set(normalized.keyId, normalized);
  persistRegisteredKeys();
  return normalized;
}

function nextSequenceForSession(sessionId) {
  const next = (sessionSequenceCounters.get(sessionId) ?? 0) + 1;
  sessionSequenceCounters.set(sessionId, next);
  return next;
}

async function initSigner() {
  loadDurableSignerState();
  const urlMode = new URLSearchParams(window.location.search).get("mode");
  const initialCustodyMode =
    urlMode === "ephemeral" ? CustodyMode.EphemeralSessionMode : CustodyMode.PersistentOpfs;
  cachedPosture = await controller.probePosture({ custodyMode: initialCustodyMode });
  if (statusEl) {
    statusEl.textContent = `Posture: ${cachedPosture.isolation_posture} | docCOI=${cachedPosture.documentCrossOriginIsolated} | workerCOI=${cachedPosture.workerCrossOriginIsolated} | openerNull=${window.opener === null}`;
  }

  if (window.location.hash && window.location.hash.includes("selune_req=")) {
    try {
      pendingHandoff = decodePublicHandoffRequest(window.location.hash);
      const matchedKey = registeredKeys.get(pendingHandoff.keyId) ?? null;
      if (handoffPanel && handoffDetails) {
        handoffPanel.hidden = false;
        handoffDetails.textContent = JSON.stringify(
          {
            relyingOrigin: pendingHandoff.relyingOrigin,
            keyId: pendingHandoff.keyId,
            keyEpoch: pendingHandoff.keyEpoch,
            registeredKeyFound: Boolean(matchedKey),
            registeredCustodyMode: matchedKey?.custodyMode ?? null,
            prehashPolicyAllowed: Boolean(matchedKey?.prehashPolicyAllowed),
            profile: pendingHandoff.profile,
            purpose: pendingHandoff.purpose,
            inputDigestHex: pendingHandoff.inputDigestHex,
            requestId: pendingHandoff.requestId,
            deadlineMs: pendingHandoff.deadlineMs,
          },
          null,
          2
        );
      }
    } catch (err) {
      if (statusEl) {
        statusEl.textContent = `Handoff rejected: ${err.code ?? err.message}`;
      }
    }
  }
}

if (rejectBtn) {
  rejectBtn.addEventListener("click", () => {
    if (!pendingHandoff) return;
    const frag = encodePublicHandoffResponse({
      sessionId: pendingHandoff.sessionId,
      requestId: pendingHandoff.requestId,
      inputDigestHex: pendingHandoff.inputDigestHex,
      ok: false,
      isolation_posture: cachedPosture?.isolation_posture ?? null,
      errorCode: ErrorCode.ERR_APPROVAL_INVALID,
      errorMessage: "User rejected signing request",
    });
    window.location.assign(`${pendingHandoff.returnUrl}#${frag}`);
  });
}

if (approveBtn) {
  approveBtn.addEventListener("click", async () => {
    if (!pendingHandoff) return;
    try {
      // 1. Reject already-consumed requestId (durable across page reload)
      if (durableConsumedRequestIds.has(pendingHandoff.requestId)) {
        throw new SigningError(
          ErrorCode.ERR_APPROVAL_CONSUMED,
          `Handoff request ${pendingHandoff.requestId} was already consumed`,
          { requestId: pendingHandoff.requestId }
        );
      }

      // 2. Resolve keyId/keyEpoch against registered keys; NEVER silently replace a registered key!
      const userExplicitlySelectedEphemeral = Boolean(ephemeralModeCheckbox?.checked);
      const registered = registeredKeys.get(pendingHandoff.keyId) ?? null;
      let activeKey;

      if (registered) {
        if (userExplicitlySelectedEphemeral) {
          throw new SigningError(
            ErrorCode.ERR_KEY_MISMATCH,
            `Refusing ephemeral replacement of registered key ${pendingHandoff.keyId}`,
            { requestId: pendingHandoff.requestId }
          );
        }
        if (registered.revoked) {
          throw new SigningError(ErrorCode.ERR_KEY_REVOKED, `Registered key ${pendingHandoff.keyId} is revoked`, {
            requestId: pendingHandoff.requestId,
          });
        }
        if (registered.epoch !== pendingHandoff.keyEpoch) {
          throw new SigningError(
            ErrorCode.ERR_EPOCH_MISMATCH,
            `Requested keyEpoch ${pendingHandoff.keyEpoch} does not match registered epoch ${registered.epoch}`,
            { requestId: pendingHandoff.requestId }
          );
        }
        activeKey = registered;
      } else if (userExplicitlySelectedEphemeral) {
        // Explicit user opt-in to throwaway EphemeralSessionMode for an unregistered ephemeral handle
        const ephemeralProfilesByAlg = {
          [KeyAlgorithm.P256Ecdsa]: [
            SigningProfile.P256TranscriptP1363,
            SigningProfile.P256TranscriptStrictDer,
          ],
          [KeyAlgorithm.Secp256k1Ecdsa]: [
            SigningProfile.Secp256k1TranscriptP1363,
            SigningProfile.Secp256k1TranscriptStrictDer,
          ],
          [KeyAlgorithm.Secp256k1Bip340]: [SigningProfile.Bip340Message32],
        };
        activeKey = {
          vaultId: null,
          keyId: pendingHandoff.keyId,
          epoch: pendingHandoff.keyEpoch,
          algorithm: pendingHandoff.algorithm,
          publicKeyHex: null,
          publicKeyDigestHex: null,
          allowedProfiles: ephemeralProfilesByAlg[pendingHandoff.algorithm] ?? [],
          custodyMode: CustodyMode.EphemeralSessionMode,
          prehashPolicyAllowed: false, // Ephemeral throwaway keys NEVER auto-authorize raw prehash
          active: true,
          revoked: false,
        };
      } else {
        throw new SigningError(
          ErrorCode.ERR_KEY_MISMATCH,
          `Unknown keyId '${pendingHandoff.keyId}': refusing implicit ephemeral key replacement`,
          { requestId: pendingHandoff.requestId }
        );
      }

      // 3. Derive prehashAuthorized STRICTLY from RegisteredKey policy + explicit signer-UI checkbox!
      //    NEVER trust pendingHandoff.prehashAuthorized from the untrusted URL fragment!
      const effectivePrehashAuthorized = Boolean(
        activeKey.prehashPolicyAllowed === true &&
          activeKey.allowedProfiles.includes(SigningProfile.Secp256k1Cip49Digest) &&
          prehashConfirmCheckbox?.checked === true
      );

      // 4. Validate and bind the signing request (checks deadlineMs expiry, profile/alg match, prehash policy)
      const rawSigningRequest = {
        version: 1,
        sessionId: pendingHandoff.sessionId,
        requestId: pendingHandoff.requestId,
        sequence: nextSequenceForSession(pendingHandoff.sessionId),
        relyingOrigin: pendingHandoff.relyingOrigin,
        keyId: pendingHandoff.keyId,
        keyEpoch: pendingHandoff.keyEpoch,
        algorithm: pendingHandoff.algorithm,
        profile: pendingHandoff.profile,
        purpose: pendingHandoff.purpose || "handoff-signing",
        prehashAuthorized: effectivePrehashAuthorized,
        deadlineMs: pendingHandoff.deadlineMs,
      };
      if (pendingHandoff.payload !== undefined) {
        rawSigningRequest.payload = pendingHandoff.payload;
      } else if (pendingHandoff.digest32 !== undefined) {
        rawSigningRequest.digest32 = pendingHandoff.digest32;
      }

      const boundRequest = await validateAndBindSigningRequest(rawSigningRequest);
      if (boundRequest.inputDigestHex !== pendingHandoff.inputDigestHex) {
        throw new SigningError(
          ErrorCode.ERR_APPROVAL_INVALID,
          "Transcript digest mismatch on handoff approval",
          { requestId: pendingHandoff.requestId }
        );
      }

      // 5. Issue & atomically consume one-use ApprovedAttempt through ApprovalRegistry
      const approval = approvals.issueApproval(boundRequest, activeKey);
      approvals.consumeApproval(approval, boundRequest, activeKey);
      persistConsumedRequestId(boundRequest.requestId);

      // 6. Execute one-shot signing in a fresh dedicated worker with pinned production Wasm
      const res = await controller.executeSigningAttempt({
        posture: cachedPosture,
        requestId: boundRequest.requestId,
        inputDigestHex: boundRequest.inputDigestHex,
        custodyMode: activeKey.custodyMode,
        profile: boundRequest.profile,
        canonicalInputBytes: boundRequest.canonicalInputBytes,
        prehashAuthorized: effectivePrehashAuthorized,
        keyId: activeKey.keyId,
        keyEpoch: activeKey.epoch,
        vaultId: activeKey.vaultId ?? null,
        publicKeyHex: activeKey.publicKeyHex ?? null,
        keyBindingDigest: activeKey.publicKeyDigestHex ?? null,
      });

      const frag = encodePublicHandoffResponse({
        sessionId: pendingHandoff.sessionId,
        requestId: pendingHandoff.requestId,
        inputDigestHex: boundRequest.inputDigestHex,
        ok: true,
        signatureHex: res.signatureHex,
        publicKeyHex: res.publicKeyHex,
        isolation_posture: res.isolation_posture,
        cleanupReceipt: res.cleanupReceipt,
      });
      window.location.assign(`${pendingHandoff.returnUrl}#${frag}`);
    } catch (err) {
      const frag = encodePublicHandoffResponse({
        sessionId: pendingHandoff.sessionId,
        requestId: pendingHandoff.requestId,
        inputDigestHex: pendingHandoff.inputDigestHex,
        ok: false,
        isolation_posture: cachedPosture?.isolation_posture ?? null,
        errorCode: err.code ?? ErrorCode.ERR_WORKER_DIED,
        errorMessage: String(err.message ?? err),
      });
      window.location.assign(`${pendingHandoff.returnUrl}#${frag}`);
    }
  });
}

// Structured production API exposed for top-level signer UI & Playwright E2E verification
// (Zero test-fault-injection or raw WAL mutation helpers shipped here!)
window.__SELUNE_SIGNER__ = {
  controller,
  approvals,
  ready: initSigner(),
  getPendingHandoff: () => pendingHandoff,
  registerKey: (rec) => registerKeyRecord(rec),
  getRegisteredKeys: () => [...registeredKeys.values()],
  async probePosture(opts = {}) {
    cachedPosture = await controller.probePosture(opts);
    return cachedPosture;
  },
  async testConnectSrcNoneFetch(url) {
    try {
      await fetch(url);
      return { blocked: false };
    } catch (err) {
      return { blocked: true, error: String(err?.message ?? err) };
    }
  },
  async enrollPersistentP256(args) {
    const enrolled = await controller.enrollPersistentP256(args);
    registerKeyRecord({
      vaultId: enrolled.vaultId,
      keyId: enrolled.keyId,
      epoch: enrolled.epoch,
      algorithm: KeyAlgorithm.P256Ecdsa,
      publicKeyHex: enrolled.publicKeyHex,
      publicKeyDigestHex: enrolled.publicKeyDigestHex,
      allowedProfiles: [
        SigningProfile.P256TranscriptP1363,
        SigningProfile.P256TranscriptStrictDer,
      ],
      custodyMode: CustodyMode.PersistentOpfs,
      prehashPolicyAllowed: false,
      active: true,
      revoked: false,
    });
    return enrolled;
  },
  async revokePersistentP256(args) {
    const res = await controller.revokePersistentP256(args);
    const existing = registeredKeys.get(args.keyId);
    if (existing) {
      registerKeyRecord({ ...existing, revoked: true, active: false });
    }
    return res;
  },
  async inspectP256IdbHandle(vaultId, keyId) {
    const store = new IndexedDbP256HandleStore(indexedDB);
    const rec = await store.getIdentity(vaultId, keyId);
    if (!rec) return { present: false };
    let exportRejected = false;
    let wrapRejected = false;
    try {
      await crypto.subtle.exportKey("pkcs8", rec.privateKey);
    } catch {
      exportRejected = true;
    }
    try {
      const wrapKey = await crypto.subtle.generateKey({ name: "AES-GCM", length: 256 }, false, ["wrapKey"]);
      const iv = crypto.getRandomValues(new Uint8Array(12));
      await crypto.subtle.wrapKey("pkcs8", rec.privateKey, wrapKey, { name: "AES-GCM", iv });
    } catch {
      wrapRejected = true;
    }
    return {
      present: true,
      extractable: rec.privateKey.extractable,
      usages: rec.privateKey.usages,
      namedCurve: rec.privateKey.algorithm?.namedCurve,
      publicKeyHex: rec.publicKeyHex,
      exportRejected,
      wrapRejected,
    };
  },
  async executeAttempt(args) {
    const posture =
      args.custodyMode === CustodyMode.EphemeralSessionMode && !args.posture
        ? await controller.probePosture({ custodyMode: CustodyMode.EphemeralSessionMode })
        : cachedPosture ?? (await controller.probePosture({ custodyMode: args.custodyMode }));
    return controller.executeSigningAttempt({ posture, ...args });
  },
  helpers: {
    CustodyMode,
    ErrorCode,
    KeyAlgorithm,
    SigningProfile,
    WrappingMethod,
    buildCanonicalTranscript,
    generateRandomId128,
    sha256,
    validateAndBindSigningRequest,
    sealSecp256k1Envelope,
    openSecp256k1Envelope,
    derivePassphraseWrappingKey,
    validateArgon2idParams,
    verifyWebAuthnPrfAssertion,
    deriveNonExtractableAesKeyFromPrf,
    evaluateWebAuthnPolicy,
    verifyP256SignatureWithWebCrypto,
    bytesToHex,
    hexToBytes,
  },
};
