// Browser capability & isolation posture probes (WASM-SIGN-022, 023, 030, 039, 047, 048, 049).
// Never claims StrictTopLevelSigner or CrossOriginIsolatedFrame from headers alone
// without live document AND live worker crossOriginIsolated probes.

import {
  CustodyMode,
  ErrorCode,
  IsolationPosture,
  NON_UPGRADABLE_BOUNDARIES,
  SigningError,
} from "./types.mjs";

function readPermissionsPolicyFeature(doc, feature) {
  try {
    const policy = doc?.permissionsPolicy ?? doc?.featurePolicy ?? null;
    if (!policy || typeof policy.allowsFeature !== "function") {
      return "unknown";
    }
    return Boolean(policy.allowsFeature(feature));
  } catch {
    return "unknown";
  }
}

export function validateTopLevelPolicyHeaders(headers) {
  if (!headers || typeof headers !== "object") {
    return { ok: false, reasons: ["missing_served_headers"] };
  }
  const norm = {};
  for (const [k, v] of Object.entries(headers)) {
    norm[k.toLowerCase()] = String(v).trim();
  }
  const reasons = [];
  if (norm["cross-origin-opener-policy"] !== "same-origin") {
    reasons.push("coop_not_same_origin");
  }
  if (norm["cross-origin-embedder-policy"] !== "require-corp") {
    reasons.push("coep_not_require_corp");
  }
  if (norm["cross-origin-resource-policy"] !== "same-origin") {
    reasons.push("corp_not_same_origin");
  }
  if (norm["origin-agent-cluster"] !== "?1") {
    reasons.push("oac_not_requested");
  }
  const csp = norm["content-security-policy"] ?? "";
  for (const requiredDirective of [
    "default-src 'self'",
    "script-src 'self' 'wasm-unsafe-eval'",
    "worker-src 'self'",
    "connect-src 'none'",
    "object-src 'none'",
    "base-uri 'none'",
    "frame-ancestors 'none'",
  ]) {
    if (!csp.includes(requiredDirective)) {
      reasons.push(`csp_missing:${requiredDirective}`);
    }
  }
  return { ok: reasons.length === 0, reasons, observed: norm };
}

export function validateFramePolicyHeaders(headers, expectedAncestors = []) {
  if (!headers || typeof headers !== "object") {
    return { ok: false, reasons: ["missing_served_headers"] };
  }
  const norm = {};
  for (const [k, v] of Object.entries(headers)) {
    norm[k.toLowerCase()] = String(v).trim();
  }
  const reasons = [];
  if (norm["cross-origin-embedder-policy"] !== "require-corp") {
    reasons.push("coep_not_require_corp");
  }
  if (norm["cross-origin-resource-policy"] !== "cross-origin") {
    reasons.push("corp_not_cross_origin");
  }
  if (norm["origin-agent-cluster"] !== "?1") {
    reasons.push("oac_not_requested");
  }
  const csp = norm["content-security-policy"] ?? "";
  for (const requiredDirective of [
    "default-src 'self'",
    "script-src 'self' 'wasm-unsafe-eval'",
    "worker-src 'self'",
    "connect-src 'none'",
    "object-src 'none'",
    "base-uri 'none'",
  ]) {
    if (!csp.includes(requiredDirective)) {
      reasons.push(`csp_missing:${requiredDirective}`);
    }
  }
  const faMatch = csp.match(/frame-ancestors\s+([^;]+)/i);
  if (!faMatch) {
    reasons.push("csp_missing:frame-ancestors");
  } else {
    const val = faMatch[1].trim();
    if (val.includes("*")) {
      reasons.push("frame_ancestors_wildcard_forbidden");
    }
    for (const origin of expectedAncestors) {
      if (!val.split(/\s+/).includes(origin)) {
        reasons.push(`frame_ancestors_missing:${origin}`);
      }
    }
  }
  return { ok: reasons.length === 0, reasons, observed: norm };
}

export async function probeIsolationPosture(options = {}) {
  const g = options.globalObj ?? globalThis;
  const doc = options.documentObj ?? (typeof g.document !== "undefined" ? g.document : null);
  const nav = options.navigatorObj ?? (typeof g.navigator !== "undefined" ? g.navigator : null);
  const loc = options.locationObj ?? (typeof g.location !== "undefined" ? g.location : null);

  const origin = options.origin ?? loc?.origin ?? null;
  const route = options.route ?? loc?.pathname ?? "unknown";
  const isSecureContext = options.isSecureContext ?? Boolean(g.isSecureContext);
  const documentCrossOriginIsolated =
    options.documentCrossOriginIsolated ?? Boolean(g.crossOriginIsolated);
  const originAgentCluster =
    options.originAgentCluster ?? (typeof g.originAgentCluster === "boolean" ? g.originAgentCluster : null);

  let isTopLevel = options.isTopLevel;
  if (typeof isTopLevel !== "boolean") {
    try {
      isTopLevel = typeof g.window !== "undefined" ? g.window.top === g.window.self : true;
    } catch {
      isTopLevel = false;
    }
  }

  let openerSevered = options.openerSevered;
  if (typeof openerSevered !== "boolean") {
    try {
      openerSevered = typeof g.window !== "undefined" ? g.window.opener === null : true;
    } catch {
      openerSevered = true;
    }
  }

  // Worker probe MUST be live (never inferred from headers or document alone)
  let workerProbe = options.workerProbe ?? null;
  if (!workerProbe && typeof options.runWorkerProbe === "function") {
    try {
      workerProbe = await options.runWorkerProbe();
    } catch (err) {
      workerProbe = {
        available: false,
        crossOriginIsolated: false,
        isSecureContext: false,
        opfsSyncAccessHandle: false,
        webLocks: false,
        webCryptoP256: false,
        error: String(err?.message ?? err),
      };
    }
  }

  const workerAvailable = Boolean(workerProbe?.available);
  const workerCrossOriginIsolated = Boolean(workerProbe?.crossOriginIsolated);
  const workerSecureContext = Boolean(workerProbe?.isSecureContext);

  let storagePersisted = null;
  if (typeof options.storagePersisted === "boolean") {
    storagePersisted = options.storagePersisted;
  } else if (nav?.storage && typeof nav.storage.persisted === "function") {
    try {
      storagePersisted = Boolean(await nav.storage.persisted());
    } catch {
      storagePersisted = false;
    }
  }

  const webLocksAvailable =
    options.webLocksAvailable ?? Boolean(workerProbe?.webLocks ?? (nav && typeof nav.locks?.request === "function"));
  const opfsAvailable =
    options.opfsAvailable ?? Boolean(nav?.storage && typeof nav.storage.getDirectory === "function");
  const opfsSyncAccessHandle =
    options.opfsSyncAccessHandle ?? Boolean(workerProbe?.opfsSyncAccessHandle);

  let webCryptoP256 = options.webCryptoP256;
  if (typeof webCryptoP256 !== "boolean") {
    webCryptoP256 = Boolean(
      workerProbe?.webCryptoP256 ?? (g.crypto?.subtle && typeof g.crypto.subtle.generateKey === "function")
    );
  }

  const webAuthnAvailable =
    options.webAuthnAvailable ??
    Boolean(nav?.credentials && typeof nav.credentials.get === "function" && typeof g.PublicKeyCredential !== "undefined");

  let webAuthnPrfSupported = options.webAuthnPrfSupported ?? null;
  if (webAuthnPrfSupported === null && webAuthnAvailable && typeof g.PublicKeyCredential?.getClientCapabilities === "function") {
    try {
      const caps = await g.PublicKeyCredential.getClientCapabilities();
      if (caps && typeof caps === "object" && "extension:prf" in caps) {
        webAuthnPrfSupported = Boolean(caps["extension:prf"]);
      }
    } catch {
      webAuthnPrfSupported = null;
    }
  }

  const permissionsPolicy = {
    crossOriginIsolated:
      options.permissionsPolicy?.crossOriginIsolated ?? readPermissionsPolicyFeature(doc, "cross-origin-isolated"),
    publickeyCredentialsGet:
      options.permissionsPolicy?.publickeyCredentialsGet ?? readPermissionsPolicyFeature(doc, "publickey-credentials-get"),
    publickeyCredentialsCreate:
      options.permissionsPolicy?.publickeyCredentialsCreate ??
      readPermissionsPolicyFeature(doc, "publickey-credentials-create"),
  };

  const servedPolicyCheck =
    options.servedHeaders == null
      ? { inspected: false, ok: null, reasons: [] }
      : isTopLevel
        ? { inspected: true, ...validateTopLevelPolicyHeaders(options.servedHeaders) }
        : { inspected: true, ...validateFramePolicyHeaders(options.servedHeaders, options.expectedAncestors ?? []) };

  const hasWebAssembly = typeof g.WebAssembly === "object" && typeof g.WebAssembly.Memory === "function";
  const hasCorePrimitives = isSecureContext && hasWebAssembly && webCryptoP256;

  // Strict admission rule: NEVER claim isolated posture from headers alone.
  // Both live document AND live worker crossOriginIsolated must be true.
  let isolation_posture = IsolationPosture.Unavailable;
  const downgradeReasons = [];

  if (!isSecureContext) {
    downgradeReasons.push("not_secure_context");
  }
  if (!hasWebAssembly) {
    downgradeReasons.push("webassembly_unavailable");
  }
  if (!webCryptoP256) {
    downgradeReasons.push("webcrypto_p256_unavailable");
  }

  if (!hasCorePrimitives) {
    isolation_posture = IsolationPosture.Unavailable;
  } else if (options.forceStaticClient === true) {
    downgradeReasons.push("static_public_client_route");
    isolation_posture = IsolationPosture.StaticPublicClient;
  } else if (isTopLevel) {
    if (!documentCrossOriginIsolated) downgradeReasons.push("document_not_cross_origin_isolated");
    if (!workerAvailable) downgradeReasons.push("worker_probe_unavailable");
    if (!workerCrossOriginIsolated) downgradeReasons.push("worker_not_cross_origin_isolated");
    if (!workerSecureContext) downgradeReasons.push("worker_not_secure_context");
    if (servedPolicyCheck.inspected && !servedPolicyCheck.ok) {
      downgradeReasons.push(...servedPolicyCheck.reasons);
    }

    if (
      documentCrossOriginIsolated &&
      workerAvailable &&
      workerCrossOriginIsolated &&
      workerSecureContext &&
      (!servedPolicyCheck.inspected || servedPolicyCheck.ok)
    ) {
      isolation_posture = IsolationPosture.StrictTopLevelSigner;
    } else {
      isolation_posture = IsolationPosture.StaticPublicClient;
    }
  } else {
    if (!documentCrossOriginIsolated) downgradeReasons.push("frame_document_not_cross_origin_isolated");
    if (!workerAvailable) downgradeReasons.push("frame_worker_probe_unavailable");
    if (!workerCrossOriginIsolated) downgradeReasons.push("frame_worker_not_cross_origin_isolated");
    if (!workerSecureContext) downgradeReasons.push("frame_worker_not_secure_context");
    if (permissionsPolicy.crossOriginIsolated === false) {
      downgradeReasons.push("permissions_policy_cross_origin_isolated_denied");
    }
    if (servedPolicyCheck.inspected && !servedPolicyCheck.ok) {
      downgradeReasons.push(...servedPolicyCheck.reasons);
    }

    if (
      documentCrossOriginIsolated &&
      workerAvailable &&
      workerCrossOriginIsolated &&
      workerSecureContext &&
      permissionsPolicy.crossOriginIsolated !== false &&
      (!servedPolicyCheck.inspected || servedPolicyCheck.ok)
    ) {
      isolation_posture = IsolationPosture.CrossOriginIsolatedFrame;
    } else {
      isolation_posture = IsolationPosture.StaticPublicClient;
    }
  }

  const persistentCustodyReady = Boolean(
    isSecureContext && opfsAvailable && opfsSyncAccessHandle && webLocksAvailable && webCryptoP256
  );

  return Object.freeze({
    isolation_posture,
    origin,
    route,
    isTopLevel,
    openerSevered,
    isSecureContext,
    documentCrossOriginIsolated,
    workerCrossOriginIsolated,
    workerProbeVerified: workerAvailable,
    originAgentCluster,
    permissionsPolicy: Object.freeze(permissionsPolicy),
    servedPolicyCheck: Object.freeze(servedPolicyCheck),
    storage: Object.freeze({
      opfsAvailable,
      opfsSyncAccessHandle,
      webLocksAvailable,
      persisted: storagePersisted,
      persistenceClass: storagePersisted === true ? "granted_persistent" : "best_effort",
      persistentCustodyReady,
      supportedCustodyModes: Object.freeze(
        persistentCustodyReady
          ? [CustodyMode.PersistentOpfs, CustodyMode.EphemeralSessionMode]
          : [CustodyMode.EphemeralSessionMode]
      ),
    }),
    unlock: Object.freeze({
      webCryptoP256,
      webAuthnAvailable,
      webAuthnPrfSupported,
      passphraseRecoveryRequiresExplicitOptIn: true,
    }),
    downgradeReasons: Object.freeze(downgradeReasons),
    nonUpgradableEvidence: NON_UPGRADABLE_BOUNDARIES,
  });
}

export function assertIsolatedSigningAdmitted(posture, options = {}) {
  const allowFramedPublicOnly = Boolean(options.allowFramedPublicOnly);
  const custodyMode = options.custodyMode ?? CustodyMode.PersistentOpfs;

  if (!posture || typeof posture !== "object") {
    throw new SigningError(ErrorCode.ERR_POSTURE_UNAVAILABLE, "Missing observed isolation posture");
  }
  if (!posture.isSecureContext) {
    throw new SigningError(ErrorCode.ERR_INSECURE_CONTEXT, "Signing requires a secure context", {
      posture: posture.isolation_posture,
    });
  }
  if (!posture.documentCrossOriginIsolated || !posture.workerCrossOriginIsolated || !posture.workerProbeVerified) {
    throw new SigningError(
      ErrorCode.ERR_POSTURE_UNAVAILABLE,
      `Refusing isolated signing under posture ${posture.isolation_posture}: live document and worker crossOriginIsolated probes are required`,
      {
        posture: posture.isolation_posture,
        details: { downgradeReasons: posture.downgradeReasons },
      }
    );
  }
  if (posture.isolation_posture === IsolationPosture.StaticPublicClient || posture.isolation_posture === IsolationPosture.Unavailable) {
    throw new SigningError(
      ErrorCode.ERR_POSTURE_UNAVAILABLE,
      `Isolated signing refused under ${posture.isolation_posture}`,
      {
        posture: posture.isolation_posture,
        details: { downgradeReasons: posture.downgradeReasons },
      }
    );
  }
  if (!allowFramedPublicOnly && posture.isolation_posture !== IsolationPosture.StrictTopLevelSigner) {
    throw new SigningError(
      ErrorCode.ERR_POSTURE_UNAVAILABLE,
      `Approval and signing require StrictTopLevelSigner, got ${posture.isolation_posture}`,
      { posture: posture.isolation_posture }
    );
  }
  if (custodyMode === CustodyMode.PersistentOpfs && !posture.storage?.persistentCustodyReady) {
    throw new SigningError(
      ErrorCode.ERR_STORAGE_FAILURE,
      "PersistentOpfs custody requested but OPFS SyncAccessHandle / Web Locks are unavailable; refusing silent downgrade to EphemeralSessionMode",
      { posture: posture.isolation_posture }
    );
  }
  return true;
}
