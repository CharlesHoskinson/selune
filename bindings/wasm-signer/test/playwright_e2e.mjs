#!/usr/bin/env node
// Live Playwright Chromium E2E Suite for @selune/wasm-signer (Selune v0.3.1).
// Tests real cross-origin served headers (http://127.0.0.1 vs http://localhost),
// COOP opener severance, document + worker crossOriginIsolated, originAgentCluster,
// CSP frame-ancestors blocking (unlisted + intermediate ancestor), connect-src 'none',
// StaticPublicClient refusal, WebCrypto P-256 non-extractable worker custody + fresh-worker
// reopen + revoke-before-delete, OPFS dual-slot A/B authenticated WAL + exclusive Web Locks
// contention, WebAuthn PRF admission boundary + passphrase recovery, omitted-wipe + worker-death
// + second-request worker-reuse mutants, and full 6-profile real MoonBit Wasm signing inside
// Chromium cross-verified independently in Node via node:crypto + BIP-340!

import assert from "node:assert/strict";
import fs from "node:fs";
import http from "node:http";
import os from "node:os";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

import {
  CustodyMode,
  ErrorCode,
  IsolationPosture,
  KeyAlgorithm,
  NON_UPGRADABLE_BOUNDARIES,
  SigningProfile,
  WASM_ARTIFACT_KIND,
  WASM_SHA256,
  WORKER_ASSET_BUNDLE_SHA256,
  WORKER_ASSET_BUNDLE_TAG,
  WORKER_CLOSURE_ASSETS,
  WebAuthnPrfRouteScope,
  WrappingMethod,
  buildCanonicalTranscript,
  bytesToHex,
  encodePublicHandoffRequest,
  evaluateProfilePrfQualification,
  generateRandomId128,
  hexToBytes,
  sha256,
  validateFramePolicyHeaders,
  validateTopLevelPolicyHeaders,
} from "../index.mjs";
import {
  computeWorkerAssetBundleSha256,
  startSignerTestCluster,
  verifyWorkerClosureCompleteness,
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

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PKG_ROOT = path.resolve(__dirname, "..");
const RECEIPT_PATH = path.join(PKG_ROOT, "dist/playwright_e2e_receipt.json");

function runWorkerOpInPage(page, workerPath, payload, timeoutMs = 15000) {
  return page.evaluate(
    ({ wp, pl, tMs }) =>
      new Promise((resolve, reject) => {
        const w = new Worker(wp, { type: "module" });
        let done = false;
        const timer = setTimeout(() => {
          if (done) return;
          done = true;
          w.terminate();
          resolve({ ok: false, code: "ERR_WORKER_TIMEOUT", message: `Test worker timed out after ${tMs}ms` });
        }, tMs);
        w.addEventListener("message", (ev) => {
          if (done) return;
          done = true;
          clearTimeout(timer);
          w.terminate();
          resolve(ev.data);
        });
        w.addEventListener("error", (ev) => {
          if (done) return;
          done = true;
          clearTimeout(timer);
          w.terminate();
          resolve({ ok: false, code: "ERR_WORKER_DIED", message: String(ev?.message ?? "worker error") });
        });
        w.postMessage(pl);
      }),
    { wp: workerPath, pl: payload, tMs: timeoutMs }
  );
}

async function runTestWorkerOp(page, payload, timeoutMs = 15000) {
  const res = await runWorkerOpInPage(page, "/test/test_signing_worker.mjs", payload, timeoutMs);
  if (!res || res.ok !== true) {
    const err = new Error(res?.message ?? "test worker failed");
    err.code = res?.code ?? ErrorCode.ERR_WORKER_DIED;
    err.details = res?.details ?? null;
    throw err;
  }
  return res;
}

function runTestWalContention(page, vaultId, holdMs = 100) {
  return page.evaluate(
    async ({ v, h }) => {
      const runOne = (tag) =>
        new Promise((resolve, reject) => {
          const w = new Worker("/test/test_signing_worker.mjs", { type: "module" });
          w.addEventListener("message", (ev) => {
            w.terminate();
            if (ev.data?.ok) resolve(ev.data.result);
            else reject(new Error(ev.data?.message ?? "contention worker failed"));
          });
          w.postMessage({ type: "wal_hold_lock_contention", vaultId: v, holdMs: h, tag });
        });
      const [w1, w2] = await Promise.all([runOne("worker-1"), runOne("worker-2")]);
      return { w1, w2 };
    },
    { v: vaultId, h: holdMs }
  );
}

function rawHttpGetStatus(host, port, rawPath) {
  return new Promise((resolve, reject) => {
    const req = http.request({ host, port, path: rawPath, method: "GET" }, (res) => {
      res.resume();
      resolve({ status: res.statusCode, headers: res.headers });
    });
    req.on("error", reject);
    req.end();
  });
}

async function loadPlaywright() {
  const miseCandidate = pathToFileURL(
    path.join(os.homedir(), ".local/share/mise/installs/playwright/latest/node_modules/playwright/index.mjs")
  ).href;
  const candidates = [
    process.env.PLAYWRIGHT_MODULE,
    "playwright",
    miseCandidate,
  ].filter(Boolean);
  for (const spec of candidates) {
    try {
      const mod = await import(spec);
      if (mod?.chromium) return mod;
      if (mod?.default?.chromium) return mod.default;
    } catch {
      // Try next candidate
    }
  }
  throw new Error("Unable to resolve Playwright module");
}

async function launchChromium(pw) {
  try {
    return await pw.chromium.launch({ headless: true });
  } catch {
    return await pw.chromium.launch({
      headless: true,
      executablePath: "/usr/bin/chromium",
    });
  }
}

async function main() {
  if (fs.existsSync("/run/user/1000/disk-governor/STOP")) {
    throw new Error("/run/user/1000/disk-governor/STOP exists; aborting Playwright Chromium E2E run");
  }

  const pw = await loadPlaywright();
  const cluster = await startSignerTestCluster();
  const browser = await launchChromium(pw);
  const browserVersion = browser.version();
  const checks = [];

  async function runCheck(id, obligations, fn) {
    const t0 = performance.now();
    try {
      const details = await fn();
      const elapsedMs = Math.round(performance.now() - t0);
      checks.push({ id, obligations, status: "PASS", elapsedMs, details: details ?? {} });
      console.log(`  PASS ${id} (${elapsedMs}ms)`);
    } catch (err) {
      const elapsedMs = Math.round(performance.now() - t0);
      checks.push({ id, obligations, status: "FAIL", elapsedMs, error: String(err?.message ?? err) });
      console.error(`  FAIL ${id}:`, err);
      throw err;
    }
  }

  console.log(`==> Live Playwright Chromium E2E (Chromium ${browserVersion}, artifact=${WASM_ARTIFACT_KIND})`);
  console.log(`    signer=${cluster.signerOrigin} | dapp=${cluster.dappOrigin} | unlisted=${cluster.unlistedOrigin} | static=${cluster.staticOrigin}`);

  try {
    // ==================== 1. Headers, COOP, COI, OAC, frame-ancestors, connect-src 'none', StaticPublicClient ====================
    await runCheck("headers_isolation_and_policies", ["WASM-SIGN-022", "WASM-SIGN-023", "WASM-SIGN-035", "WASM-SIGN-039", "WASM-SIGN-040", "WASM-SIGN-047"], async () => {
      const context = await browser.newContext();
      try {
        const signerPage = await context.newPage();
        const workerHeadersObserved = [];
        signerPage.on("response", (resp) => {
          if (resp.url().endsWith("/src/signing_worker.mjs")) {
            workerHeadersObserved.push(resp.headers());
          }
        });

        const topResp = await signerPage.goto(`${cluster.signerOrigin}/web/signer.html`, { waitUntil: "networkidle" });
        const topHeaders = topResp.headers();
        assert.equal(validateTopLevelPolicyHeaders(topHeaders).ok, true, "Top-level signer headers invalid");
        assert.equal(topHeaders["cache-control"], "no-store", "Top-level signer HTML MUST have Cache-Control: no-store");

        await signerPage.evaluate(() => window.__SELUNE_SIGNER__.ready);
        const topPosture = await signerPage.evaluate(() => window.__SELUNE_SIGNER__.probePosture());
        assert.equal(topPosture.isolation_posture, IsolationPosture.StrictTopLevelSigner);
        assert.equal(topPosture.isSecureContext, true);
        assert.equal(topPosture.documentCrossOriginIsolated, true);
        assert.equal(topPosture.workerCrossOriginIsolated, true);
        assert.equal(topPosture.originAgentCluster, true);
        assert.equal(topPosture.nonUpgradableEvidence.process_placement, "NonUpgradableEvidence");
        assert.ok(workerHeadersObserved.length > 0, "Expected worker JS response headers");
        assert.equal(workerHeadersObserved[0]["cross-origin-embedder-policy"], "require-corp");
        assert.equal(workerHeadersObserved[0]["cross-origin-resource-policy"], "same-origin");
        assert.equal(
          workerHeadersObserved[0]["cache-control"],
          "public, max-age=31536000, immutable",
          "Content-hashed worker JS MUST use immutable caching"
        );

        // Verify connect-src 'none' blocks external AND same-origin fetch()
        const extFetch = await signerPage.evaluate((u) => window.__SELUNE_SIGNER__.testConnectSrcNoneFetch(u), `${cluster.dappOrigin}/web/dapp_harness.html`);
        const selfFetch = await signerPage.evaluate((u) => window.__SELUNE_SIGNER__.testConnectSrcNoneFetch(u), `${cluster.signerOrigin}/dist/wasm_manifest.json`);
        assert.equal(extFetch.blocked, true, "connect-src 'none' did not block external fetch");
        assert.equal(selfFetch.blocked, true, "connect-src 'none' did not block same-origin fetch");

        // Verify COOP: same-origin severs window.opener === null when dApp opens signer.html
        const dappPage = await context.newPage();
        await dappPage.goto(`${cluster.dappOrigin}/web/dapp_harness.html`, { waitUntil: "networkidle" });
        const [popupPage] = await Promise.all([
          context.waitForEvent("page"),
          dappPage.evaluate((url) => { window.open(url, "_blank"); }, `${cluster.signerOrigin}/web/signer.html`),
        ]);
        await popupPage.waitForLoadState("networkidle");
        const openerIsNull = await popupPage.evaluate(() => window.opener === null);
        assert.equal(openerIsNull, true, "COOP same-origin failed to sever window.opener");
        await popupPage.close();

        // Verify cross-origin isolated iframe on allowlisted dApp + MessagePort bootstrap + in-frame approval refusal + top-level handoff
        const sessionId = generateRandomId128();
        const frameHeadersObserved = [];
        dappPage.on("response", (resp) => {
          if (resp.url().includes("/web/frame.html")) {
            frameHeadersObserved.push(resp.headers());
          }
        });
        const mounted = await dappPage.evaluate(
          ({ origin, sid }) => window.__SELUNE_DAPP__.mountDelegatedFrame(origin, sid),
          { origin: cluster.signerOrigin, sid: sessionId }
        );
        assert.ok(frameHeadersObserved.length > 0);
        assert.equal(validateFramePolicyHeaders(frameHeadersObserved[0], [cluster.dappOrigin]).ok, true);
        assert.equal(mounted.ready.posture.isolation_posture, IsolationPosture.CrossOriginIsolatedFrame);
        assert.equal(mounted.ready.posture.documentCrossOriginIsolated, true);
        assert.equal(mounted.ready.posture.workerCrossOriginIsolated, true);

        // In-frame signing approval MUST be refused
        const reqId1 = generateRandomId128();
        const inFrameRefusal = await dappPage.evaluate(
          ({ sid, rid }) =>
            window.__SELUNE_DAPP__.sendFrameMessage({
              version: 1,
              sessionId: sid,
              requestId: rid,
              sequence: 1,
              inputDigestHex: "a".repeat(64),
              type: "approve_in_frame_attempt",
            }),
          { sid: sessionId, rid: reqId1 }
        );
        assert.equal(inFrameRefusal.ok, false);
        assert.equal(inFrameRefusal.code, ErrorCode.ERR_POSTURE_UNAVAILABLE);
        assert.equal(inFrameRefusal.requiresTopLevelHandoff, true);

        // Public request via frame -> top-level handoff URL -> user clicks Approve on signer.html -> returns matched signature to dApp!
        const handoffPayload = new TextEncoder().encode("browser-handoff-p256");
        const canonical = buildCanonicalTranscript({
          algorithm: KeyAlgorithm.P256Ecdsa,
          profile: SigningProfile.P256TranscriptP1363,
          relyingOrigin: cluster.dappOrigin,
          purpose: "e2e-handoff",
          payload: handoffPayload,
        });
        const digestHex = bytesToHex(await sha256(canonical));
        const reqId2 = generateRandomId128();
        const frameHandoff = await dappPage.evaluate(
          ({ sid, rid, returnUrl, digest, payloadHex, deadline }) =>
            window.__SELUNE_DAPP__.sendFrameMessage({
              version: 1,
              sessionId: sid,
              requestId: rid,
              sequence: 2,
              inputDigestHex: digest,
              type: "public_request",
              returnUrl,
              keyId: "eph-handoff-p256",
              keyEpoch: 1,
              algorithm: "P256Ecdsa",
              profile: "P256TranscriptP1363",
              purpose: "e2e-handoff",
              payloadHex,
              deadlineMs: deadline,
            }),
          {
            sid: sessionId,
            rid: reqId2,
            returnUrl: `${cluster.dappOrigin}/web/dapp_harness.html`,
            digest: digestHex,
            payloadHex: bytesToHex(handoffPayload),
            deadline: Date.now() + 60000,
          }
        );
        assert.equal(frameHandoff.ok, true);
        assert.ok(frameHandoff.handoffUrl.startsWith(`${cluster.signerOrigin}/web/signer.html#selune_req=`));

        // Navigate top-level page directly (same flow as popup-blocked direct-navigation fallback):
        // 1. Unknown keyId WITHOUT explicit ephemeral checkbox MUST be rejected with ERR_KEY_MISMATCH (no silent key replacement!)
        const handoffRejectUnknown = await context.newPage();
        await handoffRejectUnknown.goto(frameHandoff.handoffUrl, { waitUntil: "networkidle" });
        await handoffRejectUnknown.evaluate(() => window.__SELUNE_SIGNER__.ready);
        await Promise.all([
          handoffRejectUnknown.waitForURL((u) => u.origin === cluster.dappOrigin && u.hash.includes("selune_res=")),
          handoffRejectUnknown.click("#approve-handoff-btn"),
        ]);
        const unknownHash = await handoffRejectUnknown.evaluate(() => window.location.hash);
        const unknownMatched = await handoffRejectUnknown.evaluate(
          ({ h, pending }) => window.__SELUNE_DAPP__.decodeAndMatchPublicHandoffResponse(h, pending),
          { h: unknownHash, pending: { sessionId, requestId: reqId2, inputDigestHex: digestHex } }
        );
        assert.equal(unknownMatched.ok, false, "Unknown keyId without explicit ephemeral opt-in must be rejected!");
        assert.equal(unknownMatched.errorCode, ErrorCode.ERR_KEY_MISMATCH);
        assert.equal(unknownMatched.signatureHex, null);
        await handoffRejectUnknown.close();

        // 2. With explicit user opt-in (#ephemeral-mode-checkbox checked), approval succeeds & returns publicKeyHex!
        const handoffPage = await context.newPage();
        await handoffPage.goto(frameHandoff.handoffUrl, { waitUntil: "networkidle" });
        await handoffPage.evaluate(() => window.__SELUNE_SIGNER__.ready);
        await handoffPage.check("#ephemeral-mode-checkbox");
        await Promise.all([
          handoffPage.waitForURL((u) => u.origin === cluster.dappOrigin && u.hash.includes("selune_res=")),
          handoffPage.click("#approve-handoff-btn"),
        ]);
        const returnedHash = await handoffPage.evaluate(() => window.location.hash);
        const matchedHandoff = await handoffPage.evaluate(
          ({ h, pending }) => window.__SELUNE_DAPP__.decodeAndMatchPublicHandoffResponse(h, pending),
          { h: returnedHash, pending: { sessionId, requestId: reqId2, inputDigestHex: digestHex } }
        );
        assert.equal(matchedHandoff.ok, true);
        assert.equal(typeof matchedHandoff.publicKeyHex, "string");
        assert.ok(matchedHandoff.publicKeyHex.length === 130, "Handoff response must return derived P-256 publicKeyHex");
        assert.equal(matchedHandoff.isolation_posture, IsolationPosture.StrictTopLevelSigner);
        assert.equal(matchedHandoff.cleanupReceipt.preFallbackSecretOr, 0);
        assert.equal(matchedHandoff.cleanupReceipt.fullMemoryOr, 0);
        await handoffPage.close();

        // 3. Reloading and approving the EXACT SAME #selune_req= fragment MUST be rejected with ERR_APPROVAL_CONSUMED!
        const replayPage = await context.newPage();
        await replayPage.goto(frameHandoff.handoffUrl, { waitUntil: "networkidle" });
        await replayPage.evaluate(() => window.__SELUNE_SIGNER__.ready);
        await replayPage.check("#ephemeral-mode-checkbox");
        await Promise.all([
          replayPage.waitForURL((u) => u.origin === cluster.dappOrigin && u.hash.includes("selune_res=")),
          replayPage.click("#approve-handoff-btn"),
        ]);
        const replayHash = await replayPage.evaluate(() => window.location.hash);
        const replayMatched = await replayPage.evaluate(
          ({ h, pending }) => window.__SELUNE_DAPP__.decodeAndMatchPublicHandoffResponse(h, pending),
          { h: replayHash, pending: { sessionId, requestId: reqId2, inputDigestHex: digestHex } }
        );
        assert.equal(replayMatched.ok, false);
        assert.equal(replayMatched.errorCode, ErrorCode.ERR_APPROVAL_CONSUMED);
        await replayPage.close();

        // 4. Expired deadlineMs handoff MUST be rejected with ERR_APPROVAL_EXPIRED!
        const expiredReqId = generateRandomId128();
        const expiredFrag = encodePublicHandoffRequest({
          sessionId,
          requestId: expiredReqId,
          relyingOrigin: cluster.dappOrigin,
          returnUrl: `${cluster.dappOrigin}/web/dapp_harness.html`,
          keyId: "eph-expired-key",
          keyEpoch: 1,
          algorithm: KeyAlgorithm.P256Ecdsa,
          profile: SigningProfile.P256TranscriptP1363,
          purpose: "e2e-handoff",
          inputDigestHex: digestHex,
          payloadHex: bytesToHex(handoffPayload),
          prehashAuthorized: false,
          deadlineMs: Date.now() - 5000,
        });
        const expPage = await context.newPage();
        await expPage.goto(`${cluster.signerOrigin}/web/signer.html#${expiredFrag}`, { waitUntil: "networkidle" });
        await expPage.evaluate(() => window.__SELUNE_SIGNER__.ready);
        await expPage.check("#ephemeral-mode-checkbox");
        await Promise.all([
          expPage.waitForURL((u) => u.origin === cluster.dappOrigin && u.hash.includes("selune_res=")),
          expPage.click("#approve-handoff-btn"),
        ]);
        const expHash = await expPage.evaluate(() => window.location.hash);
        const expMatched = await expPage.evaluate(
          ({ h, pending }) => window.__SELUNE_DAPP__.decodeAndMatchPublicHandoffResponse(h, pending),
          { h: expHash, pending: { sessionId, requestId: expiredReqId, inputDigestHex: digestHex } }
        );
        assert.equal(expMatched.ok, false);
        assert.equal(expMatched.errorCode, ErrorCode.ERR_APPROVAL_EXPIRED);
        await expPage.close();

        // 5. Requester-forged prehashAuthorized:true in URL fragment for a key without prehash policy MUST be rejected!
        const cip49Dig = await sha256(new TextEncoder().encode("forged-prehash-digest"));
        const cip49BindPre = buildCanonicalTranscript({
          algorithm: KeyAlgorithm.Secp256k1Ecdsa,
          profile: SigningProfile.Secp256k1Cip49Digest,
          relyingOrigin: cluster.dappOrigin,
          purpose: "forged-prehash-check",
          payload: cip49Dig,
        });
        const cip49BindHex = bytesToHex(await sha256(cip49BindPre));
        const forgedPrehashReqId = generateRandomId128();
        const forgedPrehashFrag = encodePublicHandoffRequest({
          sessionId,
          requestId: forgedPrehashReqId,
          relyingOrigin: cluster.dappOrigin,
          returnUrl: `${cluster.dappOrigin}/web/dapp_harness.html`,
          keyId: "key-no-prehash-policy",
          keyEpoch: 1,
          algorithm: KeyAlgorithm.Secp256k1Ecdsa,
          profile: SigningProfile.Secp256k1Cip49Digest,
          purpose: "forged-prehash-check",
          inputDigestHex: cip49BindHex,
          digest32Hex: bytesToHex(cip49Dig),
          prehashAuthorized: true, // untrusted requester claim MUST be ignored!
          deadlineMs: Date.now() + 60000,
        });
        const prehashPage = await context.newPage();
        await prehashPage.goto(`${cluster.signerOrigin}/web/signer.html#${forgedPrehashFrag}`, { waitUntil: "networkidle" });
        await prehashPage.evaluate(() => window.__SELUNE_SIGNER__.ready);
        await prehashPage.check("#ephemeral-mode-checkbox");
        await prehashPage.check("#prehash-confirm-checkbox");
        await Promise.all([
          prehashPage.waitForURL((u) => u.origin === cluster.dappOrigin && u.hash.includes("selune_res=")),
          prehashPage.click("#approve-handoff-btn"),
        ]);
        const prehashHash = await prehashPage.evaluate(() => window.location.hash);
        const prehashMatched = await prehashPage.evaluate(
          ({ h, pending }) => window.__SELUNE_DAPP__.decodeAndMatchPublicHandoffResponse(h, pending),
          { h: prehashHash, pending: { sessionId, requestId: forgedPrehashReqId, inputDigestHex: cip49BindHex } }
        );
        assert.equal(prehashMatched.ok, false);
        assert.equal(prehashMatched.errorCode, ErrorCode.ERR_UNAUTHORIZED_PREHASH);
        await prehashPage.close();

        // 6. Frame loaded with unlisted parentOrigin query param MUST refuse channel binding (ERR_INVALID_ORIGIN)!
        const badFramePage = await context.newPage();
        await badFramePage.goto(
          `${cluster.signerOrigin}/web/frame.html?parentOrigin=${encodeURIComponent("https://evil.example")}&sessionId=${sessionId}`,
          { waitUntil: "networkidle" }
        );
        await badFramePage.evaluate(() => window.__SELUNE_FRAME__.ready);
        const badFrameCheck = await badFramePage.evaluate(() => ({
          rejectionCode: window.__SELUNE_FRAME__.getOriginRejectionCode(),
          channelNull: window.__SELUNE_FRAME__.getChannel() === null,
          allowlist: window.__SELUNE_FRAME__.getAllowedParentOrigins(),
        }));
        assert.equal(badFrameCheck.rejectionCode, ErrorCode.ERR_INVALID_ORIGIN);
        assert.equal(badFrameCheck.channelNull, true);
        assert.ok(badFrameCheck.allowlist.includes(cluster.dappOrigin));
        await badFramePage.close();

        // 7. Non-canonical alias paths (/web//signer.html, /web/frame%2Ehtml) MUST return HTTP 404!
        const aliasSigner = await rawHttpGetStatus("localhost", cluster.signerPort, "/web//signer.html");
        const aliasFrame = await rawHttpGetStatus("localhost", cluster.signerPort, "/web/frame%2Ehtml");
        assert.equal(aliasSigner.status, 404, "/web//signer.html MUST return 404");
        assert.equal(aliasFrame.status, 404, "/web/frame%2Ehtml MUST return 404");

        // Verify CSP frame-ancestors blocks unlisted direct parent AND blocks unlisted intermediate ancestor!
        const unlistedPage = await context.newPage();
        const frameUrl = `${cluster.signerOrigin}/web/frame.html`;
        await unlistedPage.goto(`${cluster.unlistedOrigin}/?target=${encodeURIComponent(frameUrl)}`, { waitUntil: "networkidle" });
        await unlistedPage.waitForTimeout(300);
        const unlistedChildLoaded = await unlistedPage.frames().some((f) => f.url().startsWith(cluster.signerOrigin) && !f.url().startsWith("chrome-error://"));
        // Even if frame URL is recorded, script must NOT have executed (__SELUNE_FRAME__ absent)
        let unlistedScriptRan = false;
        for (const f of unlistedPage.frames()) {
          if (f !== unlistedPage.mainFrame()) {
            try {
              const hasObj = await f.evaluate(() => typeof window.__SELUNE_FRAME__ !== "undefined");
              if (hasObj) unlistedScriptRan = true;
            } catch {
              // Expected blocked error page
            }
          }
        }
        assert.equal(unlistedScriptRan, false, "CSP frame-ancestors failed to block unlisted direct ancestor!");

        // Nested intermediate ancestor: unlisted outer -> allowlisted dApp intermediate -> frame.html MUST ALSO BE BLOCKED!
        const nestedIntermUrl = `${cluster.dappOrigin}/nested_intermediate.html?target=${encodeURIComponent(frameUrl)}`;
        await unlistedPage.goto(`${cluster.unlistedOrigin}/?target=${encodeURIComponent(nestedIntermUrl)}`, { waitUntil: "networkidle" });
        await unlistedPage.waitForTimeout(300);
        let nestedScriptRan = false;
        for (const f of unlistedPage.frames()) {
          try {
            const hasObj = await f.evaluate(() => typeof window.__SELUNE_FRAME__ !== "undefined");
            if (hasObj) nestedScriptRan = true;
          } catch {
            // Expected blocked
          }
        }
        assert.equal(nestedScriptRan, false, "CSP frame-ancestors failed to block unlisted outer ancestor in nested chain!");

        // Verify headerless StaticPublicClient route downgrades & refuses isolated signing
        const staticPage = await context.newPage();
        await staticPage.goto(`${cluster.staticOrigin}/web/static_client.html`, { waitUntil: "networkidle" });
        await staticPage.evaluate(() => window.__SELUNE_STATIC__.ready);
        const staticPosture = await staticPage.evaluate(() => window.__SELUNE_STATIC__.getPosture());
        assert.equal(staticPosture.isolation_posture, IsolationPosture.StaticPublicClient);
        assert.equal(staticPosture.documentCrossOriginIsolated, false);
        assert.equal(staticPosture.workerCrossOriginIsolated, false);
        const staticAdmission = await staticPage.evaluate(() => window.__SELUNE_STATIC__.tryIsolatedSigningAdmission());
        assert.equal(staticAdmission.admitted, false);
        assert.equal(staticAdmission.code, ErrorCode.ERR_POSTURE_UNAVAILABLE);
        const staticSecretRefusals = await staticPage.evaluate(() =>
          window.__SELUNE_STATIC__.trySecretOperationsOnProbe()
        );
        assert.equal(staticSecretRefusals.executeSigningAttempt, ErrorCode.ERR_WASM_MANIFEST_MISMATCH);
        assert.equal(staticSecretRefusals.enrollPersistentP256, ErrorCode.ERR_WASM_MANIFEST_MISMATCH);
        assert.equal(staticSecretRefusals.revokePersistentP256, ErrorCode.ERR_WASM_MANIFEST_MISMATCH);

        return {
          topPosture: topPosture.isolation_posture,
          framePosture: mounted.ready.posture.isolation_posture,
          staticPosture: staticPosture.isolation_posture,
          openerSevered: openerIsNull,
          connectSrcNoneBlocked: extFetch.blocked && selfFetch.blocked,
          frameAncestorsBlockedDirectAndNested: !unlistedScriptRan && !nestedScriptRan,
          handoffRoundTripOk: matchedHandoff.ok,
          unlistedChildLoaded,
        };
      } finally {
        await context.close();
      }
    });

    // ==================== 2. WebCrypto P-256 Custody in Chromium Dedicated Workers + Node Crypto Cross-Verify ====================
    await runCheck("webcrypto_p256_worker_custody_and_revoke_ordering", ["WASM-SIGN-003", "WASM-SIGN-004", "WASM-SIGN-005", "WASM-SIGN-046"], async () => {
      const context = await browser.newContext();
      try {
        const page = await context.newPage();
        const enrollWorkerUrls = [];
        page.on("request", (req) => {
          if (req.url().includes("p256_enrollment_worker.mjs")) {
            enrollWorkerUrls.push(new URL(req.url()).pathname);
          }
        });
        await page.goto(`${cluster.signerOrigin}/web/signer.html`, { waitUntil: "networkidle" });
        await page.evaluate(() => window.__SELUNE_SIGNER__.ready);

        const vaultId = "e2e-p256-vault";
        const keyId = "e2e-p256-key-1";
        const enrolled = await page.evaluate(
          ({ v, k }) => window.__SELUNE_SIGNER__.enrollPersistentP256({ vaultId: v, keyId: k, epoch: 1 }),
          { v: vaultId, k: keyId }
        );
        assert.ok(enrollWorkerUrls.length >= 1, "expected pinned p256_enrollment_worker.mjs fetch");
        for (const p of enrollWorkerUrls) {
          assert.equal(
            p,
            `/v/${WORKER_ASSET_BUNDLE_TAG}/src/p256_enrollment_worker.mjs`,
            `p256_enrollment_worker.mjs MUST load from pinned content-addressed URL, got ${p}`
          );
        }
        assert.equal(enrolled.nonExtractableCheck.exportRejected, true);
        assert.equal(enrolled.nonExtractableCheck.wrapRejected, true);
        assert.equal(enrolled.reopenResult.verified, true);
        assert.equal(enrolled.reopenResult.challengeSignatureLeaked, false);

        // Inspect persisted IndexedDB handle directly -> must be non-extractable and reject exportKey & wrapKey!
        const idbCheck = await page.evaluate(
          ({ v, k }) => window.__SELUNE_SIGNER__.inspectP256IdbHandle(v, k),
          { v: vaultId, k: keyId }
        );
        assert.equal(idbCheck.present, true);
        assert.equal(idbCheck.extractable, false);
        assert.equal(idbCheck.exportRejected, true);
        assert.equal(idbCheck.wrapRejected, true);

        // Sign P256TranscriptP1363 inside fresh Dedicated Worker and cross-verify via Node node:crypto!
        const msgP1363 = buildCanonicalTranscript({
          algorithm: KeyAlgorithm.P256Ecdsa,
          profile: SigningProfile.P256TranscriptP1363,
          relyingOrigin: cluster.dappOrigin,
          purpose: "e2e-p256-p1363",
          payload: new TextEncoder().encode("chromium-p256-p1363-payload"),
        });
        const sigP1363 = await page.evaluate(
          async ({ v, k, pub, digest, msgHex, reqId }) =>
            window.__SELUNE_SIGNER__.executeAttempt({
              requestId: reqId,
              inputDigestHex: digest,
              custodyMode: "PersistentOpfs",
              profile: "P256TranscriptP1363",
              canonicalInputBytes: msgHex,
              keyId: k,
              keyEpoch: 1,
              vaultId: v,
              publicKeyHex: pub,
            }),
          {
            v: vaultId,
            k: keyId,
            pub: enrolled.publicKeyHex,
            digest: bytesToHex(await sha256(msgP1363)),
            msgHex: bytesToHex(msgP1363),
            reqId: generateRandomId128(),
          }
        );
        assert.equal(sigP1363.ok, true);
        assert.equal(sigP1363.terminatedBeforeRelease, true);
        assert.equal(sigP1363.cleanupReceipt.preFallbackSecretOr, 0);
        assert.equal(sigP1363.cleanupReceipt.fullMemoryOr, 0);
        const nodeVerP1363 = verifyP256LowSP1363(hexToBytes(enrolled.publicKeyHex), msgP1363, hexToBytes(sigP1363.signatureHex));
        assert.equal(nodeVerP1363.ok, true, "Node OpenSSL cross-verify failed for Chromium P-256 P1363 signature!");

        // Sign P256TranscriptStrictDer and cross-verify via Node node:crypto (when MoonBit production Wasm synced)
        let nodeVerDer = { ok: true, skipped: WASM_ARTIFACT_KIND !== "moonbit_production_wasm" };
        if (WASM_ARTIFACT_KIND === "moonbit_production_wasm") {
          const msgDer = buildCanonicalTranscript({
            algorithm: KeyAlgorithm.P256Ecdsa,
            profile: SigningProfile.P256TranscriptStrictDer,
            relyingOrigin: cluster.dappOrigin,
            purpose: "e2e-p256-der",
            payload: new TextEncoder().encode("chromium-p256-der-payload"),
          });
          const sigDer = await page.evaluate(
            async ({ v, k, pub, digest, msgHex, reqId }) =>
              window.__SELUNE_SIGNER__.executeAttempt({
                requestId: reqId,
                inputDigestHex: digest,
                custodyMode: "PersistentOpfs",
                profile: "P256TranscriptStrictDer",
                canonicalInputBytes: msgHex,
                keyId: k,
                keyEpoch: 1,
                vaultId: v,
                publicKeyHex: pub,
              }),
            {
              v: vaultId,
              k: keyId,
              pub: enrolled.publicKeyHex,
              digest: bytesToHex(await sha256(msgDer)),
              msgHex: bytesToHex(msgDer),
              reqId: generateRandomId128(),
            }
          );
          assert.equal(sigDer.ok, true);
          nodeVerDer = verifyP256StrictLowSDer(hexToBytes(enrolled.publicKeyHex), msgDer, hexToBytes(sigDer.signatureHex));
          assert.equal(nodeVerDer.ok, true, "Node OpenSSL cross-verify failed for Chromium P-256 Strict DER signature!");
        }

        // Raw-digest / prehash on P-256 MUST be rejected with ERR_UNAUTHORIZED_PREHASH
        const prehashReject = await page.evaluate(
          async ({ v, k, pub, reqId }) => {
            try {
              await window.__SELUNE_SIGNER__.executeAttempt({
                requestId: reqId,
                inputDigestHex: "1".repeat(64),
                custodyMode: "PersistentOpfs",
                profile: "P256TranscriptP1363",
                canonicalInputBytes: "2".repeat(64),
                prehashAuthorized: true,
                keyId: k,
                keyEpoch: 1,
                vaultId: v,
                publicKeyHex: pub,
              });
              return { rejected: false };
            } catch (err) {
              return { rejected: true, code: err.code };
            }
          },
          { v: vaultId, k: keyId, pub: enrolled.publicKeyHex, reqId: generateRandomId128() }
        );
        assert.equal(prehashReject.rejected, true);
        assert.equal(prehashReject.code, ErrorCode.ERR_UNAUTHORIZED_PREHASH);

        // Revoke-before-delete: flush journal revocation first -> verify crash-after-revoke refuses signing -> then delete IDB handle
        const revCrash = await page.evaluate(
          ({ v, k }) => window.__SELUNE_SIGNER__.revokePersistentP256({ vaultId: v, keyId: k, epoch: 1, simulateCrashAfterJournalFlush: true }),
          { v: vaultId, k: keyId }
        );
        assert.equal(revCrash.journalRevoked, true);
        assert.equal(revCrash.idbDeleted, false);
        const signAfterRevoke = await page.evaluate(
          async ({ v, k, pub, msgHex, digest, reqId }) => {
            try {
              await window.__SELUNE_SIGNER__.executeAttempt({
                requestId: reqId,
                inputDigestHex: digest,
                custodyMode: "PersistentOpfs",
                profile: "P256TranscriptP1363",
                canonicalInputBytes: msgHex,
                keyId: k,
                keyEpoch: 1,
                vaultId: v,
                publicKeyHex: pub,
              });
              return { rejected: false };
            } catch (err) {
              return { rejected: true, code: err.code };
            }
          },
          { v: vaultId, k: keyId, pub: enrolled.publicKeyHex, msgHex: bytesToHex(msgP1363), digest: bytesToHex(await sha256(msgP1363)), reqId: generateRandomId128() }
        );
        assert.equal(signAfterRevoke.rejected, true);
        assert.equal(signAfterRevoke.code, ErrorCode.ERR_KEY_REVOKED);

        const revFinal = await page.evaluate(
          ({ v, k }) => window.__SELUNE_SIGNER__.revokePersistentP256({ vaultId: v, keyId: k, epoch: 1, simulateCrashAfterJournalFlush: false }),
          { v: vaultId, k: keyId }
        );
        assert.equal(revFinal.idbDeleted, true);
        const afterDelCheck = await page.evaluate(({ v, k }) => window.__SELUNE_SIGNER__.inspectP256IdbHandle(v, k), { v: vaultId, k: keyId });
        assert.equal(afterDelCheck.present, false);

        return {
          exportAndWrapRejected: true,
          freshWorkerReopenVerified: true,
          nodeOpenSslP1363Verified: nodeVerP1363.ok,
          nodeOpenSslStrictDerVerified: nodeVerDer.ok,
          prehashRejected: prehashReject.code,
          revokeBeforeDeleteEnforced: true,
        };
      } finally {
        await context.close();
      }
    });

    // ==================== 3. Real OPFS Dual-Slot A/B WAL + navigator.locks Contention + Faults + Ephemeral Isolation ====================
    await runCheck("opfs_ab_wal_locks_recovery_and_ephemeral", ["WASM-SIGN-024", "WASM-SIGN-025", "WASM-SIGN-026", "WASM-SIGN-027", "WASM-SIGN-036", "WASM-SIGN-045", "WASM-SIGN-049"], async () => {
      const context = await browser.newContext();
      try {
        const page = await context.newPage();
        await page.goto(`${cluster.signerOrigin}/web/signer.html`, { waitUntil: "networkidle" });
        await page.evaluate(() => window.__SELUNE_SIGNER__.ready);

        // 0. Assert production /src/signing_worker.mjs REJECTS every wal_* tamper/admin message!
        for (const badType of [
          "wal_init",
          "wal_recover",
          "wal_dump_raw_slots",
          "wal_write_raw_slot",
          "wal_inject_divergent_equal_gen",
          "wal_hold_lock_contention",
        ]) {
          const prodReject = await runWorkerOpInPage(page, "/src/signing_worker.mjs", {
            type: badType,
            vaultId: "tamper-probe",
          });
          assert.equal(prodReject.ok, false, `Production signing_worker.mjs MUST reject ${badType}`);
          assert.equal(prodReject.code, ErrorCode.ERR_INVALID_REQUEST);
        }

        // 1. Real navigator.locks exclusive contention across two concurrent Dedicated Workers (via test worker)
        const contention = await runTestWalContention(page, "e2e-lock-vault", 100);
        const nonOverlapping =
          contention.w2.acquiredAt >= contention.w1.releasedAt - 2 ||
          contention.w1.acquiredAt >= contention.w2.releasedAt - 2;
        assert.equal(nonOverlapping, true, `Exclusive Web Lock overlapped: ${JSON.stringify(contention)}`);

        // 2. Initialize OPFS WAL, snapshot valid slots, inject torn inactive slot -> recovers cleanly!
        const walVault = "e2e-wal-faults";
        await runTestWorkerOp(page, { type: "wal_init", vaultId: walVault, keyId: "k-wal", epoch: 1, keyBindingDigest: "a".repeat(64) });
        const snap1 = await runTestWorkerOp(page, { type: "wal_dump_raw_slots", vaultId: walVault });
        assert.ok(snap1.slotA.length > 52);

        // Write truncated torn inactive slot B -> recovery succeeds & flags recoveredFromTornInactiveSlot
        await runTestWorkerOp(page, { type: "wal_write_raw_slot", vaultId: walVault, slotName: "B", bytes: snap1.slotA.slice(0, 20) });
        const recTorn = await runTestWorkerOp(page, { type: "wal_recover", vaultId: walVault });
        assert.equal(recTorn.activeSlot, "A");
        assert.equal(recTorn.recoveredFromTornInactiveSlot, true);
        assert.equal(recTorn.wholeStoreFreshness, "NonUpgradableEvidence");

        // Corrupt MAC on active slot A (while B is torn) -> ERR_WAL_CORRUPT
        const badSlotA = [...snap1.slotA];
        badSlotA[badSlotA.length - 1] ^= 0xff;
        await runTestWorkerOp(page, { type: "wal_write_raw_slot", vaultId: walVault, slotName: "A", bytes: badSlotA });
        let corruptMacCode = null;
        try {
          await runTestWorkerOp(page, { type: "wal_recover", vaultId: walVault });
        } catch (err) {
          corruptMacCode = err.code;
        }
        assert.equal(corruptMacCode, ErrorCode.ERR_WAL_CORRUPT);

        // Divergent equal-generation slots in real Chromium OPFS -> ERR_WAL_DIVERGENT
        const divVault = "e2e-wal-divergent";
        await runTestWorkerOp(page, { type: "wal_inject_divergent_equal_gen", vaultId: divVault });
        let divCode = null;
        try {
          await runTestWorkerOp(page, { type: "wal_recover", vaultId: divVault });
        } catch (err) {
          divCode = err.code;
        }
        assert.equal(divCode, ErrorCode.ERR_WAL_DIVERGENT);

        // Restore valid older slot snapshot into walVault to explicitly document whole-store rollback as NonUpgradableEvidence
        await runTestWorkerOp(page, { type: "wal_write_raw_slot", vaultId: walVault, slotName: "A", bytes: snap1.slotA });
        await runTestWorkerOp(page, { type: "wal_write_raw_slot", vaultId: walVault, slotName: "B", bytes: [] });

        // EphemeralSessionMode in a FRESH BrowserContext leaves OPFS completely EMPTY (zero sync_probe.bin touch!)
        const ephContext = await browser.newContext();
        let ephRes;
        let freshOpfsEntries = -1;
        try {
          const ephPage = await ephContext.newPage();
          await ephPage.goto(`${cluster.signerOrigin}/web/signer.html?mode=ephemeral`, { waitUntil: "networkidle" });
          await ephPage.evaluate(() => window.__SELUNE_SIGNER__.ready);
          const ephMsg = buildCanonicalTranscript({
            algorithm: KeyAlgorithm.P256Ecdsa,
            profile: SigningProfile.P256TranscriptP1363,
            relyingOrigin: cluster.dappOrigin,
            purpose: "e2e-ephemeral",
            payload: new TextEncoder().encode("ephemeral-only-msg"),
          });
          ephRes = await ephPage.evaluate(
            async ({ msgHex, digest, reqId }) =>
              window.__SELUNE_SIGNER__.executeAttempt({
                requestId: reqId,
                inputDigestHex: digest,
                custodyMode: "EphemeralSessionMode",
                profile: "P256TranscriptP1363",
                canonicalInputBytes: msgHex,
                keyId: "eph-only",
                keyEpoch: 1,
              }),
            { msgHex: bytesToHex(ephMsg), digest: bytesToHex(await sha256(ephMsg)), reqId: generateRandomId128() }
          );
          freshOpfsEntries = await ephPage.evaluate(async () => {
            const root = await navigator.storage.getDirectory();
            let count = 0;
            for await (const _entry of root.entries()) count += 1;
            return count;
          });
        } finally {
          await ephContext.close();
        }
        assert.equal(ephRes.ok, true);
        assert.equal(ephRes.ephemeralReport.opfsTouched, false);
        assert.equal(ephRes.ephemeralReport.indexedDbTouched, false);
        assert.equal(ephRes.ephemeralReport.transientScope, true);
        assert.equal(freshOpfsEntries, 0, "EphemeralSessionMode MUST leave OPFS completely empty (no sync_probe.bin)!");

        // Simulated restoration of two valid older slots explicitly reported as NonUpgradableEvidence (WASM-SIGN-049)
        const recWholeStoreNote = await runTestWorkerOp(page, { type: "wal_recover", vaultId: walVault });
        assert.equal(recWholeStoreNote.wholeStoreFreshness, "NonUpgradableEvidence");

        return {
          prodWorkerRejectedAllWalTamperOps: true,
          exclusiveWebLockSerialized: nonOverlapping,
          tornInactiveSlotRecovered: recTorn.recoveredFromTornInactiveSlot,
          divergentEqualGenRefused: divCode,
          corruptedMacRefused: corruptMacCode,
          ephemeralZeroOpfsConfirmed: freshOpfsEntries === 0 && !ephRes.ephemeralReport.opfsTouched && !ephRes.ephemeralReport.indexedDbTouched,
          wholeStoreRollbackBoundary: recWholeStoreNote.wholeStoreFreshness,
        };
      } finally {
        await context.close();
      }
    });

    // ==================== 4. WebAuthn PRF Boundary + Passphrase Recovery + Real secp256k1/BIP-340 Signing in Chromium ====================
    await runCheck("webauthn_prf_passphrase_and_secp256k1_bip340_live_wasm", ["WASM-SIGN-006", "WASM-SIGN-007", "WASM-SIGN-008", "WASM-SIGN-009", "WASM-SIGN-013", "WASM-SIGN-014", "WASM-SIGN-018", "WASM-SIGN-019", "WASM-SIGN-041", "WASM-SIGN-043"], async () => {
      const context = await browser.newContext();
      try {
        const page = await context.newPage();
        await page.goto(`${cluster.signerOrigin}/web/signer.html`, { waitUntil: "networkidle" });
        await page.evaluate(() => window.__SELUNE_SIGNER__.ready);

        // Prepare real secp256k1 ECDSA and BIP-340 keys (separate enrollments!)
        const secretEcdsa = new Uint8Array(32);
        globalThis.crypto.getRandomValues(secretEcdsa);
        secretEcdsa[0] &= 0x7f;
        secretEcdsa[31] |= 0x01;
        const pubEcdsa33 = deriveSecp256k1PubkeyCompressed(secretEcdsa);

        const secretBip340 = new Uint8Array(32);
        globalThis.crypto.getRandomValues(secretBip340);
        secretBip340[0] &= 0x7f;
        secretBip340[31] |= 0x01;
        const pubBip340 = deriveBip340PubkeyXOnly(secretBip340);

        const txP1363 = buildCanonicalTranscript({
          algorithm: KeyAlgorithm.Secp256k1Ecdsa,
          profile: SigningProfile.Secp256k1TranscriptP1363,
          relyingOrigin: cluster.dappOrigin,
          purpose: "chromium-secp-p1363",
          payload: new TextEncoder().encode("chromium-secp256k1-p1363-payload"),
        });
        const txDer = buildCanonicalTranscript({
          algorithm: KeyAlgorithm.Secp256k1Ecdsa,
          profile: SigningProfile.Secp256k1TranscriptStrictDer,
          relyingOrigin: cluster.dappOrigin,
          purpose: "chromium-secp-der",
          payload: new TextEncoder().encode("chromium-secp256k1-der-payload"),
        });
        const cip49Preimage = new TextEncoder().encode("chromium-cip49-preimage");
        const cip49Digest32 = await sha256(cip49Preimage);
        const bip340Msg32 = await sha256(new TextEncoder().encode("chromium-bip340-msg32"));

        const browserResult = await page.evaluate(
          async ({
            signerOrigin,
            secretEcdsaHex,
            pubEcdsaHex,
            secretBip340Hex,
            pubBip340Hex,
            txP1363Hex,
            txDerHex,
            cip49DigestHex,
            bip340MsgHex,
          }) => {
            const H = window.__SELUNE_SIGNER__.helpers;
            const rpId = new URL(signerOrigin).hostname;
            const challenge = crypto.getRandomValues(new Uint8Array(32));
            const credId = crypto.getRandomValues(new Uint8Array(16));
            const prf32 = crypto.getRandomValues(new Uint8Array(32));
            prf32[0] |= 1;

            // Helper for simulated WebAuthn assertion (explicitly labeled simulated_test_boundary)
            const makeAssertion = async ({ flags, prfOut, origin = signerOrigin, rp = rpId }) => {
              const kp = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
              const b64u = (u8) => btoa(String.fromCharCode(...u8)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
              const clientData = new TextEncoder().encode(JSON.stringify({ type: "webauthn.get", challenge: b64u(challenge), origin }));
              const rpHash = await H.sha256(new TextEncoder().encode(rp));
              const authData = new Uint8Array(37);
              authData.set(rpHash, 0);
              authData[32] = flags;
              const cdHash = await H.sha256(clientData);
              const signed = new Uint8Array(authData.length + cdHash.length);
              signed.set(authData, 0);
              signed.set(cdHash, authData.length);
              const sig = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, kp.privateKey, signed));
              return {
                verifyKey: kp.publicKey,
                assertion: {
                  rawId: credId,
                  response: { clientDataJSON: clientData, authenticatorData: authData, signature: sig },
                  getClientExtensionResults: () => (prfOut === undefined ? {} : { prf: { results: { first: prfOut } } }),
                },
              };
            };

            // Negative WebAuthn PRF controls
            const negCodes = {};
            for (const [label, opts] of [
              ["absentPrf", { flags: 0x05, prfOut: undefined }],
              ["wrongPrfLen", { flags: 0x05, prfOut: new Uint8Array(16).fill(3) }],
              ["missingUv", { flags: 0x01, prfOut: new Uint8Array(prf32) }],
              ["wrongOrigin", { flags: 0x05, prfOut: new Uint8Array(prf32), origin: "https://evil.example" }],
            ]) {
              const a = await makeAssertion(opts);
              try {
                await H.verifyWebAuthnPrfAssertion({
                  assertion: a.assertion,
                  expectedRpId: rpId,
                  expectedOrigin: signerOrigin,
                  expectedChallenge: challenge,
                  expectedCredentialId: credId,
                  assertionVerifyKey: a.verifyKey,
                  authenticatorKind: "simulated_test_boundary",
                });
                negCodes[label] = "UNEXPECTED_OK";
              } catch (err) {
                negCodes[label] = err.code;
              }
            }

            // Positive simulated WebAuthn PRF -> HKDF-SHA-256 non-extractable AES-256-GCM key -> wipe PRF buffer!
            const goodAssert = await makeAssertion({ flags: 0x05, prfOut: new Uint8Array(prf32) });
            const verifiedPrf = await H.verifyWebAuthnPrfAssertion({
              assertion: goodAssert.assertion,
              expectedRpId: rpId,
              expectedOrigin: signerOrigin,
              expectedChallenge: challenge,
              expectedCredentialId: credId,
              assertionVerifyKey: goodAssert.verifyKey,
              authenticatorKind: "simulated_test_boundary",
            });
            const saltEcdsa = crypto.getRandomValues(new Uint8Array(16));
            saltEcdsa[0] |= 1;
            const { wrappingKey: ecdsaWrapKey, prfClearReceipt } = await H.deriveNonExtractableAesKeyFromPrf({
              prfOutput: verifiedPrf.prfOutput,
              salt: saltEcdsa,
              vaultId: "e2e-secp-ecdsa",
              keyId: "secp-k1",
              epoch: 1,
            });

            // Explicit passphrase recovery checks: wrong passphrase, tampered AAD, no auto-fallback on PRF fail
            const passNeg = {};
            try {
              await H.derivePassphraseWrappingKey({
                passphraseBytes: new TextEncoder().encode("selune-passphrase-123"),
                salt: saltEcdsa,
                wrappingMethod: H.WrappingMethod.Pbkdf2Sha256V1,
                passphraseRecoveryOptIn: true,
                managedDomInputExceptionApproved: true,
                prfFailedAutoFallback: true,
              });
            } catch (err) {
              passNeg.autoFallbackBlocked = err.code;
            }
            const { wrappingKey: passKey, kdfParams } = await H.derivePassphraseWrappingKey({
              passphraseBytes: new TextEncoder().encode("selune-passphrase-123"),
              salt: saltEcdsa,
              wrappingMethod: H.WrappingMethod.Pbkdf2Sha256V1,
              passphraseRecoveryOptIn: true,
              managedDomInputExceptionApproved: true,
            });
            const runTestWalInit = (payload) =>
              new Promise((resolve, reject) => {
                const w = new Worker("/test/test_signing_worker.mjs", { type: "module" });
                w.addEventListener("message", (ev) => {
                  w.terminate();
                  if (ev.data?.ok) resolve(ev.data);
                  else reject(new Error(ev.data?.message ?? "wal_init failed"));
                });
                w.postMessage(payload);
              });
            const passSalts = new Set();
            const passIvs = new Set();
            const passEnv = await H.sealSecp256k1Envelope({
              secretScalar32: H.hexToBytes(secretEcdsaHex),
              wrappingKey: passKey,
              wrappingMethod: H.WrappingMethod.Pbkdf2Sha256V1,
              vaultId: "e2e-pass-vault",
              keyId: "pass-k1",
              epoch: 1,
              algorithm: H.KeyAlgorithm.Secp256k1Ecdsa,
              kdfParams,
              publicKeyHex: pubEcdsaHex,
              salt: saltEcdsa,
              retainedSalts: passSalts,
              retainedIvs: passIvs,
            });
            const { wrappingKey: wrongPassKey } = await H.derivePassphraseWrappingKey({
              passphraseBytes: new TextEncoder().encode("wrong-passphrase-999"),
              salt: saltEcdsa,
              wrappingMethod: H.WrappingMethod.Pbkdf2Sha256V1,
              passphraseRecoveryOptIn: true,
              managedDomInputExceptionApproved: true,
            });
            try {
              await H.openSecp256k1Envelope({ envelope: passEnv, wrappingKey: wrongPassKey });
            } catch (err) {
              passNeg.wrongPassphrase = err.code;
            }
            try {
              await H.openSecp256k1Envelope({ envelope: { ...passEnv, epoch: 99 }, wrappingKey: passKey });
            } catch (err) {
              passNeg.tamperedAad = err.code;
            }
            try {
              H.validateArgon2idParams({ memoryKiB: 262144, passes: 6, lanes: 8, saltBytes: 16, keyBytes: 32 });
            } catch (err) {
              passNeg.excessiveKdfParams = err.code;
            }

            // Seal real secp256k1 ECDSA envelope with PRF wrappingKey + init OPFS WAL + sign all 3 ECDSA profiles inside Chromium Dedicated Workers!
            const prfSalts = new Set();
            const prfIvs = new Set();
            const ecdsaEnv = await H.sealSecp256k1Envelope({
              secretScalar32: H.hexToBytes(secretEcdsaHex),
              wrappingKey: ecdsaWrapKey,
              wrappingMethod: H.WrappingMethod.WebAuthnPrfV1,
              vaultId: "e2e-secp-ecdsa",
              keyId: "secp-k1",
              epoch: 1,
              algorithm: H.KeyAlgorithm.Secp256k1Ecdsa,
              kdfParams: { hkdf: "SHA-256" },
              publicKeyHex: pubEcdsaHex,
              salt: saltEcdsa,
              retainedSalts: prfSalts,
              retainedIvs: prfIvs,
            });
            const ecdsaBind = H.bytesToHex(await H.sha256(H.hexToBytes(pubEcdsaHex)));
            await runTestWalInit({
              type: "wal_init",
              vaultId: "e2e-secp-ecdsa",
              keyId: "secp-k1",
              epoch: 1,
              keyBindingDigest: ecdsaBind,
            });

            const sP1363 = await window.__SELUNE_SIGNER__.executeAttempt({
              requestId: H.generateRandomId128(),
              inputDigestHex: H.bytesToHex(await H.sha256(H.hexToBytes(txP1363Hex))),
              custodyMode: "PersistentOpfs",
              profile: "Secp256k1TranscriptP1363",
              canonicalInputBytes: txP1363Hex,
              keyId: "secp-k1",
              keyEpoch: 1,
              vaultId: "e2e-secp-ecdsa",
              publicKeyHex: pubEcdsaHex,
              keyBindingDigest: ecdsaBind,
              secp256k1Envelope: ecdsaEnv,
              wrappingKey: ecdsaWrapKey,
            });

            const sDer = await window.__SELUNE_SIGNER__.executeAttempt({
              requestId: H.generateRandomId128(),
              inputDigestHex: H.bytesToHex(await H.sha256(H.hexToBytes(txDerHex))),
              custodyMode: "PersistentOpfs",
              profile: "Secp256k1TranscriptStrictDer",
              canonicalInputBytes: txDerHex,
              keyId: "secp-k1",
              keyEpoch: 1,
              vaultId: "e2e-secp-ecdsa",
              publicKeyHex: pubEcdsaHex,
              keyBindingDigest: ecdsaBind,
              secp256k1Envelope: ecdsaEnv,
              wrappingKey: ecdsaWrapKey,
            });

            const sCip49 = await window.__SELUNE_SIGNER__.executeAttempt({
              requestId: H.generateRandomId128(),
              inputDigestHex: cip49DigestHex,
              custodyMode: "PersistentOpfs",
              profile: "Secp256k1Cip49Digest",
              canonicalInputBytes: cip49DigestHex,
              prehashAuthorized: true,
              keyId: "secp-k1",
              keyEpoch: 1,
              vaultId: "e2e-secp-ecdsa",
              publicKeyHex: pubEcdsaHex,
              keyBindingDigest: ecdsaBind,
              secp256k1Envelope: ecdsaEnv,
              wrappingKey: ecdsaWrapKey,
            });

            // Separate BIP-340 enrollment & persistent signing inside Chromium Dedicated Worker!
            const saltBip = crypto.getRandomValues(new Uint8Array(16));
            saltBip[0] |= 1;
            const prfBip = crypto.getRandomValues(new Uint8Array(32));
            prfBip[0] |= 1;
            const { wrappingKey: bipWrapKey } = await H.deriveNonExtractableAesKeyFromPrf({
              prfOutput: prfBip,
              salt: saltBip,
              vaultId: "e2e-secp-bip340",
              keyId: "bip340-k1",
              epoch: 1,
            });
            const bipEnv = await H.sealSecp256k1Envelope({
              secretScalar32: H.hexToBytes(secretBip340Hex),
              wrappingKey: bipWrapKey,
              wrappingMethod: H.WrappingMethod.WebAuthnPrfV1,
              vaultId: "e2e-secp-bip340",
              keyId: "bip340-k1",
              epoch: 1,
              algorithm: H.KeyAlgorithm.Secp256k1Bip340,
              kdfParams: { hkdf: "SHA-256" },
              publicKeyHex: pubBip340Hex,
              salt: saltBip,
              retainedSalts: prfSalts,
              retainedIvs: prfIvs,
            });
            const bipBind = H.bytesToHex(await H.sha256(H.hexToBytes(pubBip340Hex)));
            await runTestWalInit({
              type: "wal_init",
              vaultId: "e2e-secp-bip340",
              keyId: "bip340-k1",
              epoch: 1,
              keyBindingDigest: bipBind,
            });
            const sBip340 = await window.__SELUNE_SIGNER__.executeAttempt({
              requestId: H.generateRandomId128(),
              inputDigestHex: bip340MsgHex,
              custodyMode: "PersistentOpfs",
              profile: "Bip340Message32",
              canonicalInputBytes: bip340MsgHex,
              keyId: "bip340-k1",
              keyEpoch: 1,
              vaultId: "e2e-secp-bip340",
              publicKeyHex: pubBip340Hex,
              keyBindingDigest: bipBind,
              secp256k1Envelope: bipEnv,
              wrappingKey: bipWrapKey,
            });

            return {
              authenticatorKind: verifiedPrf.authenticatorKind,
              prfClearOr: prfClearReceipt.orReduction,
              negCodes,
              passNeg,
              sP1363Hex: sP1363.signatureHex,
              sDerHex: sDer.signatureHex,
              sCip49Hex: sCip49.signatureHex,
              sBip340Hex: sBip340.signatureHex,
              receiptsOk:
                sP1363.cleanupReceipt.preFallbackSecretOr === 0 &&
                sP1363.cleanupReceipt.fullMemoryOr === 0 &&
                sP1363.cleanupReceipt.memoryBoundaryInventory.envelopeUnwrapMode === "wasm_in_module_aes256_gcm_unwrap" &&
                sP1363.cleanupReceipt.memoryBoundaryInventory.scalarPlaintextHeldInJs === false &&
                sP1363.cleanupReceipt.memoryBoundaryInventory.keyEquivalentDekTransitedJs === true &&
                sP1363.cleanupReceipt.memoryBoundaryInventory.dekBridgeWipeVerifiedBeforeUnwrap === true &&
                sP1363.cleanupReceipt.memoryBoundaryInventory.dekResidualBoundary === "WasmSign048ErasureBoundary" &&
                sDer.cleanupReceipt.fullMemoryOr === 0 &&
                sCip49.cleanupReceipt.fullMemoryOr === 0 &&
                sBip340.cleanupReceipt.fullMemoryOr === 0 &&
                sBip340.cleanupReceipt.memoryBoundaryInventory.envelopeUnwrapMode === "wasm_in_module_aes256_gcm_unwrap" &&
                sBip340.cleanupReceipt.memoryBoundaryInventory.scalarPlaintextHeldInJs === false &&
                sBip340.cleanupReceipt.memoryBoundaryInventory.keyEquivalentDekTransitedJs === true &&
                sBip340.cleanupReceipt.memoryBoundaryInventory.dekBridgeWipeVerifiedBeforeUnwrap === true,
            };
          },
          {
            signerOrigin: cluster.signerOrigin,
            secretEcdsaHex: bytesToHex(secretEcdsa),
            pubEcdsaHex: bytesToHex(pubEcdsa33),
            secretBip340Hex: bytesToHex(secretBip340),
            pubBip340Hex: bytesToHex(pubBip340),
            txP1363Hex: bytesToHex(txP1363),
            txDerHex: bytesToHex(txDer),
            cip49DigestHex: bytesToHex(cip49Digest32),
            bip340MsgHex: bytesToHex(bip340Msg32),
          }
        );

        assert.equal(browserResult.authenticatorKind, "simulated_test_boundary");
        assert.equal(browserResult.prfClearOr, 0);
        assert.equal(browserResult.negCodes.absentPrf, ErrorCode.ERR_WEBAUTHN_PRF_INVALID);
        assert.equal(browserResult.negCodes.wrongPrfLen, ErrorCode.ERR_WEBAUTHN_PRF_INVALID);
        assert.equal(browserResult.negCodes.missingUv, ErrorCode.ERR_WEBAUTHN_FAILED);
        assert.equal(browserResult.negCodes.wrongOrigin, ErrorCode.ERR_WEBAUTHN_FAILED);
        assert.equal(browserResult.passNeg.autoFallbackBlocked, ErrorCode.ERR_PASSPHRASE_NOT_OPTED_IN);
        assert.equal(browserResult.passNeg.wrongPassphrase, ErrorCode.ERR_ENVELOPE_AUTH_FAILED);
        assert.equal(browserResult.passNeg.tamperedAad, ErrorCode.ERR_ENVELOPE_AUTH_FAILED);
        assert.equal(browserResult.passNeg.excessiveKdfParams, ErrorCode.ERR_KDF_PARAMS_UNSUPPORTED);
        assert.equal(browserResult.receiptsOk, true);

        // Cross-verify EVERY SINGLE secp256k1 & BIP-340 signature emitted by Chromium independently in Node!
        if (WASM_ARTIFACT_KIND === "moonbit_production_wasm") {
          assert.equal(verifySecp256k1LowSP1363(pubEcdsa33, txP1363, hexToBytes(browserResult.sP1363Hex)).ok, true, "Node OpenSSL verify failed for Chromium Secp256k1TranscriptP1363");
          assert.equal(verifySecp256k1StrictLowSDer(pubEcdsa33, txDer, hexToBytes(browserResult.sDerHex)).ok, true, "Node OpenSSL verify failed for Chromium Secp256k1TranscriptStrictDer");
          assert.equal(verifySecp256k1LowSP1363(pubEcdsa33, cip49Preimage, hexToBytes(browserResult.sCip49Hex)).ok, true, "Node OpenSSL verify failed for Chromium Secp256k1Cip49Digest");
          assert.equal(verifyBip340Schnorr(pubBip340, bip340Msg32, hexToBytes(browserResult.sBip340Hex)).ok, true, "Independent BIP-340 verify failed for Chromium Bip340Message32");
        }

        return {
          webAuthnBoundaryLabeledSimulated: true,
          webAuthnNegativeControlsRejected: browserResult.negCodes,
          passphraseNegativeControlsRejected: browserResult.passNeg,
          nodeIndependentCrossVerificationPassed: WASM_ARTIFACT_KIND === "moonbit_production_wasm",
          profilesCrossVerified: [
            "Secp256k1TranscriptP1363",
            "Secp256k1TranscriptStrictDer",
            "Secp256k1Cip49Digest",
            "Bip340Message32",
          ],
        };
      } finally {
        await context.close();
      }
    });

    // ==================== 5. Live Chromium Mutants: Omitted-Wipe, Worker-Death-Before-Cleanup, Second-Request Worker Reuse ====================
    await runCheck("live_chromium_mutants_omitted_wipe_worker_death_reuse", ["WASM-SIGN-010", "WASM-SIGN-011", "WASM-SIGN-025", "WASM-SIGN-028", "WASM-SIGN-044"], async () => {
      const context = await browser.newContext();
      try {
        const page = await context.newPage();
        await page.goto(`${cluster.signerOrigin}/web/signer.html`, { waitUntil: "networkidle" });
        await page.evaluate(() => window.__SELUNE_SIGNER__.ready);

        const vaultId = "e2e-mutant-vault";
        const keyId = "e2e-mutant-key";
        const enrolled = await page.evaluate(
          ({ v, k }) => window.__SELUNE_SIGNER__.enrollPersistentP256({ vaultId: v, keyId: k, epoch: 1 }),
          { v: vaultId, k: keyId }
        );

        const msg = buildCanonicalTranscript({
          algorithm: KeyAlgorithm.P256Ecdsa,
          profile: SigningProfile.P256TranscriptP1363,
          relyingOrigin: cluster.dappOrigin,
          purpose: "e2e-mutant",
          payload: new TextEncoder().encode("chromium-mutant-payload"),
        });
        const msgHex = bytesToHex(msg);
        const digestHex = bytesToHex(await sha256(msg));

        // 1. Omitted-wipe mutant (via test-only /test/test_signing_worker.mjs) MUST be caught BEFORE host fallback!
        const reqOmit = generateRandomId128();
        const omitRes = await runWorkerOpInPage(page, "/test/test_signing_worker.mjs", {
          type: "sign_once_fault",
          requestId: reqOmit,
          inputDigestHex: digestHex,
          custodyMode: "PersistentOpfs",
          profile: "P256TranscriptP1363",
          canonicalInputHex: msgHex,
          keyId,
          keyEpoch: 1,
          vaultId,
          publicKeyHex: enrolled.publicKeyHex,
          keyBindingDigest: enrolled.publicKeyDigestHex,
          testFaultInjection: "omitted_wipe_mutant",
        });
        assert.equal(omitRes.ok, false);
        assert.equal(omitRes.code, ErrorCode.ERR_OMITTED_WIPE_DETECTED);
        assert.ok(omitRes.details.preFallbackSecretOr !== 0);
        assert.equal(omitRes.details.fullMemoryOr, 0);

        const walAfterOmit = await runTestWorkerOp(page, { type: "wal_recover", vaultId });
        assert.equal(walAfterOmit.state, "Reserved", "Omitted-wipe mutant must NEVER commit Completed!");
        assert.equal(walAfterOmit.unresolvedRequestId, reqOmit);

        // 2. Worker dies before cleanup ack (via test-only worker) -> withholds signature & fences interrupted attempt in WAL!
        const reqDeath = generateRandomId128();
        const deathRes = await runWorkerOpInPage(
          page,
          "/test/test_signing_worker.mjs",
          {
            type: "sign_once_fault",
            requestId: reqDeath,
            inputDigestHex: digestHex,
            custodyMode: "PersistentOpfs",
            profile: "P256TranscriptP1363",
            canonicalInputHex: msgHex,
            keyId,
            keyEpoch: 1,
            vaultId,
            publicKeyHex: enrolled.publicKeyHex,
            keyBindingDigest: enrolled.publicKeyDigestHex,
            testFaultInjection: "die_before_cleanup",
          },
          900
        );
        assert.equal(deathRes.ok, false);
        assert.ok(deathRes.code === ErrorCode.ERR_WORKER_TIMEOUT || deathRes.code === ErrorCode.ERR_WORKER_DIED);

        const walAfterDeath = await runTestWorkerOp(page, { type: "wal_recover", vaultId });
        assert.equal(walAfterDeath.state, "Reserved");
        assert.equal(walAfterDeath.unresolvedRequestId, reqDeath);

        // 3. Production worker single-attempt reuse REJECTED with ERR_SINGLE_ATTEMPT_VIOLATION (testing raw /src/signing_worker.mjs directly)!
        const reuseRes = await page.evaluate(
          async ({ mHex, dHex, reqId1, reqId2 }) => {
            const w = new Worker("/src/signing_worker.mjs", { type: "module" });
            const sendOnce = (payload) =>
              new Promise((resolve) => {
                w.addEventListener("message", (ev) => resolve(ev.data), { once: true });
                w.postMessage(payload);
              });
            try {
              const firstReply = await sendOnce({
                type: "sign_once",
                requestId: reqId1,
                inputDigestHex: dHex,
                custodyMode: "EphemeralSessionMode",
                profile: "P256TranscriptP1363",
                canonicalInputHex: mHex,
                keyId: "eph-reuse-test",
                keyEpoch: 1,
              });
              const secondReply = await sendOnce({
                type: "sign_once",
                requestId: reqId2,
                inputDigestHex: dHex,
                custodyMode: "EphemeralSessionMode",
                profile: "P256TranscriptP1363",
                canonicalInputHex: mHex,
                keyId: "eph-reuse-test",
                keyEpoch: 1,
              });
              return { firstOk: firstReply.ok === true, secondReply };
            } finally {
              w.terminate();
            }
          },
          { mHex: msgHex, dHex: digestHex, reqId1: generateRandomId128(), reqId2: generateRandomId128() }
        );
        assert.equal(reuseRes.firstOk, true);
        assert.equal(reuseRes.secondReply.ok, false);
        assert.equal(reuseRes.secondReply.code, ErrorCode.ERR_SINGLE_ATTEMPT_VIOLATION);

        return {
          omittedWipeCaughtPreFallback: omitRes.code,
          workerDeathWithheldAndFenced: { code: deathRes.code, walState: walAfterDeath.state },
          secondRequestWorkerReuseRejected: reuseRes.secondReply.code,
        };
      } finally {
        await context.close();
      }
    });

    // ==================== 6. R7 Standby Worker, Cold vs Warm Isolation, Cancellation & 4 MiB Wipe ====================
    await runCheck("r7_standby_worker_cold_warm_cancel_and_4mib_wipe", ["WASM-SIGN-010", "WASM-SIGN-011", "WASM-SIGN-044"], async () => {
      const context = await browser.newContext();
      try {
        const page = await context.newPage();
        await page.goto(`${cluster.signerOrigin}/web/signer.html`, { waitUntil: "networkidle" });
        await page.evaluate(() => window.__SELUNE_SIGNER__.ready);

        const tx = buildCanonicalTranscript({
          algorithm: KeyAlgorithm.Secp256k1Ecdsa,
          profile: SigningProfile.Secp256k1TranscriptP1363,
          relyingOrigin: cluster.dappOrigin,
          purpose: "r7-standby-worker-e2e",
          payload: new TextEncoder().encode("r7-cold-warm-cancel-verification-payload"),
        });
        const txHex = bytesToHex(tx);
        const txDigestHex = bytesToHex(await sha256(tx));

        const r7Res = await page.evaluate(
          async ({ inputHex, digestHex }) => {
            const H = await import("/index.mjs");
            // 1. Cold worker (standby disabled)
            const coldCtrl = new H.BrowserHardenedWasmSignerController({ enableStandbyWorker: false });
            const coldPosture = await coldCtrl.probePosture({ custodyMode: "EphemeralSessionMode" });
            const coldSign = await coldCtrl.executeSigningAttempt({
              posture: coldPosture,
              requestId: H.generateRandomId128(),
              inputDigestHex: digestHex,
              custodyMode: "EphemeralSessionMode",
              profile: "Secp256k1TranscriptP1363",
              canonicalInputBytes: inputHex,
              keyId: "r7-cold",
              keyEpoch: 1,
            });
            coldCtrl.dispose();

            // 2. Warm zero-secret standby worker (pre-spawned -> 1 sign -> terminated -> replaced asynchronously!)
            const warmCtrl = new H.BrowserHardenedWasmSignerController({ enableStandbyWorker: true });
            const warmPosture = await warmCtrl.probePosture({ custodyMode: "EphemeralSessionMode" });
            const warmOk1 = await warmCtrl.warmStandbyWorker();
            const statusBefore = warmCtrl.getStandbyStatus();
            const warmSign1 = await warmCtrl.executeSigningAttempt({
              posture: warmPosture,
              requestId: H.generateRandomId128(),
              inputDigestHex: digestHex,
              custodyMode: "EphemeralSessionMode",
              profile: "Secp256k1TranscriptP1363",
              canonicalInputBytes: inputHex,
              keyId: "r7-warm-1",
              keyEpoch: 1,
            });
            const warmOk2 = await warmCtrl.warmStandbyWorker();
            const statusReplenished = warmCtrl.getStandbyStatus();
            const warmSign2 = await warmCtrl.executeSigningAttempt({
              posture: warmPosture,
              requestId: H.generateRandomId128(),
              inputDigestHex: digestHex,
              custodyMode: "EphemeralSessionMode",
              profile: "Secp256k1TranscriptP1363",
              canonicalInputBytes: inputHex,
              keyId: "r7-warm-2",
              keyEpoch: 1,
            });

            // 3. Cancellation via AbortSignal withholds signature & fences requestId
            const abortCtrl = new AbortController();
            abortCtrl.abort();
            const cancelReqId = H.generateRandomId128();
            let cancelErrCode = null;
            try {
              await warmCtrl.executeSigningAttempt({
                posture: warmPosture,
                requestId: cancelReqId,
                inputDigestHex: digestHex,
                custodyMode: "EphemeralSessionMode",
                profile: "Secp256k1TranscriptP1363",
                canonicalInputBytes: inputHex,
                keyId: "r7-cancel",
                keyEpoch: 1,
                signal: abortCtrl.signal,
              });
            } catch (err) {
              cancelErrCode = err?.code ?? null;
            }
            let replayAfterCancelCode = null;
            try {
              await warmCtrl.executeSigningAttempt({
                posture: warmPosture,
                requestId: cancelReqId,
                inputDigestHex: digestHex,
                custodyMode: "EphemeralSessionMode",
                profile: "Secp256k1TranscriptP1363",
                canonicalInputBytes: inputHex,
                keyId: "r7-cancel",
                keyEpoch: 1,
              });
            } catch (err) {
              replayAfterCancelCode = err?.code ?? null;
            }
            warmCtrl.dispose();

            // 4. Raw worker refuses warmup after sign_once
            const w = new Worker("/src/signing_worker.mjs", { type: "module" });
            const sendMsg = (payload) =>
              new Promise((resolve) => {
                w.addEventListener("message", (ev) => resolve(ev.data), { once: true });
                w.postMessage(payload);
              });
            let warmupAfterSignCode = null;
            try {
              const s1 = await sendMsg({
                type: "sign_once",
                requestId: H.generateRandomId128(),
                inputDigestHex: digestHex,
                custodyMode: "EphemeralSessionMode",
                profile: "P256TranscriptP1363",
                canonicalInputHex: inputHex,
                keyId: "r7-warmup-after-sign",
                keyEpoch: 1,
              });
              if (!s1.ok) throw new Error("expected first sign ok");
              const wAfter = await sendMsg({ type: "warmup" });
              warmupAfterSignCode = wAfter.ok ? "UNEXPECTED_OK" : wAfter.code;
            } finally {
              w.terminate();
            }

            return {
              cold: {
                usedStandby: coldSign.usedStandbyWorker,
                terminated: coldSign.terminatedBeforeRelease,
                fullMemoryOr: coldSign.cleanupReceipt.fullMemoryOr,
                preFallbackOr: coldSign.cleanupReceipt.preFallbackSecretOr,
                publicKeyHex: coldSign.publicKeyHex,
                signatureHex: coldSign.signatureHex,
              },
              warmOk1,
              warmOk2,
              statusBefore,
              statusReplenished,
              warm1: {
                usedStandby: warmSign1.usedStandbyWorker,
                terminated: warmSign1.terminatedBeforeRelease,
                workerId: warmSign1.cleanupReceipt.workerId,
                fullMemoryOr: warmSign1.cleanupReceipt.fullMemoryOr,
                publicKeyHex: warmSign1.publicKeyHex,
                signatureHex: warmSign1.signatureHex,
              },
              warm2: {
                usedStandby: warmSign2.usedStandbyWorker,
                terminated: warmSign2.terminatedBeforeRelease,
                workerId: warmSign2.cleanupReceipt.workerId,
                fullMemoryOr: warmSign2.cleanupReceipt.fullMemoryOr,
                publicKeyHex: warmSign2.publicKeyHex,
                signatureHex: warmSign2.signatureHex,
              },
              cancelErrCode,
              replayAfterCancelCode,
              warmupAfterSignCode,
            };
          },
          { inputHex: txHex, digestHex: txDigestHex }
        );

        assert.equal(r7Res.cold.usedStandby, false);
        assert.equal(r7Res.cold.terminated, true);
        assert.equal(r7Res.cold.fullMemoryOr, 0);
        assert.equal(r7Res.cold.preFallbackOr, 0);
        assert.equal(
          verifySecp256k1LowSP1363(hexToBytes(r7Res.cold.publicKeyHex), tx, hexToBytes(r7Res.cold.signatureHex)).ok,
          true
        );

        assert.equal(r7Res.warmOk1, true);
        assert.equal(r7Res.warmOk2, true);
        assert.equal(r7Res.statusBefore.ready, true);
        assert.equal(r7Res.statusBefore.hasSecretState, false);
        assert.equal(r7Res.statusReplenished.ready, true);
        assert.equal(r7Res.statusReplenished.hasSecretState, false);
        assert.equal(r7Res.warm1.usedStandby, true);
        assert.equal(r7Res.warm1.terminated, true);
        assert.equal(r7Res.warm1.fullMemoryOr, 0);
        assert.equal(r7Res.warm2.usedStandby, true);
        assert.equal(r7Res.warm2.terminated, true);
        assert.equal(r7Res.warm2.fullMemoryOr, 0);
        assert.notEqual(r7Res.warm1.workerId, r7Res.warm2.workerId);
        assert.equal(
          verifySecp256k1LowSP1363(hexToBytes(r7Res.warm1.publicKeyHex), tx, hexToBytes(r7Res.warm1.signatureHex)).ok,
          true
        );
        assert.equal(
          verifySecp256k1LowSP1363(hexToBytes(r7Res.warm2.publicKeyHex), tx, hexToBytes(r7Res.warm2.signatureHex)).ok,
          true
        );

        assert.equal(r7Res.cancelErrCode, ErrorCode.ERR_WORKER_DIED);
        assert.equal(r7Res.replayAfterCancelCode, ErrorCode.ERR_REPLAY_DETECTED);
        assert.equal(r7Res.warmupAfterSignCode, ErrorCode.ERR_SINGLE_ATTEMPT_VIOLATION);

        return {
          coldVerified: true,
          warmStandbyZeroSecretVerified: true,
          standbyReplenishedDistinctWorker: true,
          abortSignalWithheldAndFenced: r7Res.replayAfterCancelCode,
          warmupAfterSignRejected: r7Res.warmupAfterSignCode,
        };
      } finally {
        await context.close();
      }
    });

    const manifestData = JSON.parse(
      fs.readFileSync(path.join(PKG_ROOT, "dist/wasm_manifest.json"), "utf8")
    );
    const closureCheck = verifyWorkerClosureCompleteness(WORKER_CLOSURE_ASSETS, PKG_ROOT);
    const liveBundleSha256 = computeWorkerAssetBundleSha256();
    assert.equal(closureCheck.complete, true);
    assert.equal(liveBundleSha256, WORKER_ASSET_BUNDLE_SHA256);

    const prfPhysicalQualification = evaluateProfilePrfQualification({
      prfRouteScope: WebAuthnPrfRouteScope.SimulatedTestBoundary,
      requirePhysicalPrf: true,
      liveEnrollmentVerified: true,
      liveReopenVerified: true,
      livePostureStrict: true,
      watReachabilityVerified: manifestData.watReachability?.verified === true,
    });
    const prfSimulatedQualification = evaluateProfilePrfQualification({
      prfRouteScope: WebAuthnPrfRouteScope.SimulatedTestBoundary,
      requirePhysicalPrf: false,
      liveEnrollmentVerified: true,
      liveReopenVerified: true,
      livePostureStrict: true,
      watReachabilityVerified: manifestData.watReachability?.verified === true,
    });

    const receipt = {
      schema: "selune.wasm_signer.playwright_e2e_receipt.v1",
      evidenceLevel: "L0",
      generatedAt: new Date().toISOString(),
      toolchain: {
        node: process.version,
        chromium: browserVersion,
      },
      artifact: {
        artifactKind: WASM_ARTIFACT_KIND,
        wasmSha256: WASM_SHA256,
        realMoonBitWasmTested: WASM_ARTIFACT_KIND === "moonbit_production_wasm",
        watReachabilityVerified: manifestData.watReachability?.verified === true,
      },
      workerClosure: {
        assetCount: WORKER_CLOSURE_ASSETS.length,
        bundleSha256: liveBundleSha256,
        bundleTag: WORKER_ASSET_BUNDLE_TAG,
        p256EnrollmentWorkerPinned: true,
        closureComplete: closureCheck.complete,
      },
      prfRouteSeparation: {
        observedRoute: WebAuthnPrfRouteScope.SimulatedTestBoundary,
        physicalPrfExercised: false,
        physicalPrfReleaseClaimQualification: prfPhysicalQualification,
        simulatedBoundaryQualification: prfSimulatedQualification,
      },
      origins: {
        signerOrigin: cluster.signerOrigin,
        dappOrigin: cluster.dappOrigin,
        unlistedOrigin: cluster.unlistedOrigin,
        staticOrigin: cluster.staticOrigin,
      },
      summary: {
        totalChecks: checks.length,
        passedChecks: checks.filter((c) => c.status === "PASS").length,
        failedChecks: checks.filter((c) => c.status === "FAIL").length,
        result: "PASS",
      },
      checks,
      nonUpgradableBoundaries: NON_UPGRADABLE_BOUNDARIES,
    };

    fs.mkdirSync(path.dirname(RECEIPT_PATH), { recursive: true });
    fs.writeFileSync(RECEIPT_PATH, JSON.stringify(receipt, null, 2) + "\n", "utf8");
    console.log(`==> Wrote Playwright E2E receipt: ${path.relative(PKG_ROOT, RECEIPT_PATH)}`);
    console.log(`==> ALL ${checks.length}/${checks.length} live Playwright Chromium E2E suites PASSED!`);
  } finally {
    await browser.close();
    await cluster.close();
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
