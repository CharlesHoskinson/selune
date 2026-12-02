// External ES module for delegated cross-origin frame.html (CSP script-src 'self' compliant).
// Accepts PUBLIC requests only; never approves signatures inside an iframe;
// validates parentOrigin against the server-served allowlist constant (SERVED_ALLOWED_FRAME_ANCESTORS),
// pins parent WindowProxy + sessionId + MessagePort lifetime, and never forwards untrusted
// requester-claimed prehashAuthorized capability grants.

import { BrowserHardenedWasmSignerController } from "../src/worker_controller.mjs";
import { StrictCrossOriginChannel, encodePublicHandoffRequest } from "../src/channel.mjs";
import { ErrorCode, PROTOCOL_VERSION } from "../src/types.mjs";
import { evaluateWebAuthnPolicy } from "../src/webauthn_prf.mjs";
import { SERVED_ALLOWED_FRAME_ANCESTORS } from "./frame_allowlist.mjs";

const controller = new BrowserHardenedWasmSignerController();
const statusEl = document.getElementById("frame-status");

const params = new URLSearchParams(window.location.search);
const requestedParentOrigin = params.get("parentOrigin");
const sessionId = params.get("sessionId");

const isAllowedParentOrigin =
  typeof requestedParentOrigin === "string" &&
  SERVED_ALLOWED_FRAME_ANCESTORS.includes(requestedParentOrigin);
const expectedParentOrigin = isAllowedParentOrigin ? requestedParentOrigin : null;

let channel = null;
let framePosture = null;
let originRejectionCode = isAllowedParentOrigin ? null : ErrorCode.ERR_INVALID_ORIGIN;

async function initFrame() {
  framePosture = await controller.probePosture();
  if (!isAllowedParentOrigin) {
    if (statusEl) {
      statusEl.textContent = `Frame refused unlisted parentOrigin (${originRejectionCode})`;
    }
    return;
  }

  if (statusEl) {
    statusEl.textContent = `Frame posture: ${framePosture.isolation_posture} | docCOI=${framePosture.documentCrossOriginIsolated} | workerCOI=${framePosture.workerCrossOriginIsolated}`;
  }

  if (expectedParentOrigin && sessionId && window.parent && window.parent !== window) {
    channel = new StrictCrossOriginChannel({
      expectedOrigin: expectedParentOrigin,
      expectedSourceWindow: window.parent,
      sessionId,
      onMessage: (msg) => {
        if (msg.type === "approve_in_frame_attempt") {
          // Framed gestures CANNOT approve signing! Always refuse & require top-level signer handoff.
          channel.postToPort({
            version: PROTOCOL_VERSION,
            sessionId,
            requestId: msg.requestId,
            ok: false,
            code: ErrorCode.ERR_POSTURE_UNAVAILABLE,
            message: "Framed context accepts public requests only; top-level signer approval required",
            requiresTopLevelHandoff: true,
          });
          return;
        }
        if (msg.type === "public_request") {
          // Never forward requester-claimed prehashAuthorized capability; top-level signer derives
          // prehash authorization solely from registered key policy + explicit signer-UI confirmation.
          const handoffFragment = encodePublicHandoffRequest({
            sessionId,
            requestId: msg.requestId,
            relyingOrigin: expectedParentOrigin,
            returnUrl: msg.returnUrl,
            keyId: msg.keyId,
            keyEpoch: msg.keyEpoch,
            algorithm: msg.algorithm,
            profile: msg.profile,
            purpose: msg.purpose,
            inputDigestHex: msg.inputDigestHex,
            payloadHex: msg.payloadHex ?? null,
            digest32Hex: msg.digest32Hex ?? null,
            prehashAuthorized: false,
            deadlineMs: msg.deadlineMs,
          });
          channel.postToPort({
            version: PROTOCOL_VERSION,
            sessionId,
            requestId: msg.requestId,
            ok: true,
            isolation_posture: framePosture.isolation_posture,
            handoffUrl: `${window.location.origin}/web/signer.html#${handoffFragment}`,
          });
        }
      },
    });
    channel.attachLifecycleRetirement(window);

    window.addEventListener("message", (ev) => {
      try {
        if (ev.data?.type === "bootstrap_port") {
          channel.bindPortFromBootstrapEvent(ev);
          channel.postToPort({
            version: PROTOCOL_VERSION,
            sessionId,
            type: "frame_ready",
            posture: framePosture,
            webAuthnCreateCheck: evaluateWebAuthnPolicy({
              operation: "create",
              isTopLevel: false,
              permissionsPolicy: framePosture.permissionsPolicy,
              conditional: false,
              hasTransientActivation: Boolean(navigator.userActivation?.isActive),
            }),
            webAuthnGetCheck: evaluateWebAuthnPolicy({
              operation: "get",
              isTopLevel: false,
              permissionsPolicy: framePosture.permissionsPolicy,
              conditional: false,
              hasTransientActivation: Boolean(navigator.userActivation?.isActive),
            }),
          });
        }
      } catch (err) {
        // Silently drop or report protocol violations on pinned parent origin only
        if (ev.origin === expectedParentOrigin && ev.source === window.parent) {
          window.parent.postMessage(
            { ok: false, code: err.code ?? ErrorCode.ERR_INVALID_CHANNEL, message: String(err.message ?? err) },
            expectedParentOrigin
          );
        }
      }
    });

    // Notify parent that frame is booted on exact allowlisted expectedParentOrigin (never "*")
    window.parent.postMessage(
      {
        version: PROTOCOL_VERSION,
        sessionId,
        type: "frame_booted",
        isolation_posture: framePosture.isolation_posture,
      },
      expectedParentOrigin
    );
  }
}

window.__SELUNE_FRAME__ = {
  ready: initFrame(),
  getPosture: () => framePosture,
  getChannel: () => channel,
  getAllowedParentOrigins: () => SERVED_ALLOWED_FRAME_ANCESTORS,
  getOriginRejectionCode: () => originRejectionCode,
};
