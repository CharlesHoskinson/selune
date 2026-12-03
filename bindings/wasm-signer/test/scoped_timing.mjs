#!/usr/bin/env node
// Scoped Welch t-test Timing Harness with Explicit Detectable Leaky Control
// (`WASM-SIGN-051` / `V032-H-037`).
//
// Binds every measurement strictly to:
//   - exact Wasm artifact SHA-256, byte length, and artifactKind
//   - exact 13-file worker asset closure SHA-256 and individual worker file digests
//   - exact Node/V8 runtime AND live Playwright Chromium isolated-worker profile
//   - exact workload (low-vs-high Hamming weight secret scalar classes on secp256k1 ECDSA)
//   - exact sampling policy (raw & 5%-95% cropped counts, Welch |t| threshold = 4.5)
//   - an explicit intentionally variable-time LEAKY CONTROL that MUST exceed |t| >= 4.5
//     in both runtimes to prove the harness detects real timing leakage!
//   - negative controls proving wrong worker digest, missed leaky control, missing Wasm
//     identity, or unstable target leave WasmSign051ScopedBrowserTiming open.
//
// Explicitly classifies timing observations as L0 empirical evidence and REFUSES
// to promote any browser/Wasm timing measurement to a proof of constant time,
// preserving WasmSign030/047/048/049 permanent NonUpgradableEvidence boundaries.

import assert from "node:assert/strict";
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

import {
  ABI_CONSTANTS,
  NON_UPGRADABLE_BOUNDARIES,
  ProfileId,
  SigningProfile,
  WASM_ARTIFACT_KIND,
  WASM_BYTE_LENGTH,
  WASM_SHA256,
  WORKER_ASSET_BUNDLE_SHA256,
  WORKER_ASSET_BUNDLE_TAG,
  WORKER_CLOSURE_ASSETS,
  instantiatePinnedWasmSigner,
} from "../index.mjs";
import {
  computeWorkerAssetBundleSha256,
  getStaticAssetSha256,
  startSignerTestCluster,
  verifyWorkerClosureCompleteness,
} from "../server/signer_server.mjs";
import { deriveSecp256k1PubkeyCompressed } from "./verify_oracle.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PKG_ROOT = path.resolve(__dirname, "..");
const DEFAULT_RECEIPT_PATH = path.join(PKG_ROOT, "dist/scoped_timing_receipt.json");
const MEASURED_TIMING_WORKER_REL_PATH = "test/timing_worker.mjs";
const MEASURED_TIMING_WORKER_URL = "/test/timing_worker.mjs";
const THRESHOLD_T = 4.5;
const CROP_LOW_PCT = 5;
const CROP_HIGH_PCT = 95;

// Externally pinned admission policy (`R1-15`): `validateScopedTimingReceipt`
// MUST enforce these exact workload, profile, scope, threshold, and sample-count
// requirements rather than trusting self-reported receipt policy fields or booleans.
export const PINNED_SCOPED_TIMING_POLICY = Object.freeze({
  evidenceLevel: "L0",
  promotesToConstantTimeProof: false,
  welchTThreshold: THRESHOLD_T,
  cropPercentileRange: Object.freeze([CROP_LOW_PCT, CROP_HIGH_PCT]),
  workload: Object.freeze({
    profile: SigningProfile.Secp256k1Cip49Digest,
    classA: "low_hamming_weight_scalar_0x01",
    classB: "high_hamming_weight_scalar_0x7fff...ffff",
    interleavedSampling: true,
  }),
  minNodeRawTargetSamplesPerClass: 100,
  minNodeCroppedTargetSamplesPerClass: 80,
  minNodeRawControlSamplesPerClass: 400,
  minNodeCroppedControlSamplesPerClass: 300,
  minBrowserRawTargetSamplesPerClass: 60,
  minBrowserCroppedTargetSamplesPerClass: 48,
  minBrowserRawControlSamplesPerClass: 200,
  minBrowserCroppedControlSamplesPerClass: 160,
  requiredBrowser: "chromium",
  requiredBrowserExecutionScope: "dedicated_worker",
  requiredMeasuredWorkerPath: MEASURED_TIMING_WORKER_REL_PATH,
  requiredMeasuredWorkerUrl: MEASURED_TIMING_WORKER_URL,
});

function welchTTest(samplesA, samplesB) {
  const nA = samplesA.length;
  const nB = samplesB.length;
  const meanA = samplesA.reduce((s, x) => s + x, 0) / nA;
  const meanB = samplesB.reduce((s, x) => s + x, 0) / nB;
  const varA = samplesA.reduce((s, x) => s + (x - meanA) ** 2, 0) / (nA - 1);
  const varB = samplesB.reduce((s, x) => s + (x - meanB) ** 2, 0) / (nB - 1);
  const se = Math.sqrt(varA / nA + varB / nB);
  const t = se === 0 ? 0 : (meanA - meanB) / se;
  return {
    nA,
    nB,
    meanA_ns: Math.round(meanA),
    meanB_ns: Math.round(meanB),
    stdA_ns: Math.round(Math.sqrt(varA)),
    stdB_ns: Math.round(Math.sqrt(varB)),
    welchT: Number(t.toFixed(4)),
    absT: Number(Math.abs(t).toFixed(4)),
  };
}

function cropPercentiles(samples, lowPct = CROP_LOW_PCT, highPct = CROP_HIGH_PCT) {
  const sorted = [...samples].sort((a, b) => a - b);
  const loIdx = Math.floor((sorted.length * lowPct) / 100);
  const hiIdx = Math.ceil((sorted.length * highPct) / 100);
  const sliced = sorted.slice(loIdx, Math.max(loIdx + 2, hiIdx));
  return sliced;
}

function computeRawAndCroppedStats(samplesA, samplesB) {
  const raw = welchTTest(samplesA, samplesB);
  const croppedA = cropPercentiles(samplesA);
  const croppedB = cropPercentiles(samplesB);
  const cropped = welchTTest(croppedA, croppedB);
  return {
    rawCountPerClass: samplesA.length,
    croppedCountPerClass: Math.min(croppedA.length, croppedB.length),
    raw,
    cropped,
  };
}

// Intentionally variable-time leaky control (Hamming-weight-dependent inner loop)
// Proves the Welch t-test harness actually detects timing differences between secret classes!
function leakyControlOperation(secret32, digest32) {
  let acc = 0;
  for (let i = 0; i < secret32.length; i += 1) {
    let byte = secret32[i];
    for (let bit = 0; bit < 8; bit += 1) {
      if ((byte & 1) !== 0) {
        for (let k = 0; k < 24; k += 1) {
          acc = (acc * 33 + digest32[(i + k) & 31] + k) | 0;
        }
      }
      byte >>>= 1;
    }
  }
  return acc;
}

async function measureNodeWasmTarget(samplesPerClass, warmupCount) {
  const secretLowHw = new Uint8Array(32);
  secretLowHw[31] = 1;
  const pubLowHw = deriveSecp256k1PubkeyCompressed(secretLowHw);

  const secretHighHw = new Uint8Array(32).fill(0xff);
  secretHighHw[0] = 0x7f;
  const pubHighHw = deriveSecp256k1PubkeyCompressed(secretHighHw);

  const digest32 = new Uint8Array(32).fill(0x5a);
  const profileId = ProfileId[SigningProfile.Secp256k1Cip49Digest];

  const runOnce = async (secret, pub) => {
    const wasm = await instantiatePinnedWasmSigner();
    const view = wasm.assertActive();
    const entropy = new Uint8Array(ABI_CONSTANTS.ENTROPY_LEN);
    globalThis.crypto.getRandomValues(entropy);
    for (let i = 0; i < 256; i += 32) entropy[i] |= 1;
    view.set(secret, ABI_CONSTANTS.SECRET_KEY_PTR);
    view.set(entropy, ABI_CONSTANTS.ENTROPY_PTR);
    view.set(pub, ABI_CONSTANTS.PUBKEY_IN_PTR);
    view.set(digest32, ABI_CONSTANTS.DIGEST_IN_PTR);

    const beginRc = wasm.exports.ws_begin(profileId, 33, 32, 256, ABI_CONSTANTS.ATTEMPT_FLAG_PREHASH_CAP);
    assert.equal(beginRc, 0);

    const t0 = process.hrtime.bigint();
    const signRc = wasm.exports.ws_sign_once();
    const t1 = process.hrtime.bigint();
    assert.equal(signRc, 0);

    wasm.exports.ws_clear();
    wasm.lockOutReentry();
    view.fill(0);
    return Number(t1 - t0);
  };

  for (let i = 0; i < warmupCount; i += 1) {
    await runOnce(i % 2 === 0 ? secretLowHw : secretHighHw, i % 2 === 0 ? pubLowHw : pubHighHw);
  }

  const samplesA = [];
  const samplesB = [];
  for (let i = 0; i < samplesPerClass; i += 1) {
    if (i % 2 === 0) {
      samplesA.push(await runOnce(secretLowHw, pubLowHw));
      samplesB.push(await runOnce(secretHighHw, pubHighHw));
    } else {
      samplesB.push(await runOnce(secretHighHw, pubHighHw));
      samplesA.push(await runOnce(secretLowHw, pubLowHw));
    }
  }

  return computeRawAndCroppedStats(samplesA, samplesB);
}

function measureNodeLeakyControl(samplesPerClass, warmupCount) {
  const secretLowHw = new Uint8Array(32);
  secretLowHw[31] = 1;
  const secretHighHw = new Uint8Array(32).fill(0xff);
  secretHighHw[0] = 0x7f;
  const digest32 = new Uint8Array(32).fill(0x5a);

  let sink = 0;
  for (let i = 0; i < warmupCount; i += 1) {
    sink ^= leakyControlOperation(i % 2 === 0 ? secretLowHw : secretHighHw, digest32);
  }

  const samplesA = [];
  const samplesB = [];
  for (let i = 0; i < samplesPerClass; i += 1) {
    const t0 = process.hrtime.bigint();
    sink ^= leakyControlOperation(secretLowHw, digest32);
    const t1 = process.hrtime.bigint();
    samplesA.push(Number(t1 - t0));

    const t2 = process.hrtime.bigint();
    sink ^= leakyControlOperation(secretHighHw, digest32);
    const t3 = process.hrtime.bigint();
    samplesB.push(Number(t3 - t2));
  }
  return { stats: computeRawAndCroppedStats(samplesA, samplesB), sink };
}

async function loadPlaywright() {
  const miseCandidate = pathToFileURL(
    path.join(os.homedir(), ".local/share/mise/installs/playwright/latest/node_modules/playwright/index.mjs")
  ).href;
  const candidates = [process.env.PLAYWRIGHT_MODULE, "playwright", miseCandidate].filter(Boolean);
  for (const spec of candidates) {
    try {
      const mod = await import(spec);
      if (mod?.chromium) return mod;
      if (mod?.default?.chromium) return mod.default;
    } catch {
      // Try next candidate
    }
  }
  return null;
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

async function measureChromiumProfile(samplesPerClass, controlSamplesPerClass) {
  const pw = await loadPlaywright();
  if (!pw) {
    return {
      executed: false,
      reason: "playwright_unavailable",
    };
  }
  const cluster = await startSignerTestCluster();
  const browser = await launchChromium(pw);
  try {
    const chromiumVersion = browser.version();
    const context = await browser.newContext();
    const page = await context.newPage();

    // Capture exact HTTP bytes served to Chromium for `/test/timing_worker.mjs` (`R1-15`)
    // so the receipt binds the ACTUAL executed Dedicated Worker bytes & SHA-256!
    let servedWorkerSha256 = null;
    let servedWorkerByteLength = 0;
    const workerResponseBodies = [];
    context.on("response", (resp) => {
      try {
        const u = new URL(resp.url());
        if (u.pathname === MEASURED_TIMING_WORKER_URL && resp.status() === 200) {
          workerResponseBodies.push(
            resp.body().then((buf) => {
              servedWorkerSha256 = crypto.createHash("sha256").update(buf).digest("hex");
              servedWorkerByteLength = buf.byteLength;
            })
          );
        }
      } catch {
        // ignore non-HTTP responses
      }
    });

    await page.goto(`${cluster.signerOrigin}/web/signer.html`, { waitUntil: "networkidle" });
    await page.evaluate(() => window.__SELUNE_SIGNER__.ready);

    const secretLowHw = new Uint8Array(32);
    secretLowHw[31] = 1;
    const pubLowHw = Array.from(deriveSecp256k1PubkeyCompressed(secretLowHw));

    const secretHighHw = new Uint8Array(32).fill(0xff);
    secretHighHw[0] = 0x7f;
    const pubHighHw = Array.from(deriveSecp256k1PubkeyCompressed(secretHighHw));

    const browserRaw = await page.evaluate(
      async ({ bundleTag, pubA, pubB, targetN, controlN, workerUrl }) => {
        const workerRes = await new Promise((resolve, reject) => {
          const w = new Worker(workerUrl, { type: "module" });
          const timer = setTimeout(() => {
            w.terminate();
            reject(new Error("timing_worker timed out"));
          }, 120000);
          w.addEventListener("message", (ev) => {
            clearTimeout(timer);
            w.terminate();
            if (!ev.data || ev.data.ok !== true) {
              reject(new Error(ev.data?.error ?? "timing_worker failed"));
              return;
            }
            resolve(ev.data);
          });
          w.addEventListener("error", (ev) => {
            clearTimeout(timer);
            w.terminate();
            reject(new Error(String(ev?.message ?? "timing_worker error")));
          });
          w.postMessage({ bundleTag, pubA, pubB, targetN, controlN });
        });

        return {
          executionScope: workerRes.executionScope,
          measuredWorkerUrl: workerRes.measuredWorkerUrl,
          pageCrossOriginIsolated: Boolean(window.crossOriginIsolated),
          crossOriginIsolated: Boolean(window.crossOriginIsolated && workerRes.workerCrossOriginIsolated),
          workerCrossOriginIsolated: Boolean(workerRes.workerCrossOriginIsolated),
          isSecureContext: Boolean(window.isSecureContext && workerRes.workerIsSecureContext),
          originAgentCluster: typeof window.originAgentCluster === "boolean" ? window.originAgentCluster : null,
          userAgent: navigator.userAgent,
          pinnedModuleUrl: workerRes.pinnedModuleUrl,
          targetA: workerRes.targetA,
          targetB: workerRes.targetB,
          ctrlA: workerRes.ctrlA,
          ctrlB: workerRes.ctrlB,
          sink: workerRes.sink,
        };
      },
      {
        bundleTag: WORKER_ASSET_BUNDLE_TAG,
        pubA: pubLowHw,
        pubB: pubHighHw,
        targetN: samplesPerClass,
        controlN: controlSamplesPerClass,
        workerUrl: MEASURED_TIMING_WORKER_URL,
      }
    );
    await Promise.all(workerResponseBodies);

    const target = computeRawAndCroppedStats(browserRaw.targetA, browserRaw.targetB);
    const leakyControl = computeRawAndCroppedStats(browserRaw.ctrlA, browserRaw.ctrlB);
    await context.close();

    return {
      executed: true,
      browser: "chromium",
      executionScope: browserRaw.executionScope,
      measuredWorkerPath: MEASURED_TIMING_WORKER_REL_PATH,
      measuredWorkerUrl: browserRaw.measuredWorkerUrl,
      measuredWorkerSha256: servedWorkerSha256,
      measuredWorkerByteLength: servedWorkerByteLength,
      chromiumVersion,
      userAgent: browserRaw.userAgent,
      pageCrossOriginIsolated: browserRaw.pageCrossOriginIsolated,
      workerCrossOriginIsolated: browserRaw.workerCrossOriginIsolated,
      crossOriginIsolated: browserRaw.crossOriginIsolated,
      isSecureContext: browserRaw.isSecureContext,
      originAgentCluster: browserRaw.originAgentCluster,
      pinnedModuleUrl: browserRaw.pinnedModuleUrl,
      leakyControl: {
        detected: leakyControl.cropped.absT >= THRESHOLD_T && leakyControl.raw.absT >= THRESHOLD_T,
        ...leakyControl,
      },
      targetObservation: {
        withinThresholdRaw: target.raw.absT < THRESHOLD_T,
        withinThresholdCropped: target.cropped.absT < THRESHOLD_T,
        withinThreshold: target.cropped.absT < THRESHOLD_T,
        ...target,
      },
    };
  } finally {
    await browser.close();
    await cluster.close();
  }
}

export function validateScopedTimingReceipt(
  receipt,
  expected,
  policy = PINNED_SCOPED_TIMING_POLICY
) {
  const reasons = [];
  if (!receipt || typeof receipt !== "object") {
    return { admitted: false, reasons: ["missing_receipt"] };
  }
  if (receipt.evidenceLevel !== policy.evidenceLevel) {
    reasons.push(`invalid_evidence_level:${String(receipt.evidenceLevel)}`);
  }
  if (receipt.promotesToConstantTimeProof !== false) {
    reasons.push("cannot_promote_timing_to_ct_proof");
  }
  if (!receipt.artifact?.wasmSha256 || receipt.artifact.wasmSha256 !== expected.wasmSha256) {
    reasons.push("wasm_digest_mismatch");
  }
  if (
    !receipt.workerIdentity?.workerClosureSha256 ||
    receipt.workerIdentity.workerClosureSha256 !== expected.workerClosureSha256 ||
    receipt.workerIdentity.signingWorkerSha256 !== expected.signingWorkerSha256 ||
    receipt.workerIdentity.p256EnrollmentWorkerSha256 !== expected.p256EnrollmentWorkerSha256
  ) {
    reasons.push("worker_digest_mismatch");
  }
  // R1-15: Require exact identity binding of the ACTUAL measured Dedicated Worker bytes & SHA-256!
  if (
    !expected.measuredWorkerPath ||
    !expected.measuredWorkerSha256 ||
    !Number.isSafeInteger(expected.measuredWorkerByteLength) ||
    expected.measuredWorkerByteLength <= 0 ||
    receipt.workerIdentity?.measuredWorkerPath !== expected.measuredWorkerPath ||
    receipt.workerIdentity?.measuredWorkerPath !== policy.requiredMeasuredWorkerPath ||
    receipt.workerIdentity?.measuredWorkerSha256 !== expected.measuredWorkerSha256 ||
    receipt.workerIdentity?.measuredWorkerByteLength !== expected.measuredWorkerByteLength
  ) {
    reasons.push("measured_worker_digest_mismatch");
  }
  // Enforce externally pinned workload (NEVER trust receipt-chosen workload!)
  const w = receipt.workload;
  if (
    !w ||
    w.profile !== policy.workload.profile ||
    w.classA !== policy.workload.classA ||
    w.classB !== policy.workload.classB ||
    w.interleavedSampling !== policy.workload.interleavedSampling
  ) {
    reasons.push("workload_mismatch");
  }
  // Enforce externally pinned threshold, crop range, and minimum sample counts (`R1-15`)
  const sp = receipt.samplingPolicy;
  if (!sp || typeof sp !== "object") {
    reasons.push("missing_sampling_policy");
  } else {
    if (sp.welchTThreshold !== policy.welchTThreshold) {
      reasons.push("policy_threshold_mismatch");
    }
    if (
      !Array.isArray(sp.cropPercentileRange) ||
      sp.cropPercentileRange.length !== 2 ||
      sp.cropPercentileRange[0] !== policy.cropPercentileRange[0] ||
      sp.cropPercentileRange[1] !== policy.cropPercentileRange[1]
    ) {
      reasons.push("policy_crop_range_mismatch");
    }
    if (
      typeof sp.rawTargetSamplesPerClass !== "number" ||
      typeof sp.croppedTargetSamplesPerClass !== "number" ||
      sp.rawTargetSamplesPerClass < policy.minNodeRawTargetSamplesPerClass ||
      sp.croppedTargetSamplesPerClass < policy.minNodeCroppedTargetSamplesPerClass ||
      typeof sp.rawControlSamplesPerClass !== "number" ||
      typeof sp.croppedControlSamplesPerClass !== "number" ||
      sp.rawControlSamplesPerClass < policy.minNodeRawControlSamplesPerClass ||
      sp.croppedControlSamplesPerClass < policy.minNodeCroppedControlSamplesPerClass
    ) {
      reasons.push("insufficient_node_samples");
    }
    if (
      typeof sp.browserRawTargetSamplesPerClass !== "number" ||
      typeof sp.browserCroppedTargetSamplesPerClass !== "number" ||
      sp.browserRawTargetSamplesPerClass < policy.minBrowserRawTargetSamplesPerClass ||
      sp.browserCroppedTargetSamplesPerClass < policy.minBrowserCroppedTargetSamplesPerClass
    ) {
      reasons.push("insufficient_browser_samples");
    }
  }

  // Evaluate numeric Welch |t| against the EXTERNALLY PINNED threshold (not receipt.samplingPolicy!)
  const threshold = policy.welchTThreshold;
  const nodeLeakyRaw = receipt.leakyControl?.raw?.absT;
  const nodeLeakyCropped = receipt.leakyControl?.cropped?.absT;
  if (
    receipt.leakyControl?.detected !== true ||
    typeof nodeLeakyRaw !== "number" ||
    typeof nodeLeakyCropped !== "number" ||
    nodeLeakyRaw < threshold ||
    nodeLeakyCropped < threshold ||
    (receipt.leakyControl?.rawCountPerClass ?? 0) < policy.minNodeRawControlSamplesPerClass ||
    (receipt.leakyControl?.croppedCountPerClass ?? 0) < policy.minNodeCroppedControlSamplesPerClass
  ) {
    reasons.push("leaky_control_not_detected");
  }
  const nodeTargetCropped = receipt.targetObservation?.cropped?.absT;
  if (
    receipt.targetObservation?.withinThresholdCropped !== true ||
    typeof nodeTargetCropped !== "number" ||
    nodeTargetCropped >= threshold ||
    (receipt.targetObservation?.rawCountPerClass ?? 0) < policy.minNodeRawTargetSamplesPerClass ||
    (receipt.targetObservation?.croppedCountPerClass ?? 0) < policy.minNodeCroppedTargetSamplesPerClass
  ) {
    reasons.push("target_exceeds_threshold");
  }

  // Mandatory live browser execution check (`R1-15`): fail closed if missing or executed !== true!
  const bp = receipt.browserProfile;
  if (!bp || typeof bp !== "object" || bp.executed !== true) {
    reasons.push("browser_profile_not_executed");
  } else {
    if (bp.browser !== policy.requiredBrowser || typeof bp.chromiumVersion !== "string" || bp.chromiumVersion.length === 0) {
      reasons.push("browser_profile_identity_mismatch");
    }
    if (bp.executionScope !== policy.requiredBrowserExecutionScope) {
      reasons.push("browser_execution_scope_mismatch");
    }
    if (
      bp.measuredWorkerPath !== expected.measuredWorkerPath ||
      bp.measuredWorkerUrl !== policy.requiredMeasuredWorkerUrl ||
      bp.measuredWorkerSha256 !== expected.measuredWorkerSha256 ||
      bp.measuredWorkerByteLength !== expected.measuredWorkerByteLength
    ) {
      reasons.push("browser_measured_worker_identity_mismatch");
    }
    const expectedPinnedUrl = `/v/${expected.workerClosureTag ?? expected.workerClosureSha256}/src/wasm_loader.mjs`;
    if (bp.pinnedModuleUrl !== expectedPinnedUrl) {
      reasons.push("browser_pinned_module_url_mismatch");
    }
    if (bp.crossOriginIsolated !== true || bp.workerCrossOriginIsolated !== true || bp.isSecureContext !== true) {
      reasons.push("browser_not_cross_origin_isolated");
    }
    const bLeakyRaw = bp.leakyControl?.raw?.absT;
    const bLeakyCropped = bp.leakyControl?.cropped?.absT;
    if (
      bp.leakyControl?.detected !== true ||
      typeof bLeakyRaw !== "number" ||
      typeof bLeakyCropped !== "number" ||
      bLeakyRaw < threshold ||
      bLeakyCropped < threshold ||
      (bp.leakyControl?.rawCountPerClass ?? 0) < policy.minBrowserRawControlSamplesPerClass ||
      (bp.leakyControl?.croppedCountPerClass ?? 0) < policy.minBrowserCroppedControlSamplesPerClass
    ) {
      reasons.push("browser_leaky_control_not_detected");
    }
    const bTargetCropped = bp.targetObservation?.cropped?.absT;
    if (
      bp.targetObservation?.withinThresholdCropped !== true ||
      typeof bTargetCropped !== "number" ||
      bTargetCropped >= threshold ||
      (bp.targetObservation?.rawCountPerClass ?? 0) < policy.minBrowserRawTargetSamplesPerClass ||
      (bp.targetObservation?.croppedCountPerClass ?? 0) < policy.minBrowserCroppedTargetSamplesPerClass
    ) {
      reasons.push("browser_target_exceeds_threshold");
    }
  }

  const nb = receipt.nonUpgradableBoundaries;
  if (
    nb?.process_placement !== "NonUpgradableEvidence" ||
    nb?.erasure_beyond_observed_memory !== "NonUpgradableEvidence" ||
    nb?.whole_store_freshness !== "NonUpgradableEvidence" ||
    nb?.authenticator_semantics !== "NonUpgradableEvidence"
  ) {
    reasons.push("missing_permanent_non_upgradable_boundaries");
  }
  return { admitted: reasons.length === 0, reasons };
}

async function main() {
  const outIdx = process.argv.indexOf("--out");
  const extraOutPath = outIdx >= 0 && process.argv[outIdx + 1] ? path.resolve(process.argv[outIdx + 1]) : null;
  const skipBrowser = process.argv.includes("--node-only");

  const targetSamplesPerClass = Number(process.env.TIMING_TARGET_SAMPLES ?? 100);
  const controlSamplesPerClass = Number(process.env.TIMING_CONTROL_SAMPLES ?? 400);
  const browserTargetSamples = Number(process.env.TIMING_BROWSER_TARGET_SAMPLES ?? 60);
  const browserControlSamples = Number(process.env.TIMING_BROWSER_CONTROL_SAMPLES ?? 200);

  const closureCheck = verifyWorkerClosureCompleteness(WORKER_CLOSURE_ASSETS, PKG_ROOT);
  assert.equal(closureCheck.complete, true, `Worker closure incomplete: ${JSON.stringify(closureCheck)}`);
  const liveBundleSha256 = computeWorkerAssetBundleSha256();
  assert.equal(
    liveBundleSha256,
    WORKER_ASSET_BUNDLE_SHA256,
    `WORKER_ASSET_BUNDLE_SHA256 drift: live=${liveBundleSha256} pinned=${WORKER_ASSET_BUNDLE_SHA256}`
  );

  const measuredWorkerFull = path.join(PKG_ROOT, MEASURED_TIMING_WORKER_REL_PATH);
  const measuredWorkerBytes = fs.readFileSync(measuredWorkerFull);
  const measuredWorkerSha256 = crypto.createHash("sha256").update(measuredWorkerBytes).digest("hex");
  const measuredWorkerByteLength = measuredWorkerBytes.byteLength;

  const workerIdentity = {
    workerClosureAssetCount: WORKER_CLOSURE_ASSETS.length,
    workerClosureSha256: liveBundleSha256,
    workerClosureTag: WORKER_ASSET_BUNDLE_TAG,
    signingWorkerSha256: getStaticAssetSha256(path.join(PKG_ROOT, "src/signing_worker.mjs")),
    p256EnrollmentWorkerSha256: getStaticAssetSha256(path.join(PKG_ROOT, "src/p256_enrollment_worker.mjs")),
    signingCoreSha256: getStaticAssetSha256(path.join(PKG_ROOT, "src/signing_core.mjs")),
    measuredWorkerPath: MEASURED_TIMING_WORKER_REL_PATH,
    measuredWorkerSha256,
    measuredWorkerByteLength,
    closureComplete: closureCheck.complete,
  };

  console.log(
    `==> Running Scoped Welch t-test Timing Harness (artifact=${WASM_ARTIFACT_KIND}, wasm=${WASM_SHA256.slice(0, 16)}, closure=${WORKER_ASSET_BUNDLE_TAG})`
  );

  const leaky = measureNodeLeakyControl(controlSamplesPerClass, 50);
  const leakyDetected = leaky.stats.raw.absT >= THRESHOLD_T && leaky.stats.cropped.absT >= THRESHOLD_T;
  console.log(
    `  Node leaky control : raw |t|=${leaky.stats.raw.absT}, cropped |t|=${leaky.stats.cropped.absT} (n=${leaky.stats.rawCountPerClass}/${leaky.stats.croppedCountPerClass}) -> detected=${leakyDetected}`
  );
  assert.equal(
    leakyDetected,
    true,
    `Harness calibration FAILED: detectable leaky control did not cross |t| >= ${THRESHOLD_T}`
  );

  const targetStats = await measureNodeWasmTarget(targetSamplesPerClass, 12);
  console.log(
    `  Node Wasm target   : raw |t|=${targetStats.raw.absT}, cropped |t|=${targetStats.cropped.absT} (n=${targetStats.rawCountPerClass}/${targetStats.croppedCountPerClass})`
  );

  const browserProfile = skipBrowser
    ? { executed: false, reason: "skipped_by_flag" }
    : await measureChromiumProfile(browserTargetSamples, browserControlSamples);

  if (browserProfile.executed) {
    console.log(
      `  Chromium (${browserProfile.chromiumVersion}, COI=${browserProfile.crossOriginIsolated}): leaky cropped |t|=${browserProfile.leakyControl.cropped.absT} (detected=${browserProfile.leakyControl.detected}), target cropped |t|=${browserProfile.targetObservation.cropped.absT} (within=${browserProfile.targetObservation.withinThreshold})`
    );
    assert.equal(browserProfile.crossOriginIsolated, true, "Chromium timing run must be crossOriginIsolated");
    assert.equal(browserProfile.leakyControl.detected, true, "Chromium leaky positive control must be detected");
  }

  const receipt = {
    schema: "selune.wasm_signer.scoped_timing_receipt.v2",
    obligation: "WASM-SIGN-051",
    requirement: "V032-H-037",
    closureTarget: "openspec/changes/selune-wasm-signing/obligations.mars / WasmSign051ScopedBrowserTiming",
    evidenceLevel: "L0",
    promotesToConstantTimeProof: false,
    constantTimeClaimDisallowedReason:
      "Empirical browser/Wasm Welch t-test timing telemetry is L0 empirical evidence and cannot establish constant-time execution or exclude microarchitectural/JIT leakage (WASM-SIGN-030, WASM-SIGN-047, WASM-SIGN-051).",
    generatedAt: new Date().toISOString(),
    artifact: {
      artifactKind: WASM_ARTIFACT_KIND,
      wasmSha256: WASM_SHA256,
      wasmByteLength: WASM_BYTE_LENGTH,
      abiContract: "selune-wasm-signer-abi-v1",
    },
    workerIdentity,
    runtime: {
      node: process.version,
      v8: process.versions.v8,
      platform: os.platform(),
      arch: os.arch(),
      cpuModel: os.cpus()[0]?.model ?? "unknown",
    },
    workload: {
      profile: SigningProfile.Secp256k1Cip49Digest,
      classA: "low_hamming_weight_scalar_0x01",
      classB: "high_hamming_weight_scalar_0x7fff...ffff",
      interleavedSampling: true,
    },
    samplingPolicy: {
      welchTThreshold: THRESHOLD_T,
      cropPercentileRange: [CROP_LOW_PCT, CROP_HIGH_PCT],
      rawTargetSamplesPerClass: targetStats.rawCountPerClass,
      croppedTargetSamplesPerClass: targetStats.croppedCountPerClass,
      rawControlSamplesPerClass: leaky.stats.rawCountPerClass,
      croppedControlSamplesPerClass: leaky.stats.croppedCountPerClass,
      browserRawTargetSamplesPerClass: browserProfile.executed
        ? browserProfile.targetObservation.rawCountPerClass
        : 0,
      browserCroppedTargetSamplesPerClass: browserProfile.executed
        ? browserProfile.targetObservation.croppedCountPerClass
        : 0,
    },
    leakyControl: {
      description: "Intentional Hamming-weight-branching variable-time control proving harness sensitivity",
      detected: leakyDetected,
      ...leaky.stats,
      // Backwards-compatible summary fields (raw Welch t-test)
      nA: leaky.stats.raw.nA,
      nB: leaky.stats.raw.nB,
      welchT: leaky.stats.raw.welchT,
      absT: leaky.stats.raw.absT,
    },
    targetObservation: {
      withinThresholdRaw: targetStats.raw.absT < THRESHOLD_T,
      withinThresholdCropped: targetStats.cropped.absT < THRESHOLD_T,
      withinThresholdAtObservedSampleSize: targetStats.cropped.absT < THRESHOLD_T,
      ...targetStats,
      nA: targetStats.raw.nA,
      nB: targetStats.raw.nB,
      welchT: targetStats.raw.welchT,
      absT: targetStats.raw.absT,
    },
    browserProfile,
    nonUpgradableBoundaries: NON_UPGRADABLE_BOUNDARIES,
    permanentOpenBoundariesPreserved: [
      "WasmSign030BrowserTrustBoundaries",
      "WasmSign047ProcessPlacementBoundary",
      "WasmSign048ErasureBoundary",
      "WasmSign049WholeStoreFreshnessBoundary",
    ],
  };

  // Validate positive admission AND run explicit negative controls (`V032-H-037`, `R1-15`).
  const expected = {
    wasmSha256: WASM_SHA256,
    workerClosureSha256: liveBundleSha256,
    workerClosureTag: WORKER_ASSET_BUNDLE_TAG,
    signingWorkerSha256: workerIdentity.signingWorkerSha256,
    p256EnrollmentWorkerSha256: workerIdentity.p256EnrollmentWorkerSha256,
    measuredWorkerPath: MEASURED_TIMING_WORKER_REL_PATH,
    measuredWorkerSha256,
    measuredWorkerByteLength,
  };
  const positiveAdmission = validateScopedTimingReceipt(receipt, expected);
  const negWrongWorker = validateScopedTimingReceipt(
    { ...receipt, workerIdentity: { ...workerIdentity, workerClosureSha256: "0".repeat(64) } },
    expected
  );
  const negWrongMeasuredWorker = validateScopedTimingReceipt(
    { ...receipt, workerIdentity: { ...workerIdentity, measuredWorkerSha256: "f".repeat(64) } },
    expected
  );
  const negWrongServedWorker = validateScopedTimingReceipt(
    {
      ...receipt,
      browserProfile: { ...receipt.browserProfile, measuredWorkerSha256: "e".repeat(64) },
    },
    expected
  );
  const negMissedLeaky = validateScopedTimingReceipt(
    {
      ...receipt,
      leakyControl: { ...receipt.leakyControl, detected: false, cropped: { ...receipt.leakyControl.cropped, absT: 0.2 } },
    },
    expected
  );
  const negMissingWasm = validateScopedTimingReceipt(
    { ...receipt, artifact: { ...receipt.artifact, wasmSha256: "" } },
    expected
  );
  const negUnstableTarget = validateScopedTimingReceipt(
    {
      ...receipt,
      targetObservation: {
        ...receipt.targetObservation,
        withinThresholdCropped: false,
        cropped: { ...receipt.targetObservation.cropped, absT: 9.1 },
      },
    },
    expected
  );
  const negMissingBrowser = validateScopedTimingReceipt(
    { ...receipt, browserProfile: null },
    expected
  );
  const negBrowserNotExecuted = validateScopedTimingReceipt(
    { ...receipt, browserProfile: { executed: false, reason: "skipped" } },
    expected
  );
  const negWrongPolicyThreshold = validateScopedTimingReceipt(
    { ...receipt, samplingPolicy: { ...receipt.samplingPolicy, welchTThreshold: 999 } },
    expected
  );
  const negWrongWorkload = validateScopedTimingReceipt(
    { ...receipt, workload: { ...receipt.workload, profile: "OtherProfile" } },
    expected
  );
  const negInsufficientBrowserSamples = validateScopedTimingReceipt(
    { ...receipt, samplingPolicy: { ...receipt.samplingPolicy, browserRawTargetSamplesPerClass: 5 } },
    expected
  );
  const negPageScopeMismatch = validateScopedTimingReceipt(
    { ...receipt, browserProfile: { ...receipt.browserProfile, executionScope: "page_evaluate" } },
    expected
  );
  const negL1Evidence = validateScopedTimingReceipt(
    { ...receipt, evidenceLevel: "L1" },
    expected
  );

  assert.equal(negWrongWorker.admitted, false);
  assert.ok(negWrongWorker.reasons.includes("worker_digest_mismatch"));
  assert.equal(negWrongMeasuredWorker.admitted, false);
  assert.ok(negWrongMeasuredWorker.reasons.includes("measured_worker_digest_mismatch"));
  assert.equal(negWrongServedWorker.admitted, false);
  assert.ok(negWrongServedWorker.reasons.includes("browser_measured_worker_identity_mismatch"));
  assert.equal(negMissedLeaky.admitted, false);
  assert.ok(negMissedLeaky.reasons.includes("leaky_control_not_detected"));
  assert.equal(negMissingWasm.admitted, false);
  assert.ok(negMissingWasm.reasons.includes("wasm_digest_mismatch"));
  assert.equal(negUnstableTarget.admitted, false);
  assert.ok(negUnstableTarget.reasons.includes("target_exceeds_threshold"));
  assert.equal(negMissingBrowser.admitted, false);
  assert.ok(negMissingBrowser.reasons.includes("browser_profile_not_executed"));
  assert.equal(negBrowserNotExecuted.admitted, false);
  assert.ok(negBrowserNotExecuted.reasons.includes("browser_profile_not_executed"));
  assert.equal(negWrongPolicyThreshold.admitted, false);
  assert.ok(negWrongPolicyThreshold.reasons.includes("policy_threshold_mismatch"));
  assert.equal(negWrongWorkload.admitted, false);
  assert.ok(negWrongWorkload.reasons.includes("workload_mismatch"));
  assert.equal(negInsufficientBrowserSamples.admitted, false);
  assert.ok(negInsufficientBrowserSamples.reasons.includes("insufficient_browser_samples"));
  assert.equal(negPageScopeMismatch.admitted, false);
  assert.ok(negPageScopeMismatch.reasons.includes("browser_execution_scope_mismatch"));
  assert.equal(negL1Evidence.admitted, false);
  assert.ok(negL1Evidence.reasons.includes("invalid_evidence_level:L1"));

  receipt.admissionCheck = {
    admitted: positiveAdmission.admitted,
    reasons: positiveAdmission.reasons,
    negativeControls: {
      wrongWorkerDigestRejected: !negWrongWorker.admitted && negWrongWorker.reasons.includes("worker_digest_mismatch"),
      wrongMeasuredWorkerDigestRejected:
        !negWrongMeasuredWorker.admitted && negWrongMeasuredWorker.reasons.includes("measured_worker_digest_mismatch"),
      wrongServedWorkerDigestRejected:
        !negWrongServedWorker.admitted &&
        negWrongServedWorker.reasons.includes("browser_measured_worker_identity_mismatch"),
      missedLeakyControlRejected: !negMissedLeaky.admitted && negMissedLeaky.reasons.includes("leaky_control_not_detected"),
      missingWasmIdentityRejected: !negMissingWasm.admitted && negMissingWasm.reasons.includes("wasm_digest_mismatch"),
      unstableTargetRejected: !negUnstableTarget.admitted && negUnstableTarget.reasons.includes("target_exceeds_threshold"),
      missingBrowserProfileRejected: !negMissingBrowser.admitted && negMissingBrowser.reasons.includes("browser_profile_not_executed"),
      browserNotExecutedRejected: !negBrowserNotExecuted.admitted && negBrowserNotExecuted.reasons.includes("browser_profile_not_executed"),
      policyThresholdTamperRejected: !negWrongPolicyThreshold.admitted && negWrongPolicyThreshold.reasons.includes("policy_threshold_mismatch"),
      workloadMismatchRejected: !negWrongWorkload.admitted && negWrongWorkload.reasons.includes("workload_mismatch"),
      insufficientBrowserSamplesRejected: !negInsufficientBrowserSamples.admitted && negInsufficientBrowserSamples.reasons.includes("insufficient_browser_samples"),
      pageScopeMismatchRejected: !negPageScopeMismatch.admitted && negPageScopeMismatch.reasons.includes("browser_execution_scope_mismatch"),
      l1EvidenceLevelRejected: !negL1Evidence.admitted && negL1Evidence.reasons.includes("invalid_evidence_level:L1"),
    },
  };

  assert.equal(
    positiveAdmission.admitted,
    true,
    `Scoped timing receipt admission FAILED: ${JSON.stringify(positiveAdmission.reasons)}`
  );

  const jsonText = JSON.stringify(receipt, null, 2) + "\n";
  fs.mkdirSync(path.dirname(DEFAULT_RECEIPT_PATH), { recursive: true });
  fs.writeFileSync(DEFAULT_RECEIPT_PATH, jsonText, "utf8");
  console.log(`==> Wrote scoped timing receipt: ${path.relative(PKG_ROOT, DEFAULT_RECEIPT_PATH)}`);

  if (extraOutPath) {
    fs.mkdirSync(path.dirname(extraOutPath), { recursive: true });
    fs.writeFileSync(extraOutPath, jsonText, "utf8");
    console.log(`==> Wrote canonical v0.3.2 timing receipt: ${extraOutPath}`);
  }
  console.log("==> PASS: Scoped timing harness calibrated, browser+Node verified, negative controls enforced!");
}

if (process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href) {
  main().catch((err) => {
    console.error(err);
    process.exit(1);
  });
}
