// Strict cross-origin postMessage / MessagePort channel and opener-independent
// top-level public handoff with direct-navigation fallback (WASM-SIGN-020, 042).

import {
  ErrorCode,
  PROTOCOL_VERSION,
  SigningError,
  bytesToHex,
  hexToBytes,
} from "./types.mjs";
import { validateId128, validateOrigin } from "./framing.mjs";

const FORBIDDEN_CHANNEL_KEYS = new Set([
  "secret",
  "secretKey",
  "privateKey",
  "scalar",
  "cryptoKey",
  "prfOutput",
  "prfBytes",
  "passphrase",
  "wrappingKey",
  "rawKey",
]);

export function assertPublicChannelPayload(obj, path = "message") {
  if (obj === null || obj === undefined) return;
  if (typeof globalThis.CryptoKey !== "undefined" && obj instanceof globalThis.CryptoKey) {
    throw new SigningError(ErrorCode.ERR_INVALID_CHANNEL, `Forbidden CryptoKey handle in public channel at ${path}`);
  }
  if (typeof obj !== "object") return;
  if (ArrayBuffer.isView(obj) || obj instanceof ArrayBuffer) return;
  if (Array.isArray(obj)) {
    for (let i = 0; i < obj.length; i += 1) {
      assertPublicChannelPayload(obj[i], `${path}[${i}]`);
    }
    return;
  }
  for (const [k, v] of Object.entries(obj)) {
    if (FORBIDDEN_CHANNEL_KEYS.has(k)) {
      throw new SigningError(ErrorCode.ERR_INVALID_CHANNEL, `Forbidden private field '${k}' in public channel at ${path}`);
    }
    assertPublicChannelPayload(v, `${path}.${k}`);
  }
}

export class StrictCrossOriginChannel {
  constructor({ expectedOrigin, expectedSourceWindow, sessionId, onMessage = null, onRetired = null }) {
    this.expectedOrigin = validateOrigin(expectedOrigin, "expectedOrigin");
    this.expectedSourceWindow = expectedSourceWindow;
    this.sessionId = validateId128(sessionId, "sessionId");
    this._onMessage = onMessage;
    this._onRetired = onRetired;
    this._boundPort = null;
    this._retired = false;
    this._lastSeq = 0;
    this._seenRequestIds = new Set();
  }

  get retired() {
    return this._retired;
  }

  get hasPort() {
    return this._boundPort !== null && !this._retired;
  }

  validateWindowEvent(event) {
    if (this._retired) {
      throw new SigningError(ErrorCode.ERR_INVALID_CHANNEL, "Channel has been retired");
    }
    if (!event || typeof event !== "object") {
      throw new SigningError(ErrorCode.ERR_INVALID_CHANNEL, "Malformed MessageEvent");
    }
    if (event.origin === "null" || event.origin !== this.expectedOrigin) {
      throw new SigningError(
        ErrorCode.ERR_INVALID_ORIGIN,
        `Origin mismatch: expected ${this.expectedOrigin}, got ${String(event.origin)}`
      );
    }
    if (event.source !== this.expectedSourceWindow) {
      throw new SigningError(ErrorCode.ERR_INVALID_CHANNEL, "MessageEvent source WindowProxy mismatch");
    }
    return this._validateEnvelope(event.data);
  }

  _validateEnvelope(data) {
    if (!data || typeof data !== "object" || Array.isArray(data)) {
      throw new SigningError(ErrorCode.ERR_INVALID_CHANNEL, "Channel envelope must be a plain object");
    }
    assertPublicChannelPayload(data);
    if (data.version !== PROTOCOL_VERSION) {
      throw new SigningError(ErrorCode.ERR_INVALID_CHANNEL, `Unsupported channel version: ${String(data.version)}`);
    }
    if (data.sessionId !== this.sessionId) {
      throw new SigningError(ErrorCode.ERR_INVALID_CHANNEL, "Channel sessionId mismatch");
    }
    if (data.type === "bootstrap_port") {
      return data;
    }
    const reqId = validateId128(data.requestId, "requestId");
    if (!Number.isSafeInteger(data.sequence) || data.sequence <= this._lastSeq) {
      throw new SigningError(
        ErrorCode.ERR_REPLAY_DETECTED,
        `Channel sequence replay/out-of-order: got ${String(data.sequence)}, last ${this._lastSeq}`,
        { requestId: reqId }
      );
    }
    if (this._seenRequestIds.has(reqId)) {
      throw new SigningError(ErrorCode.ERR_REPLAY_DETECTED, `Channel requestId replay: ${reqId}`, {
        requestId: reqId,
      });
    }
    if (typeof data.inputDigestHex !== "string" || !/^[0-9a-f]{64}$/.test(data.inputDigestHex)) {
      throw new SigningError(ErrorCode.ERR_INVALID_CHANNEL, "Channel envelope missing valid SHA-256 inputDigestHex", {
        requestId: reqId,
      });
    }
    this._lastSeq = data.sequence;
    this._seenRequestIds.add(reqId);
    return data;
  }

  bindPortFromBootstrapEvent(event) {
    const data = this.validateWindowEvent(event);
    if (data.type !== "bootstrap_port") {
      throw new SigningError(ErrorCode.ERR_INVALID_CHANNEL, "Expected bootstrap_port message");
    }
    const port = Array.isArray(event.ports) && event.ports.length === 1 ? event.ports[0] : null;
    if (!port) {
      throw new SigningError(ErrorCode.ERR_INVALID_CHANNEL, "Bootstrap event must transfer exactly one MessagePort");
    }
    if (this._boundPort) {
      this._retirePortOnly();
    }
    this._boundPort = port;
    if (typeof port.addEventListener === "function") {
      port.addEventListener("message", (portEvent) => {
        if (this._retired) return;
        const validated = this._validateEnvelope(portEvent.data);
        if (this._onMessage) this._onMessage(validated);
      });
      port.addEventListener("messageerror", () => {
        this.retire("port_messageerror");
      });
      if (typeof port.start === "function") {
        port.start();
      }
    }
    return port;
  }

  postToWindow(message, transfer = []) {
    if (this._retired) {
      throw new SigningError(ErrorCode.ERR_INVALID_CHANNEL, "Cannot post on retired channel");
    }
    assertPublicChannelPayload(message);
    if (!this.expectedSourceWindow || typeof this.expectedSourceWindow.postMessage !== "function") {
      throw new SigningError(ErrorCode.ERR_INVALID_CHANNEL, "Target WindowProxy unavailable");
    }
    // Never pass "*" as targetOrigin
    this.expectedSourceWindow.postMessage(message, this.expectedOrigin, transfer);
  }

  postToPort(message) {
    if (this._retired || !this._boundPort) {
      throw new SigningError(ErrorCode.ERR_INVALID_CHANNEL, "Bound MessagePort is unavailable or retired");
    }
    assertPublicChannelPayload(message);
    this._boundPort.postMessage(message);
  }

  attachLifecycleRetirement(win = globalThis.window) {
    if (!win || typeof win.addEventListener !== "function") return;
    const retireOnNav = () => this.retire("navigation_or_unload");
    win.addEventListener("pagehide", retireOnNav, { once: true });
    win.addEventListener("unload", retireOnNav, { once: true });
  }

  _retirePortOnly() {
    if (this._boundPort) {
      try {
        if (typeof this._boundPort.close === "function") {
          this._boundPort.close();
        }
      } catch {
        // Ignore already-closed port errors
      }
      this._boundPort = null;
    }
  }

  retire(reason = "manual") {
    if (this._retired) return;
    this._retired = true;
    this._retirePortOnly();
    if (this._onRetired) {
      this._onRetired(reason);
    }
  }
}

// Opener-independent public handoff for top-level signer ceremonies (WASM-SIGN-042)
const ALLOWED_HANDOFF_REQ_KEYS = new Set([
  "version",
  "kind",
  "sessionId",
  "requestId",
  "relyingOrigin",
  "returnUrl",
  "keyId",
  "keyEpoch",
  "algorithm",
  "profile",
  "purpose",
  "inputDigestHex",
  "payloadHex",
  "digest32Hex",
  "prehashAuthorized",
  "deadlineMs",
]);

const ALLOWED_HANDOFF_RES_KEYS = new Set([
  "version",
  "kind",
  "sessionId",
  "requestId",
  "inputDigestHex",
  "ok",
  "signatureHex",
  "publicKeyHex",
  "isolation_posture",
  "cleanupReceipt",
  "errorCode",
  "errorMessage",
]);

function encodeBase64Url(str) {
  const bytes = new TextEncoder().encode(str);
  let bin = "";
  for (let i = 0; i < bytes.length; i += 1) {
    bin += String.fromCharCode(bytes[i]);
  }
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

function decodeBase64Url(b64u) {
  if (typeof b64u !== "string" || !/^[A-Za-z0-9_-]+$/.test(b64u)) {
    throw new SigningError(ErrorCode.ERR_INVALID_CHANNEL, "Malformed base64url handoff token");
  }
  const pad = b64u.length % 4 === 0 ? "" : "=".repeat(4 - (b64u.length % 4));
  const bin = atob(b64u.replace(/-/g, "+").replace(/_/g, "/") + pad);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i += 1) {
    bytes[i] = bin.charCodeAt(i);
  }
  return new TextDecoder().decode(bytes);
}

export function encodePublicHandoffRequest(req) {
  assertPublicChannelPayload(req, "handoff_request");
  const normalized = {
    version: PROTOCOL_VERSION,
    kind: "selune_public_request",
    sessionId: validateId128(req.sessionId, "sessionId"),
    requestId: validateId128(req.requestId, "requestId"),
    relyingOrigin: validateOrigin(req.relyingOrigin, "relyingOrigin"),
    returnUrl: String(req.returnUrl),
    keyId: String(req.keyId),
    keyEpoch: req.keyEpoch,
    algorithm: req.algorithm,
    profile: req.profile,
    purpose: req.purpose ?? "",
    inputDigestHex: String(req.inputDigestHex),
    payloadHex: req.payload instanceof Uint8Array ? bytesToHex(req.payload) : req.payloadHex ?? null,
    digest32Hex: req.digest32 instanceof Uint8Array ? bytesToHex(req.digest32) : req.digest32Hex ?? null,
    prehashAuthorized: Boolean(req.prehashAuthorized),
    deadlineMs: req.deadlineMs,
  };
  const parsedReturn = new URL(normalized.returnUrl);
  if (parsedReturn.origin !== normalized.relyingOrigin) {
    throw new SigningError(ErrorCode.ERR_INVALID_ORIGIN, "returnUrl origin must match relyingOrigin");
  }
  return `selune_req=${encodeBase64Url(JSON.stringify(normalized))}`;
}

export function decodePublicHandoffRequest(fragment) {
  const clean = String(fragment ?? "").replace(/^#/, "");
  const match = clean.match(/(?:^|&)selune_req=([A-Za-z0-9_-]+)/);
  if (!match) {
    throw new SigningError(ErrorCode.ERR_INVALID_CHANNEL, "Missing selune_req handoff payload");
  }
  let parsed;
  try {
    parsed = JSON.parse(decodeBase64Url(match[1]));
  } catch {
    throw new SigningError(ErrorCode.ERR_INVALID_CHANNEL, "Unparseable handoff request JSON");
  }
  assertPublicChannelPayload(parsed, "handoff_request");
  for (const key of Object.keys(parsed)) {
    if (!ALLOWED_HANDOFF_REQ_KEYS.has(key)) {
      throw new SigningError(ErrorCode.ERR_INVALID_CHANNEL, `Unexpected handoff request key: ${key}`);
    }
  }
  if (parsed.version !== PROTOCOL_VERSION || parsed.kind !== "selune_public_request") {
    throw new SigningError(ErrorCode.ERR_INVALID_CHANNEL, "Invalid handoff request version or kind");
  }
  validateId128(parsed.sessionId, "sessionId");
  validateId128(parsed.requestId, "requestId");
  validateOrigin(parsed.relyingOrigin, "relyingOrigin");
  const returnParsed = new URL(parsed.returnUrl);
  if (returnParsed.origin !== parsed.relyingOrigin) {
    throw new SigningError(ErrorCode.ERR_INVALID_ORIGIN, "Handoff returnUrl origin mismatch");
  }
  return {
    ...parsed,
    payload: parsed.payloadHex ? hexToBytes(parsed.payloadHex, "payloadHex") : undefined,
    digest32: parsed.digest32Hex ? hexToBytes(parsed.digest32Hex, "digest32Hex") : undefined,
  };
}

export function encodePublicHandoffResponse(res) {
  assertPublicChannelPayload(res, "handoff_response");
  const normalized = {
    version: PROTOCOL_VERSION,
    kind: "selune_public_response",
    sessionId: validateId128(res.sessionId, "sessionId"),
    requestId: validateId128(res.requestId, "requestId"),
    inputDigestHex: String(res.inputDigestHex),
    ok: Boolean(res.ok),
    signatureHex: res.signatureHex ?? null,
    publicKeyHex: res.publicKeyHex ?? null,
    isolation_posture: res.isolation_posture ?? null,
    cleanupReceipt: res.cleanupReceipt ?? null,
    errorCode: res.errorCode ?? null,
    errorMessage: res.errorMessage ?? null,
  };
  return `selune_res=${encodeBase64Url(JSON.stringify(normalized))}`;
}

export function decodeAndMatchPublicHandoffResponse(fragment, expectedPending) {
  if (!expectedPending || typeof expectedPending !== "object") {
    throw new SigningError(ErrorCode.ERR_INVALID_CHANNEL, "Refusing unsolicited handoff response");
  }
  const clean = String(fragment ?? "").replace(/^#/, "");
  const match = clean.match(/(?:^|&)selune_res=([A-Za-z0-9_-]+)/);
  if (!match) {
    throw new SigningError(ErrorCode.ERR_INVALID_CHANNEL, "Missing selune_res handoff payload");
  }
  let parsed;
  try {
    parsed = JSON.parse(decodeBase64Url(match[1]));
  } catch {
    throw new SigningError(ErrorCode.ERR_INVALID_CHANNEL, "Unparseable handoff response JSON");
  }
  assertPublicChannelPayload(parsed, "handoff_response");
  for (const key of Object.keys(parsed)) {
    if (!ALLOWED_HANDOFF_RES_KEYS.has(key)) {
      throw new SigningError(ErrorCode.ERR_INVALID_CHANNEL, `Unexpected handoff response key: ${key}`);
    }
  }
  if (parsed.version !== PROTOCOL_VERSION || parsed.kind !== "selune_public_response") {
    throw new SigningError(ErrorCode.ERR_INVALID_CHANNEL, "Invalid handoff response version or kind");
  }
  if (
    parsed.sessionId !== expectedPending.sessionId ||
    parsed.requestId !== expectedPending.requestId ||
    parsed.inputDigestHex !== expectedPending.inputDigestHex
  ) {
    throw new SigningError(
      ErrorCode.ERR_INVALID_CHANNEL,
      "Handoff response does not match pending sessionId / requestId / inputDigestHex"
    );
  }
  return parsed;
}

export function launchTopLevelSignerHandoff({ signerUrl, handoffRequest, windowObj = globalThis.window }) {
  const fragment = encodePublicHandoffRequest(handoffRequest);
  const fullUrl = `${signerUrl}#${fragment}`;
  const popup = typeof windowObj?.open === "function" ? windowObj.open(fullUrl, "_blank", "noopener") : null;
  if (popup) {
    return { mode: "popup_noopener", url: fullUrl, popupBlocked: false };
  }
  // Popup blocked: direct-navigation fallback (same admission & confirmation required on signer)
  return {
    mode: "direct_navigation_fallback",
    url: fullUrl,
    popupBlocked: true,
    navigate() {
      if (windowObj?.location) {
        windowObj.location.assign(fullUrl);
      }
    },
  };
}
