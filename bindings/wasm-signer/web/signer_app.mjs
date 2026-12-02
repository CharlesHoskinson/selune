// External ES module for top-level signer.html (CSP script-src 'self' compliant, zero inline scripts).

import {
  CustodyMode,
  ErrorCode,
  KeyAlgorithm,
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

const controller = new BrowserHardenedWasmSignerController();
const approvals = new ApprovalRegistry();
const statusEl = document.getElementById("posture-status");
const handoffPanel = document.getElementById("handoff-panel");
const handoffDetails = document.getElementById("handoff-details");
const approveBtn = document.getElementById("approve-handoff-btn");
const rejectBtn = document.getElementById("reject-handoff-btn");

let pendingHandoff = null;
let cachedPosture = null;

async function initSigner() {
  cachedPosture = await controller.probePosture();
  if (statusEl) {
    statusEl.textContent = `Posture: ${cachedPosture.isolation_posture} | docCOI=${cachedPosture.documentCrossOriginIsolated} | workerCOI=${cachedPosture.workerCrossOriginIsolated} | openerNull=${window.opener === null}`;
  }

  if (window.location.hash && window.location.hash.includes("selune_req=")) {
    try {
      pendingHandoff = decodePublicHandoffRequest(window.location.hash);
      if (handoffPanel && handoffDetails) {
        handoffPanel.hidden = false;
        handoffDetails.textContent = JSON.stringify(
          {
            relyingOrigin: pendingHandoff.relyingOrigin,
            keyId: pendingHandoff.keyId,
            keyEpoch: pendingHandoff.keyEpoch,
            profile: pendingHandoff.profile,
            purpose: pendingHandoff.purpose,
            inputDigestHex: pendingHandoff.inputDigestHex,
            requestId: pendingHandoff.requestId,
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
      const canonical = pendingHandoff.payload
        ? buildCanonicalTranscript({
            algorithm: pendingHandoff.algorithm,
            profile: pendingHandoff.profile,
            relyingOrigin: pendingHandoff.relyingOrigin,
            purpose: pendingHandoff.purpose,
            payload: pendingHandoff.payload,
          })
        : pendingHandoff.digest32;
      const digestHex = bytesToHex(await sha256(canonical));
      if (digestHex !== pendingHandoff.inputDigestHex) {
        throw new Error("Transcript digest mismatch on handoff approval");
      }
      const res = await controller.executeSigningAttempt({
        posture: cachedPosture,
        requestId: pendingHandoff.requestId,
        inputDigestHex: digestHex,
        custodyMode: CustodyMode.EphemeralSessionMode,
        profile: pendingHandoff.profile,
        canonicalInputBytes: canonical,
        prehashAuthorized: pendingHandoff.prehashAuthorized,
        keyId: pendingHandoff.keyId,
        keyEpoch: pendingHandoff.keyEpoch,
      });
      const frag = encodePublicHandoffResponse({
        sessionId: pendingHandoff.sessionId,
        requestId: pendingHandoff.requestId,
        inputDigestHex: digestHex,
        ok: true,
        signatureHex: res.signatureHex,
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

// Structured API exposed for top-level UI & Playwright E2E verification
window.__SELUNE_SIGNER__ = {
  controller,
  approvals,
  ready: initSigner(),
  getPendingHandoff: () => pendingHandoff,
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
    return controller.enrollPersistentP256(args);
  },
  async revokePersistentP256(args) {
    return controller.revokePersistentP256(args);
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
  async runWalWorkerOp(payload) {
    const { data } = await controller._runOneShotWorker(controller.signingWorkerUrl, payload);
    return data;
  },
  async runWalContention(vaultId, holdMs = 120) {
    // Launch two concurrent Dedicated Workers competing on the exact same navigator.locks vault name
    const p1 = controller._runOneShotWorker(controller.signingWorkerUrl, {
      type: "wal_hold_lock_contention",
      vaultId,
      holdMs,
      tag: "worker-1",
    });
    const p2 = controller._runOneShotWorker(controller.signingWorkerUrl, {
      type: "wal_hold_lock_contention",
      vaultId,
      holdMs,
      tag: "worker-2",
    });
    const [r1, r2] = await Promise.all([p1, p2]);
    return { w1: r1.data.result, w2: r2.data.result };
  },
  async executeAttempt(args) {
    const posture = cachedPosture ?? (await controller.probePosture());
    return controller.executeSigningAttempt({ posture, ...args });
  },
  async testSecondRequestWorkerReuse(args) {
    const posture = cachedPosture ?? (await controller.probePosture());
    const first = await controller.executeSigningAttempt({
      posture,
      ...args,
      keepAliveForReuseTest: true,
    });
    const worker = first._testWorkerRef;
    try {
      const secondReply = await new Promise((resolve) => {
        worker.addEventListener("message", (ev) => resolve(ev.data), { once: true });
        worker.postMessage({
          type: "sign_once",
          requestId: generateRandomId128(),
          inputDigestHex: args.inputDigestHex,
          custodyMode: CustodyMode.EphemeralSessionMode,
          profile: args.profile,
          canonicalInputHex: args.canonicalInputHex ?? bytesToHex(new Uint8Array(args.canonicalInputBytes)),
          keyId: args.keyId,
          keyEpoch: args.keyEpoch ?? 1,
        });
      });
      return { firstOk: first.ok, secondReply };
    } finally {
      worker.terminate();
    }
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
