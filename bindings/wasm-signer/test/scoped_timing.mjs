#!/usr/bin/env node
// Scoped Welch t-test Timing Harness with Exact Chromium Runtime Lock &
// Calibrated Minimal-Leak Sensitivity Ladder (`WASM-SIGN-051` / `SFC-011` / `SFC-030` / `SFC-021`).
//
// Dual-mode ES module:
//   - In Chromium DedicatedWorkerGlobalScope (`/test/scoped_timing.mjs`, loaded via
//     `new Worker("/test/scoped_timing.mjs", { type: "module" })` under strict
//     COOP/COEP/CORP/CSP isolation): executes the pinned production Wasm signer
//     (`ws_sign_once`), the preregistered target-injected stepped leak-calibration
//     ladder at the exact target sample count `n`, and the standalone positive control.
//   - In Node: pins and validates the approved Chromium executable & image manifest
//     (`chromium-runtime-lock.json`), runs Node + Chromium DedicatedWorkerGlobalScope
//     measurements, enforces `SFC-011`, `SFC-030`, and `SFC-021` admission rules, and
//     writes the L0 empirical timing receipt.
//
// Explicitly classifies all browser/Wasm timing telemetry as L0 empirical evidence
// (`promotesToConstantTimeProof: false`) and refuses any claim that narrows, closes,
// or upgrades permanent NonUpgradableEvidence boundaries (`WasmSign030/047/048/049`,
// `JasminSf023/024`, `A1-A5`, `InstA1-InstA5`).

const MEASURED_TIMING_WORKER_REL_PATH = "test/scoped_timing.mjs";
const MEASURED_TIMING_WORKER_URL = "/test/scoped_timing.mjs";
const THRESHOLD_T = 4.5;
const CROP_LOW_PCT = 5;
const CROP_HIGH_PCT = 95;
const HAMMING_WEIGHT_DELTA_BITS = 254; // 255 set bits (0x7f..ff) minus 1 set bit (0x00..01)

const SIGNING_PROFILE_SECP256K1_CIP49_DIGEST = "Secp256k1Cip49Digest";

export const PREREGISTERED_CALIBRATION_LADDER = Object.freeze([
  Object.freeze({ id: "step_2", workUnitsPerSetBit: 2, extraOpsDelta: HAMMING_WEIGHT_DELTA_BITS * 2 }),
  Object.freeze({ id: "step_4", workUnitsPerSetBit: 4, extraOpsDelta: HAMMING_WEIGHT_DELTA_BITS * 4 }),
  Object.freeze({ id: "step_8", workUnitsPerSetBit: 8, extraOpsDelta: HAMMING_WEIGHT_DELTA_BITS * 8 }),
  Object.freeze({ id: "step_16", workUnitsPerSetBit: 16, extraOpsDelta: HAMMING_WEIGHT_DELTA_BITS * 16 }),
  Object.freeze({ id: "step_32", workUnitsPerSetBit: 32, extraOpsDelta: HAMMING_WEIGHT_DELTA_BITS * 32 }),
  Object.freeze({ id: "step_64", workUnitsPerSetBit: 64, extraOpsDelta: HAMMING_WEIGHT_DELTA_BITS * 64 }),
  Object.freeze({ id: "step_128", workUnitsPerSetBit: 128, extraOpsDelta: HAMMING_WEIGHT_DELTA_BITS * 128 }),
]);

export const REQUIRED_NON_UPGRADABLE_BOUNDARY_KEYS = Object.freeze([
  "process_placement",
  "erasure_beyond_observed_memory",
  "whole_store_freshness",
  "browser_os_integrity",
  "signer_origin_assets",
  "webcrypto_handle_protection",
  "authenticator_semantics",
  "entropy_quality",
  "microarchitectural_leakage",
]);

export const REQUIRED_PERMANENT_OPEN_BOUNDARIES_PRESERVED = Object.freeze([
  "WasmSign030BrowserTrustBoundaries",
  "WasmSign047ProcessPlacementBoundary",
  "WasmSign048ErasureBoundary",
  "WasmSign049WholeStoreFreshnessBoundary",
]);

export const PERMANENT_NON_UPGRADABLE_ROWS = Object.freeze([
  "WasmSign030",
  "WasmSign030BrowserTrustBoundaries",
  "WasmSign047",
  "WasmSign047ProcessPlacementBoundary",
  "WasmSign048",
  "WasmSign048ErasureBoundary",
  "WasmSign049",
  "WasmSign049WholeStoreFreshnessBoundary",
  "WASM-SIGN-030",
  "WASM-SIGN-047",
  "WASM-SIGN-048",
  "WASM-SIGN-049",
  "JasminSf023",
  "JasminSf024",
  "NonUpgradableAssumptions",
  "A1",
  "A2",
  "A3",
  "A4",
  "A5",
  "InstA1",
  "InstA2",
  "InstA3",
  "InstA4",
  "InstA5",
]);

// Externally pinned admission policy (`SFC-011`, `SFC-030`, `SFC-021`):
// `validateScopedTimingReceipt` MUST enforce these exact policy invariants
// rather than trusting self-reported receipt booleans or policy fields.
export const PINNED_SCOPED_TIMING_POLICY = Object.freeze({
  evidenceLevel: "L0",
  promotesToConstantTimeProof: false,
  allowedObligation: "WASM-SIGN-051",
  requiredClosureTargetSubstring: "WasmSign051ScopedBrowserTiming",
  welchTThreshold: THRESHOLD_T,
  cropPercentileRange: Object.freeze([CROP_LOW_PCT, CROP_HIGH_PCT]),
  workload: Object.freeze({
    profile: SIGNING_PROFILE_SECP256K1_CIP49_DIGEST,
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
  requiredBrowserExecutionScope: "DedicatedWorkerGlobalScope",
  requiredBrowserExecutionScopeKind: "dedicated_worker",
  requiredMeasuredWorkerPath: MEASURED_TIMING_WORKER_REL_PATH,
  requiredMeasuredWorkerUrl: MEASURED_TIMING_WORKER_URL,
  requiredNodeTimerSource: "process.hrtime.bigint",
  requiredBrowserTimerSource: "DedicatedWorkerGlobalScope.performance.now",
  requiredAdmissionAuthority: Object.freeze({
    approverRole: "release_security_owner",
    refreshCadence: "every_chromium_build_change",
    mismatchPolicy: "unmeasured_no_prior_build_inheritance",
  }),
  calibration: Object.freeze({
    mode: "target_injected_planted_leak",
    ladder: PREREGISTERED_CALIBRATION_LADDER,
    ladderWorkUnitsPerSetBit: Object.freeze(PREREGISTERED_CALIBRATION_LADDER.map((r) => r.workUnitsPerSetBit)),
    preregisteredMinimumControlId: "step_64",
    preregisteredMinimumControlWorkUnitsPerSetBit: 64,
    passCriterion: "cropped.absT >= 4.5 && cropped.meanDiff_ns > 0 && cropped.welchT <= -4.5",
    requireExactTargetSampleCountMatch: true,
    grossControlAloneInsufficient: true,
  }),
  permanentProtectedRows: PERMANENT_NON_UPGRADABLE_ROWS,
  requiredNonUpgradableBoundaryKeys: REQUIRED_NON_UPGRADABLE_BOUNDARY_KEYS,
  requiredPermanentOpenBoundariesPreserved: REQUIRED_PERMANENT_OPEN_BOUNDARIES_PRESERVED,
});

const SHA256_HEX_RE = /^[0-9a-f]{64}$/;

// Shared intentionally variable-time Hamming-weight-branching leak primitive.
// Used both for standalone positive control and target-injected calibration rungs.
function leakyWorkOperation(secret32, digest32, workUnitsPerSetBit) {
  let acc = 0x12345678 | 0;
  for (let i = 0; i < secret32.length; i += 1) {
    let byte = secret32[i];
    for (let bit = 0; bit < 8; bit += 1) {
      if ((byte & 1) !== 0) {
        for (let k = 0; k < workUnitsPerSetBit; k += 1) {
          acc = (Math.imul(acc ^ digest32[(i + k) & 31], 0x9e3779b1) + k) | 0;
          acc = (acc ^ (acc >>> 13) ^ digest32[acc & 31]) | 0;
        }
      }
      byte >>>= 1;
    }
  }
  return acc;
}

let NODE_DEPS = null;

export function computeRawSamplesSha256(samplesA, samplesB) {
  if (!NODE_DEPS) return null;
  const canonical = JSON.stringify({ a: samplesA, b: samplesB });
  return NODE_DEPS.crypto.createHash("sha256").update(canonical).digest("hex");
}

function assertValidTimingSamples(samples, label) {
  if (!Array.isArray(samples) || samples.length < 2) {
    throw new Error(`${label} requires an array of >= 2 finite nonnegative timing samples`);
  }
  for (let i = 0; i < samples.length; i += 1) {
    const x = samples[i];
    if (typeof x !== "number" || !Number.isFinite(x) || x < 0) {
      throw new Error(`${label}[${i}] must be a finite nonnegative number, got ${String(x)}`);
    }
  }
}

export function welchTTest(samplesA, samplesB, threshold = THRESHOLD_T) {
  assertValidTimingSamples(samplesA, "samplesA");
  assertValidTimingSamples(samplesB, "samplesB");
  if (typeof threshold !== "number" || !Number.isFinite(threshold) || threshold <= 0) {
    throw new Error(`welchTTest requires finite positive threshold, got ${String(threshold)}`);
  }
  const nA = samplesA.length;
  const nB = samplesB.length;
  const meanA = samplesA.reduce((s, x) => s + x, 0) / nA;
  const meanB = samplesB.reduce((s, x) => s + x, 0) / nB;
  const varA = samplesA.reduce((s, x) => s + (x - meanA) ** 2, 0) / (nA - 1);
  const varB = samplesB.reduce((s, x) => s + (x - meanB) ** 2, 0) / (nB - 1);
  const se = Math.sqrt(varA / nA + varB / nB);
  const meanDiff = meanB - meanA; // positive when high-HW class B is slower than low-HW class A
  const t = se === 0 ? 0 : (meanA - meanB) / se;
  return {
    nA,
    nB,
    meanA_ns: Math.round(meanA),
    meanB_ns: Math.round(meanB),
    meanDiff_ns: Math.round(meanDiff),
    stdA_ns: Math.round(Math.sqrt(varA)),
    stdB_ns: Math.round(Math.sqrt(varB)),
    se_ns: Math.round(se),
    ci95Low_ns: Math.round(meanDiff - 1.96 * se),
    ci95High_ns: Math.round(meanDiff + 1.96 * se),
    theoreticalMdeAtThreshold_ns: Math.round(threshold * se),
    welchT: Number(t.toFixed(4)),
    absT: Number(Math.abs(t).toFixed(4)),
  };
}

export function cropPercentiles(samples, lowPct = CROP_LOW_PCT, highPct = CROP_HIGH_PCT) {
  const sorted = [...samples].sort((a, b) => a - b);
  const loIdx = Math.floor((sorted.length * lowPct) / 100);
  const hiIdx = Math.ceil((sorted.length * highPct) / 100);
  return sorted.slice(loIdx, Math.max(loIdx + 2, hiIdx));
}

export function computeRawAndCroppedStats(
  samplesA,
  samplesB,
  threshold = THRESHOLD_T,
  cropRange = [CROP_LOW_PCT, CROP_HIGH_PCT]
) {
  assertValidTimingSamples(samplesA, "samplesA");
  assertValidTimingSamples(samplesB, "samplesB");
  if (samplesA.length !== samplesB.length) {
    throw new Error(`Paired timing classes must have equal sample counts (nA=${samplesA.length}, nB=${samplesB.length})`);
  }
  const raw = welchTTest(samplesA, samplesB, threshold);
  const croppedA = cropPercentiles(samplesA, cropRange[0], cropRange[1]);
  const croppedB = cropPercentiles(samplesB, cropRange[0], cropRange[1]);
  const cropped = welchTTest(croppedA, croppedB, threshold);
  const rawSamplesNs = {
    a: [...samplesA],
    b: [...samplesB],
  };
  const rawSamplesSha256 = computeRawSamplesSha256(rawSamplesNs.a, rawSamplesNs.b);
  return {
    rawCountPerClass: samplesA.length,
    croppedCountPerClass: Math.min(croppedA.length, croppedB.length),
    rawSamplesNs,
    ...(rawSamplesSha256 ? { rawSamplesSha256 } : {}),
    raw,
    cropped,
  };
}

function isCalibrationRungDetected(croppedStats, threshold = THRESHOLD_T) {
  if (!croppedStats || typeof croppedStats !== "object") return false;
  return (
    typeof croppedStats.absT === "number" &&
    Number.isFinite(croppedStats.absT) &&
    typeof croppedStats.welchT === "number" &&
    Number.isFinite(croppedStats.welchT) &&
    typeof croppedStats.meanDiff_ns === "number" &&
    Number.isFinite(croppedStats.meanDiff_ns) &&
    croppedStats.absT >= threshold &&
    croppedStats.meanDiff_ns > 0 &&
    croppedStats.welchT <= -threshold
  );
}

// Compute smallest monotonically detected rung (where that rung AND every larger
// rung in the preregistered ladder are detected in the expected positive-delay direction).
function findSmallestMonotonicDetectedRung(rungs, threshold = THRESHOLD_T) {
  if (!Array.isArray(rungs) || rungs.length === 0) return null;
  let smallest = null;
  for (let i = rungs.length - 1; i >= 0; i -= 1) {
    const rung = rungs[i];
    if (isCalibrationRungDetected(rung?.cropped, threshold)) {
      smallest = rung;
    } else {
      break;
    }
  }
  return smallest;
}

export function evaluateCalibrationLadder({
  rungSamplesByUnits,
  targetObservation,
  timerSource,
  measuredTimerMinStep_ns,
  policy = PINNED_SCOPED_TIMING_POLICY,
}) {
  const threshold = policy.welchTThreshold;
  const ladderSpec = policy.calibration.ladder;
  const rungs = ladderSpec.map((spec) => {
    const pair = rungSamplesByUnits[spec.workUnitsPerSetBit] ?? rungSamplesByUnits[String(spec.workUnitsPerSetBit)];
    if (!pair || !Array.isArray(pair.a) || !Array.isArray(pair.b)) {
      throw new Error(`Missing calibration ladder samples for ${spec.id} (units=${spec.workUnitsPerSetBit})`);
    }
    const stats = computeRawAndCroppedStats(pair.a, pair.b, threshold);
    const directionalSignOk = stats.cropped.meanDiff_ns > 0 && stats.cropped.welchT < 0;
    const detected = isCalibrationRungDetected(stats.cropped, threshold);
    return {
      id: spec.id,
      workUnitsPerSetBit: spec.workUnitsPerSetBit,
      extraOpsDelta: spec.extraOpsDelta,
      detected,
      directionalSignOk,
      ...stats,
    };
  });

  const minControlUnits = policy.calibration.preregisteredMinimumControlWorkUnitsPerSetBit;
  const minControlId = policy.calibration.preregisteredMinimumControlId;
  const smallestMonotonic = findSmallestMonotonicDetectedRung(rungs, threshold);

  // Every rung at or above the preregistered minimum control must be detected.
  const requiredRungs = rungs.filter((r) => r.workUnitsPerSetBit >= minControlUnits);
  const failedRequiredRung = requiredRungs.find((r) => !r.detected) ?? null;
  const minimumControlDetected = requiredRungs.length > 0 && failedRequiredRung === null;

  const targetBaselineMean_ns = Math.round(
    (targetObservation.cropped.meanA_ns + targetObservation.cropped.meanB_ns) / 2
  );
  const targetAnalyticalMde_ns = targetObservation.cropped.theoreticalMdeAtThreshold_ns;

  let minimumDetectableEffect = null;
  if (smallestMonotonic) {
    const relativeToTargetMeanPct =
      targetBaselineMean_ns > 0
        ? Number(((smallestMonotonic.cropped.meanDiff_ns / targetBaselineMean_ns) * 100).toFixed(2))
        : null;
    minimumDetectableEffect = {
      smallestDetectedStepId: smallestMonotonic.id,
      workUnitsPerSetBit: smallestMonotonic.workUnitsPerSetBit,
      extraOpsDelta: smallestMonotonic.extraOpsDelta,
      observedMeanDiff_ns: smallestMonotonic.cropped.meanDiff_ns,
      uncertaintySe_ns: smallestMonotonic.cropped.se_ns,
      ci95Low_ns: smallestMonotonic.cropped.ci95Low_ns,
      ci95High_ns: smallestMonotonic.cropped.ci95High_ns,
      croppedAbsT: smallestMonotonic.cropped.absT,
      targetAnalyticalMde_ns,
      targetBaselineMean_ns,
      relativeToTargetMeanPct,
      meetsPreregisteredMinimum:
        minimumControlDetected && smallestMonotonic.workUnitsPerSetBit <= minControlUnits,
    };
  }

  return {
    mode: policy.calibration.mode,
    timerSource,
    measuredTimerMinStep_ns,
    sampleCountPerClass: targetObservation.rawCountPerClass,
    croppedCountPerClass: targetObservation.croppedCountPerClass,
    welchTThreshold: threshold,
    cropPercentileRange: [...policy.cropPercentileRange],
    passCriterion: policy.calibration.passCriterion,
    preregisteredLadderIds: ladderSpec.map((r) => r.id),
    preregisteredMinimumControlId: minControlId,
    preregisteredMinimumControlWorkUnitsPerSetBit: minControlUnits,
    rungs,
    minimumControlDetected,
    minimumDetectableEffect,
    failureReason: minimumControlDetected
      ? null
      : `preregistered_minimum_control_survived:${failedRequiredRung?.id ?? minControlId}`,
  };
}

// ============================================================================
// BROWSER DEDICATED WORKER ENTRYPOINT (`DedicatedWorkerGlobalScope` ONLY)
// ============================================================================
const IS_DEDICATED_WORKER =
  typeof DedicatedWorkerGlobalScope !== "undefined" &&
  typeof self !== "undefined" &&
  self instanceof DedicatedWorkerGlobalScope &&
  typeof window === "undefined";

if (IS_DEDICATED_WORKER) {
  self.addEventListener("message", async (ev) => {
    const {
      bundleTag,
      pubA,
      pubB,
      targetN,
      controlN,
      ladderWorkUnits = PINNED_SCOPED_TIMING_POLICY.calibration.ladderWorkUnitsPerSetBit,
    } = ev.data ?? {};
    try {
      if (
        typeof DedicatedWorkerGlobalScope === "undefined" ||
        !(self instanceof DedicatedWorkerGlobalScope) ||
        self.constructor?.name !== "DedicatedWorkerGlobalScope" ||
        typeof window !== "undefined"
      ) {
        throw new Error("Refusing timing run outside DedicatedWorkerGlobalScope");
      }

      const modUrl = `/v/${bundleTag}/src/wasm_loader.mjs`;
      const typesUrl = `/v/${bundleTag}/src/types.mjs`;
      const { instantiatePinnedWasmSigner } = await import(modUrl);
      const { ABI_CONSTANTS, ProfileId, SigningProfile } = await import(typesUrl);

      // Measure actual positive timer step inside this DedicatedWorkerGlobalScope
      let minTickMs = Number.POSITIVE_INFINITY;
      let prevNow = performance.now();
      let positiveTicks = 0;
      for (let i = 0; i < 100000 && positiveTicks < 40; i += 1) {
        const curNow = performance.now();
        if (curNow > prevNow) {
          const delta = curNow - prevNow;
          if (delta < minTickMs) minTickMs = delta;
          prevNow = curNow;
          positiveTicks += 1;
        }
      }
      const measuredTimerMinStep_ns = Number.isFinite(minTickMs) ? Math.round(minTickMs * 1e6) : 0;

      const secA = new Uint8Array(32);
      secA[31] = 1;
      const secB = new Uint8Array(32).fill(0xff);
      secB[0] = 0x7f;
      const pkA = new Uint8Array(pubA);
      const pkB = new Uint8Array(pubB);
      const dig = new Uint8Array(32).fill(0x5a);
      const profileId = ProfileId[SigningProfile.Secp256k1Cip49Digest];

      let sink = 0;
      const runSignWithPlantedLeak = async (sec, pk, plantedUnits) => {
        const w = await instantiatePinnedWasmSigner();
        const view = w.assertActive();
        const ent = new Uint8Array(ABI_CONSTANTS.ENTROPY_LEN);
        self.crypto.getRandomValues(ent);
        for (let i = 0; i < 256; i += 32) ent[i] |= 1;
        view.set(sec, ABI_CONSTANTS.SECRET_KEY_PTR);
        view.set(ent, ABI_CONSTANTS.ENTROPY_PTR);
        view.set(pk, ABI_CONSTANTS.PUBKEY_IN_PTR);
        view.set(dig, ABI_CONSTANTS.DIGEST_IN_PTR);
        const brc = w.exports.ws_begin(profileId, 33, 32, 256, ABI_CONSTANTS.ATTEMPT_FLAG_PREHASH_CAP);
        if (brc !== 0) throw new Error(`ws_begin failed: ${brc}`);
        const t0 = performance.now();
        const src = w.exports.ws_sign_once();
        if (plantedUnits > 0) {
          sink = (sink + leakyWorkOperation(sec, dig, plantedUnits)) | 0;
        }
        const t1 = performance.now();
        if (src !== 0) throw new Error(`ws_sign_once failed: ${src}`);
        w.exports.ws_clear();
        w.lockOutReentry();
        view.fill(0);
        return Math.round((t1 - t0) * 1e6); // ns
      };

      const measureInterleavedTargetPair = async (count, plantedUnits) => {
        const a = [];
        const b = [];
        for (let i = 0; i < count; i += 1) {
          if (i % 2 === 0) {
            a.push(await runSignWithPlantedLeak(secA, pkA, plantedUnits));
            b.push(await runSignWithPlantedLeak(secB, pkB, plantedUnits));
          } else {
            b.push(await runSignWithPlantedLeak(secB, pkB, plantedUnits));
            a.push(await runSignWithPlantedLeak(secA, pkA, plantedUnits));
          }
        }
        return { a, b };
      };

      // Warmup real Wasm signing path inside DedicatedWorkerGlobalScope to steady-state JIT tier
      for (let i = 0; i < 40; i += 1) {
        await runSignWithPlantedLeak(i % 2 === 0 ? secA : secB, i % 2 === 0 ? pkA : pkB, 0);
      }

      // 1. Measure real MoonBit Wasm target (`ws_sign_once`, zero planted leak)
      const targetPair = await measureInterleavedTargetPair(targetN, 0);

      // 2. Measure preregistered stepped target-injected calibration ladder at exact targetN
      const ladderSamples = {};
      for (const units of ladderWorkUnits) {
        // Brief per-rung JIT warmup for the planted leak branch
        for (let i = 0; i < 4; i += 1) {
          sink ^= leakyWorkOperation(i % 2 === 0 ? secA : secB, dig, units);
        }
        ladderSamples[String(units)] = await measureInterleavedTargetPair(targetN, units);
      }

      // 3. Measure standalone gross leaky control at controlN (>= 200 raw / 160 cropped)
      for (let i = 0; i < 20; i += 1) {
        sink ^= leakyWorkOperation(i % 2 === 0 ? secA : secB, dig, 256);
      }
      const ctrlA = [];
      const ctrlB = [];
      for (let i = 0; i < controlN; i += 1) {
        if (i % 2 === 0) {
          const t0 = performance.now();
          sink ^= leakyWorkOperation(secA, dig, 256);
          const t1 = performance.now();
          ctrlA.push(Math.round((t1 - t0) * 1e6));
          const t2 = performance.now();
          sink ^= leakyWorkOperation(secB, dig, 256);
          const t3 = performance.now();
          ctrlB.push(Math.round((t3 - t2) * 1e6));
        } else {
          const t2 = performance.now();
          sink ^= leakyWorkOperation(secB, dig, 256);
          const t3 = performance.now();
          ctrlB.push(Math.round((t3 - t2) * 1e6));
          const t0 = performance.now();
          sink ^= leakyWorkOperation(secA, dig, 256);
          const t1 = performance.now();
          ctrlA.push(Math.round((t1 - t0) * 1e6));
        }
      }

      self.postMessage({
        ok: true,
        executionScope: "DedicatedWorkerGlobalScope",
        executionScopeKind: "dedicated_worker",
        globalScopeClass: self.constructor.name,
        isDedicatedWorkerGlobalScope: true,
        windowUndefinedInWorker: typeof window === "undefined",
        measuredWorkerUrl: new URL(self.location.href).pathname,
        workerCrossOriginIsolated: Boolean(self.crossOriginIsolated),
        workerIsSecureContext: Boolean(self.isSecureContext),
        timerSource: "DedicatedWorkerGlobalScope.performance.now",
        measuredTimerMinStep_ns,
        pinnedModuleUrl: modUrl,
        targetA: targetPair.a,
        targetB: targetPair.b,
        ladderSamples,
        ctrlA,
        ctrlB,
        sink,
      });
    } catch (err) {
      self.postMessage({
        ok: false,
        error: String(err?.message ?? err),
      });
    }
  });
}

// ============================================================================
// PURE VALIDATORS (Usable in both Node and unit tests without side effects)
// ============================================================================

function isNonEmptyString(value) {
  return typeof value === "string" && value.trim().length > 0;
}

function isSha256Hex(value) {
  return typeof value === "string" && SHA256_HEX_RE.test(value);
}

function isPositiveSafeInt(value) {
  return typeof value === "number" && Number.isSafeInteger(value) && value > 0;
}

function isFiniteNumber(value) {
  return typeof value === "number" && Number.isFinite(value);
}

function isFiniteNonNegativeNumber(value) {
  return typeof value === "number" && Number.isFinite(value) && value >= 0;
}

function canonicalizeLockValue(val) {
  if (val === null || typeof val !== "object") return val;
  if (Array.isArray(val)) return val.map(canonicalizeLockValue);
  const out = Object.create(null);
  for (const key of Object.keys(val).sort()) {
    Object.defineProperty(out, key, {
      value: canonicalizeLockValue(val[key]),
      enumerable: true,
      writable: true,
      configurable: true,
    });
  }
  return out;
}

function canonicalizeLockJson(lockObj) {
  return JSON.stringify(canonicalizeLockValue(lockObj));
}

const WELCH_STAT_FIELDS = [
  "nA",
  "nB",
  "meanA_ns",
  "meanB_ns",
  "meanDiff_ns",
  "stdA_ns",
  "stdB_ns",
  "se_ns",
  "ci95Low_ns",
  "ci95High_ns",
  "theoreticalMdeAtThreshold_ns",
  "welchT",
  "absT",
];

function isValidWelchStatsObject(stats) {
  if (!stats || typeof stats !== "object" || Array.isArray(stats)) return false;
  if (!isPositiveSafeInt(stats.nA) || !isPositiveSafeInt(stats.nB)) return false;
  if (
    !isFiniteNonNegativeNumber(stats.meanA_ns) ||
    !isFiniteNonNegativeNumber(stats.meanB_ns) ||
    !isFiniteNonNegativeNumber(stats.stdA_ns) ||
    !isFiniteNonNegativeNumber(stats.stdB_ns) ||
    !isFiniteNonNegativeNumber(stats.se_ns) ||
    !isFiniteNonNegativeNumber(stats.theoreticalMdeAtThreshold_ns) ||
    !isFiniteNonNegativeNumber(stats.absT)
  ) {
    return false;
  }
  if (
    !isFiniteNumber(stats.meanDiff_ns) ||
    !isFiniteNumber(stats.ci95Low_ns) ||
    !isFiniteNumber(stats.ci95High_ns) ||
    !isFiniteNumber(stats.welchT)
  ) {
    return false;
  }
  return true;
}

function welchStatsMatchExact(reported, recomputed) {
  for (const field of WELCH_STAT_FIELDS) {
    if (reported[field] !== recomputed[field]) {
      return false;
    }
  }
  return true;
}

function validateSamplesAndRecompute({
  block,
  label,
  threshold,
  cropRange,
  reasons,
}) {
  if (!block || typeof block !== "object" || Array.isArray(block)) {
    reasons.push(`${label}_missing`);
    return { valid: false, recomputed: null };
  }
  let valid = true;
  if (!isPositiveSafeInt(block.rawCountPerClass) || !isPositiveSafeInt(block.croppedCountPerClass)) {
    reasons.push(`${label}_invalid_sample_counts`);
    valid = false;
  }
  if (!isValidWelchStatsObject(block.raw) || !isValidWelchStatsObject(block.cropped)) {
    reasons.push(`${label}_nonfinite_or_invalid_stats`);
    valid = false;
  }
  if (
    (block.nA !== undefined && (!isPositiveSafeInt(block.nA) || block.nA !== block.raw?.nA)) ||
    (block.nB !== undefined && (!isPositiveSafeInt(block.nB) || block.nB !== block.raw?.nB)) ||
    (block.welchT !== undefined && (!isFiniteNumber(block.welchT) || block.welchT !== block.raw?.welchT)) ||
    (block.absT !== undefined && (!isFiniteNonNegativeNumber(block.absT) || block.absT !== block.raw?.absT))
  ) {
    reasons.push(`${label}_summary_sample_mismatch`);
    valid = false;
  }

  const rawSamples = block.rawSamplesNs;
  if (!rawSamples || typeof rawSamples !== "object" || !Array.isArray(rawSamples.a) || !Array.isArray(rawSamples.b)) {
    reasons.push(`${label}_raw_samples_missing`);
    return { valid: false, recomputed: null };
  }
  const { a, b } = rawSamples;
  if (a.length < 2 || b.length < 2 || a.length !== b.length) {
    reasons.push(`${label}_raw_samples_invalid`);
    return { valid: false, recomputed: null };
  }
  for (let i = 0; i < a.length; i += 1) {
    if (!isFiniteNonNegativeNumber(a[i]) || !isFiniteNonNegativeNumber(b[i])) {
      reasons.push(`${label}_raw_samples_invalid`);
      return { valid: false, recomputed: null };
    }
  }

  if (NODE_DEPS) {
    const expectedSha = computeRawSamplesSha256(a, b);
    if (!isSha256Hex(block.rawSamplesSha256) || block.rawSamplesSha256 !== expectedSha) {
      reasons.push(`${label}_raw_samples_digest_mismatch`);
      valid = false;
    }
  } else if (block.rawSamplesSha256 !== undefined && !isSha256Hex(block.rawSamplesSha256)) {
    reasons.push(`${label}_raw_samples_digest_mismatch`);
    valid = false;
  }

  const recomputed = computeRawAndCroppedStats(a, b, threshold, cropRange);
  if (
    block.rawCountPerClass !== recomputed.rawCountPerClass ||
    block.croppedCountPerClass !== recomputed.croppedCountPerClass ||
    !isValidWelchStatsObject(block.raw) ||
    !isValidWelchStatsObject(block.cropped) ||
    !welchStatsMatchExact(block.raw, recomputed.raw) ||
    !welchStatsMatchExact(block.cropped, recomputed.cropped)
  ) {
    reasons.push(`${label}_summary_sample_mismatch`);
    valid = false;
  }
  return { valid, recomputed };
}

function sameStringArray(a, b) {
  if (!Array.isArray(a) || !Array.isArray(b) || a.length !== b.length) return false;
  for (let i = 0; i < a.length; i += 1) {
    if (a[i] !== b[i]) return false;
  }
  return true;
}

function textNamesProtectedPermanentRow(value, protectedRows = PERMANENT_NON_UPGRADABLE_ROWS) {
  if (value === null || value === undefined) return [];
  const strings = [];
  if (typeof value === "string") {
    strings.push(value);
  } else if (Array.isArray(value)) {
    for (const item of value) {
      if (typeof item === "string") strings.push(item);
      else if (item && typeof item === "object") strings.push(JSON.stringify(item));
    }
  } else if (typeof value === "object") {
    strings.push(JSON.stringify(value));
  }
  const hits = new Set();
  for (const text of strings) {
    for (const row of protectedRows) {
      // Exact token boundary match for short identifiers like A1-A5 / InstA1-InstA5
      const escaped = row.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
      const re = new RegExp(`(^|[^A-Za-z0-9_])${escaped}([^A-Za-z0-9_]|$)`, "i");
      if (re.test(text)) {
        hits.add(row);
      }
    }
  }
  return [...hits];
}

export function validateChromiumRuntimeLock(lock, policy = PINNED_SCOPED_TIMING_POLICY) {
  const reasons = [];
  if (!lock || typeof lock !== "object") {
    return { valid: false, reasons: ["missing_chromium_runtime_lock"] };
  }
  if (lock.schema !== "selune.wasm_signer.chromium_runtime_lock.v1") {
    reasons.push("chromium_lock_schema_mismatch");
  }
  if (lock.evidenceLevel !== policy.evidenceLevel || lock.promotesToConstantTimeProof !== false) {
    reasons.push("chromium_lock_evidence_policy_mismatch");
  }

  const auth = lock.admissionAuthority;
  if (
    !auth ||
    auth.approverRole !== policy.requiredAdmissionAuthority.approverRole ||
    auth.refreshCadence !== policy.requiredAdmissionAuthority.refreshCadence ||
    auth.mismatchPolicy !== policy.requiredAdmissionAuthority.mismatchPolicy ||
    !isNonEmptyString(auth.ownerDecisionRef)
  ) {
    reasons.push("chromium_lock_admission_authority_invalid");
  }

  const hp = lock.hostPlatform;
  if (!hp || !isNonEmptyString(hp.platform) || !isNonEmptyString(hp.arch)) {
    reasons.push("chromium_lock_host_platform_invalid");
  }

  const ch = lock.chromium;
  if (
    !ch ||
    ch.browser !== policy.requiredBrowser ||
    !isNonEmptyString(ch.chromiumVersion) ||
    !isNonEmptyString(ch.chromiumProduct) ||
    !isNonEmptyString(ch.chromiumRevision) ||
    !isNonEmptyString(ch.chromiumV8Version) ||
    !isNonEmptyString(ch.executablePath) ||
    !isSha256Hex(ch.executableSha256) ||
    !Number.isSafeInteger(ch.executableByteLength) ||
    ch.executableByteLength <= 0 ||
    !isSha256Hex(ch.imageManifestSha256) ||
    !Array.isArray(ch.imageFiles) ||
    ch.imageFiles.length === 0 ||
    !ch.launchSettings ||
    ch.launchSettings.headless !== true ||
    !Array.isArray(ch.launchSettings.args)
  ) {
    reasons.push("chromium_lock_binary_pin_invalid");
  }

  const es = lock.executionScope;
  if (
    !es ||
    es.scopeKind !== policy.requiredBrowserExecutionScopeKind ||
    es.globalScopeClass !== policy.requiredBrowserExecutionScope ||
    es.requireCrossOriginIsolated !== true ||
    es.requireSecureContext !== true ||
    es.timerSource !== policy.requiredBrowserTimerSource
  ) {
    reasons.push("chromium_lock_execution_scope_invalid");
  }

  const dwa = lock.dedicatedWorkerAsset;
  if (
    !dwa ||
    dwa.measuredWorkerPath !== policy.requiredMeasuredWorkerPath ||
    dwa.measuredWorkerUrl !== policy.requiredMeasuredWorkerUrl ||
    !isSha256Hex(dwa.measuredWorkerSha256) ||
    !Number.isSafeInteger(dwa.measuredWorkerByteLength) ||
    dwa.measuredWorkerByteLength <= 0 ||
    !isSha256Hex(dwa.signingWorkerSha256)
  ) {
    reasons.push("chromium_lock_worker_asset_pin_invalid");
  }

  const cal = lock.calibrationPolicy;
  if (
    !cal ||
    cal.welchTThreshold !== policy.welchTThreshold ||
    !Array.isArray(cal.cropPercentileRange) ||
    cal.cropPercentileRange.length !== 2 ||
    cal.cropPercentileRange[0] !== policy.cropPercentileRange[0] ||
    cal.cropPercentileRange[1] !== policy.cropPercentileRange[1] ||
    cal.mode !== policy.calibration.mode ||
    !Array.isArray(cal.ladderWorkUnitsPerSetBit) ||
    cal.ladderWorkUnitsPerSetBit.length !== policy.calibration.ladderWorkUnitsPerSetBit.length ||
    cal.ladderWorkUnitsPerSetBit.some((v, idx) => v !== policy.calibration.ladderWorkUnitsPerSetBit[idx]) ||
    cal.preregisteredMinimumControlId !== policy.calibration.preregisteredMinimumControlId ||
    cal.preregisteredMinimumControlWorkUnitsPerSetBit !== policy.calibration.preregisteredMinimumControlWorkUnitsPerSetBit ||
    cal.requireExactTargetSampleCountMatch !== true ||
    cal.grossControlAloneInsufficient !== true
  ) {
    reasons.push("chromium_lock_calibration_policy_invalid");
  }

  return { valid: reasons.length === 0, reasons };
}

function validateCalibrationLadderSection({
  ladder,
  targetObservation,
  expectedTimerSource,
  prefix,
  policy,
  reasons,
}) {
  if (!ladder || typeof ladder !== "object") {
    reasons.push(`${prefix}_calibration_ladder_missing`);
    return;
  }
  const threshold = policy.welchTThreshold;
  const calPolicy = policy.calibration;

  if (ladder.mode !== calPolicy.mode) {
    reasons.push(`${prefix}_calibration_mode_mismatch`);
  }
  if (ladder.timerSource !== expectedTimerSource) {
    reasons.push(`${prefix}_calibration_timer_mismatch`);
  }
  if (
    typeof ladder.measuredTimerMinStep_ns !== "number" ||
    !Number.isFinite(ladder.measuredTimerMinStep_ns) ||
    ladder.measuredTimerMinStep_ns <= 0
  ) {
    reasons.push(`${prefix}_calibration_timer_resolution_invalid`);
  }
  if (ladder.welchTThreshold !== threshold) {
    reasons.push(`${prefix}_calibration_threshold_mismatch`);
  }
  if (
    !Array.isArray(ladder.cropPercentileRange) ||
    ladder.cropPercentileRange.length !== 2 ||
    ladder.cropPercentileRange[0] !== policy.cropPercentileRange[0] ||
    ladder.cropPercentileRange[1] !== policy.cropPercentileRange[1]
  ) {
    reasons.push(`${prefix}_calibration_crop_range_mismatch`);
  }

  const targetRawN = targetObservation?.rawCountPerClass;
  const targetCroppedN = targetObservation?.croppedCountPerClass;
  if (
    !isPositiveSafeInt(targetRawN) ||
    !isPositiveSafeInt(targetCroppedN) ||
    !isPositiveSafeInt(ladder.sampleCountPerClass) ||
    !isPositiveSafeInt(ladder.croppedCountPerClass) ||
    ladder.sampleCountPerClass !== targetRawN ||
    ladder.croppedCountPerClass !== targetCroppedN
  ) {
    reasons.push(`${prefix}_calibration_sample_count_mismatch`);
  }

  if (
    ladder.preregisteredMinimumControlId !== calPolicy.preregisteredMinimumControlId ||
    ladder.preregisteredMinimumControlWorkUnitsPerSetBit !== calPolicy.preregisteredMinimumControlWorkUnitsPerSetBit
  ) {
    reasons.push(`${prefix}_calibration_minimum_control_policy_mismatch`);
  }

  const rungs = ladder.rungs;
  if (!Array.isArray(rungs) || rungs.length !== calPolicy.ladder.length) {
    reasons.push(`${prefix}_calibration_ladder_rungs_mismatch`);
    return;
  }

  let rungsStructurallyValid = true;
  const recomputedRungs = [];
  for (let i = 0; i < calPolicy.ladder.length; i += 1) {
    const spec = calPolicy.ladder[i];
    const rung = rungs[i];
    if (
      !rung ||
      rung.id !== spec.id ||
      rung.workUnitsPerSetBit !== spec.workUnitsPerSetBit ||
      rung.extraOpsDelta !== spec.extraOpsDelta
    ) {
      reasons.push(`${prefix}_calibration_ladder_rungs_mismatch`);
      rungsStructurallyValid = false;
      break;
    }
    if (
      !isPositiveSafeInt(rung.rawCountPerClass) ||
      !isPositiveSafeInt(rung.croppedCountPerClass) ||
      rung.rawCountPerClass !== targetRawN ||
      rung.croppedCountPerClass !== targetCroppedN ||
      !isPositiveSafeInt(rung.raw?.nA) ||
      !isPositiveSafeInt(rung.raw?.nB) ||
      rung.raw.nA !== targetRawN ||
      rung.raw.nB !== targetRawN ||
      !isPositiveSafeInt(rung.cropped?.nA) ||
      !isPositiveSafeInt(rung.cropped?.nB) ||
      rung.cropped.nA < targetCroppedN ||
      rung.cropped.nB < targetCroppedN ||
      !isFiniteNonNegativeNumber(rung.cropped?.se_ns) ||
      !isFiniteNumber(rung.cropped?.ci95Low_ns) ||
      !isFiniteNumber(rung.cropped?.ci95High_ns)
    ) {
      reasons.push(`${prefix}_calibration_rung_sample_count_mismatch:${spec.id}`);
      rungsStructurallyValid = false;
    }
    const sampleCheck = validateSamplesAndRecompute({
      block: rung,
      label: `${prefix}_calibration_rung_${spec.id}`,
      threshold,
      cropRange: policy.cropPercentileRange,
      reasons,
    });
    const reportedDetected = isCalibrationRungDetected(rung.cropped, threshold);
    const recomputedDetected = sampleCheck.recomputed
      ? isCalibrationRungDetected(sampleCheck.recomputed.cropped, threshold)
      : false;
    if (rung.detected !== reportedDetected || (sampleCheck.recomputed && rung.detected !== recomputedDetected)) {
      reasons.push(`${prefix}_calibration_rung_detection_tamper:${spec.id}`);
    }
    recomputedRungs.push({
      id: spec.id,
      workUnitsPerSetBit: spec.workUnitsPerSetBit,
      extraOpsDelta: spec.extraOpsDelta,
      reportedCropped: rung.cropped,
      recomputedCropped: sampleCheck.recomputed?.cropped ?? null,
    });
  }

  if (!rungsStructurallyValid) return;

  // Independently verify preregistered minimum control AND every higher rung across BOTH
  // reported summaries and sample-recomputed statistics!
  const minControlUnits = calPolicy.preregisteredMinimumControlWorkUnitsPerSetBit;
  const requiredRungs = recomputedRungs.filter((r) => r.workUnitsPerSetBit >= minControlUnits);
  const allRequiredDetected =
    requiredRungs.length > 0 &&
    requiredRungs.every(
      (r) =>
        isCalibrationRungDetected(r.reportedCropped, threshold) &&
        r.recomputedCropped !== null &&
        isCalibrationRungDetected(r.recomputedCropped, threshold)
    );

  if (!allRequiredDetected || ladder.minimumControlDetected !== true) {
    reasons.push(`${prefix}_minimal_leak_control_not_detected`);
  }

  // Independently recompute monotonic minimumDetectableEffect
  const smallestMonotonic = findSmallestMonotonicDetectedRung(rungs, threshold);
  const mde = ladder.minimumDetectableEffect;
  if (!smallestMonotonic || !mde || typeof mde !== "object") {
    reasons.push(`${prefix}_minimum_detectable_effect_missing`);
    return;
  }
  if (
    mde.smallestDetectedStepId !== smallestMonotonic.id ||
    mde.workUnitsPerSetBit !== smallestMonotonic.workUnitsPerSetBit ||
    mde.extraOpsDelta !== smallestMonotonic.extraOpsDelta ||
    !isFiniteNumber(mde.observedMeanDiff_ns) ||
    !isFiniteNonNegativeNumber(mde.uncertaintySe_ns) ||
    !isFiniteNumber(mde.ci95Low_ns) ||
    !isFiniteNumber(mde.ci95High_ns) ||
    !isFiniteNonNegativeNumber(mde.croppedAbsT) ||
    !isFiniteNonNegativeNumber(mde.targetAnalyticalMde_ns) ||
    mde.observedMeanDiff_ns !== smallestMonotonic.cropped.meanDiff_ns ||
    mde.uncertaintySe_ns !== smallestMonotonic.cropped.se_ns ||
    mde.ci95Low_ns !== smallestMonotonic.cropped.ci95Low_ns ||
    mde.ci95High_ns !== smallestMonotonic.cropped.ci95High_ns ||
    mde.croppedAbsT !== smallestMonotonic.cropped.absT ||
    mde.targetAnalyticalMde_ns !== targetObservation?.cropped?.theoreticalMdeAtThreshold_ns ||
    mde.workUnitsPerSetBit > minControlUnits ||
    mde.meetsPreregisteredMinimum !== true
  ) {
    reasons.push(`${prefix}_minimum_detectable_effect_mismatch`);
  }
}

export function validateScopedTimingReceipt(
  receipt,
  expected,
  policy = PINNED_SCOPED_TIMING_POLICY
) {
  const reasons = [];
  const finalize = () => ({
    admitted: reasons.length === 0,
    classification: reasons.length === 0 ? "admitted_l0_empirical" : "unmeasured",
    timingClaimsInherited: false,
    reasons,
  });

  if (!receipt || typeof receipt !== "object") {
    reasons.push("missing_receipt");
    return finalize();
  }
  if (!expected || typeof expected !== "object") {
    reasons.push("missing_expected_bindings");
    return finalize();
  }

  // 1. Strict L0 evidence lattice & SFC-021 permanent boundary preservation
  if (receipt.evidenceLevel !== policy.evidenceLevel) {
    reasons.push(`invalid_evidence_level:${String(receipt.evidenceLevel)}`);
  }
  if (
    receipt.promotesToConstantTimeProof !== false ||
    receipt.promotes_to_ct === true ||
    receipt.upgradable === true
  ) {
    reasons.push("cannot_promote_timing_to_ct_proof");
  }

  if (receipt.obligation !== policy.allowedObligation) {
    reasons.push(`invalid_obligation:${String(receipt.obligation)}`);
  }
  if (
    !isNonEmptyString(receipt.closureTarget) ||
    !receipt.closureTarget.includes(policy.requiredClosureTargetSubstring)
  ) {
    reasons.push("invalid_closure_target");
  }

  // Reject ANY closure/upgrade/narrowing claim targeting permanent NonUpgradableEvidence rows (SFC-021)
  const sfc021Fields = [
    ["obligation", receipt.obligation],
    ["requirement", receipt.requirement],
    ["requirements", receipt.requirements],
    ["closureTarget", receipt.closureTarget],
    ["closes", receipt.closes],
    ["closureTargets", receipt.closureTargets],
    ["upgrades", receipt.upgrades],
    ["upgradeTargets", receipt.upgradeTargets],
    ["narrows", receipt.narrows],
    ["narrowedBoundaries", receipt.narrowedBoundaries],
    ["claimedClosures", receipt.claimedClosures],
    ["claimedUpgrades", receipt.claimedUpgrades],
  ];
  for (const [fieldName, fieldVal] of sfc021Fields) {
    const hits = textNamesProtectedPermanentRow(fieldVal, policy.permanentProtectedRows);
    if (hits.length > 0) {
      reasons.push(`sfc021_permanent_boundary_closure_or_upgrade_forbidden:${fieldName}:${hits.join(",")}`);
    }
  }

  // Forbid prior-build timing claim inheritance (SFC-011 / Owner Decision #7)
  if (
    receipt.inheritedFromBuild ||
    receipt.priorBuildFallback ||
    receipt.timingClaimsInherited === true ||
    receipt.browserProfile?.inheritedFromBuild ||
    receipt.browserProfile?.priorBuildFallback ||
    receipt.browserProfile?.timingClaimsInherited === true
  ) {
    reasons.push("prior_build_timing_inheritance_forbidden");
  }

  // 2. Validate Chromium runtime lock & INDEPENDENTLY verify approved chromium-runtime-lock.json on disk (SFC-011)
  const lock = expected.chromiumRuntimeLock;
  const lockCheck = validateChromiumRuntimeLock(lock, policy);
  if (!lockCheck.valid) {
    reasons.push(...lockCheck.reasons);
  }
  let diskLock = null;
  let diskLockSha256 = null;
  if (NODE_DEPS) {
    try {
      const diskDigest = sha256File(DEFAULT_CHROMIUM_LOCK_PATH);
      diskLockSha256 = diskDigest.sha256;
      const rawDisk = NODE_DEPS.fs.readFileSync(DEFAULT_CHROMIUM_LOCK_PATH, "utf8");
      const parsedDiskLock = JSON.parse(rawDisk);
      const diskLockCheck = validateChromiumRuntimeLock(parsedDiskLock, policy);
      if (!diskLockCheck.valid) {
        reasons.push("approved_chromium_lock_on_disk_invalid");
      } else {
        diskLock = parsedDiskLock;
      }
    } catch {
      reasons.push("approved_chromium_lock_on_disk_unreadable");
    }
    if (diskLockSha256) {
      if (
        !receipt.chromiumRuntimeLockRef ||
        !isSha256Hex(receipt.chromiumRuntimeLockRef.sha256) ||
        receipt.chromiumRuntimeLockRef.sha256 !== diskLockSha256
      ) {
        reasons.push("chromium_lock_file_digest_mismatch");
      }
      if (
        expected.chromiumRuntimeLockSha256 !== undefined &&
        expected.chromiumRuntimeLockSha256 !== diskLockSha256
      ) {
        reasons.push("expected_chromium_lock_digest_mismatch");
      }
    }
    if (diskLock && lockCheck.valid && canonicalizeLockJson(lock) !== canonicalizeLockJson(diskLock)) {
      reasons.push("chromium_lock_binding_differs_from_disk");
    }
  } else if (
    !receipt.chromiumRuntimeLockRef ||
    !isSha256Hex(receipt.chromiumRuntimeLockRef.sha256) ||
    !isSha256Hex(expected.chromiumRuntimeLockSha256) ||
    receipt.chromiumRuntimeLockRef.sha256 !== expected.chromiumRuntimeLockSha256
  ) {
    reasons.push("chromium_lock_file_digest_mismatch");
  }

  // 3. Wasm artifact & worker closure identity bindings
  if (!receipt.artifact?.wasmSha256 || receipt.artifact.wasmSha256 !== expected.wasmSha256) {
    reasons.push("wasm_digest_mismatch");
  }
  if (
    !receipt.workerIdentity?.workerClosureSha256 ||
    receipt.workerIdentity.workerClosureSha256 !== expected.workerClosureSha256 ||
    receipt.workerIdentity.signingWorkerSha256 !== expected.signingWorkerSha256 ||
    receipt.workerIdentity.p256EnrollmentWorkerSha256 !== expected.p256EnrollmentWorkerSha256 ||
    (lockCheck.valid && receipt.workerIdentity.signingWorkerSha256 !== lock.dedicatedWorkerAsset.signingWorkerSha256) ||
    (diskLock && receipt.workerIdentity.signingWorkerSha256 !== diskLock.dedicatedWorkerAsset.signingWorkerSha256)
  ) {
    reasons.push("worker_digest_mismatch");
  }
  if (
    !expected.measuredWorkerPath ||
    !expected.measuredWorkerSha256 ||
    !Number.isSafeInteger(expected.measuredWorkerByteLength) ||
    expected.measuredWorkerByteLength <= 0 ||
    receipt.workerIdentity?.measuredWorkerPath !== expected.measuredWorkerPath ||
    receipt.workerIdentity?.measuredWorkerPath !== policy.requiredMeasuredWorkerPath ||
    receipt.workerIdentity?.measuredWorkerSha256 !== expected.measuredWorkerSha256 ||
    receipt.workerIdentity?.measuredWorkerByteLength !== expected.measuredWorkerByteLength ||
    (lockCheck.valid &&
      (receipt.workerIdentity.measuredWorkerSha256 !== lock.dedicatedWorkerAsset.measuredWorkerSha256 ||
        receipt.workerIdentity.measuredWorkerByteLength !== lock.dedicatedWorkerAsset.measuredWorkerByteLength)) ||
    (diskLock &&
      (receipt.workerIdentity.measuredWorkerSha256 !== diskLock.dedicatedWorkerAsset.measuredWorkerSha256 ||
        receipt.workerIdentity.measuredWorkerByteLength !== diskLock.dedicatedWorkerAsset.measuredWorkerByteLength))
  ) {
    reasons.push("measured_worker_digest_mismatch");
  }

  // 4. Separate Node & V8 runtime identity record
  if (
    !receipt.runtime ||
    !isNonEmptyString(receipt.runtime.node) ||
    !isNonEmptyString(receipt.runtime.v8) ||
    !isNonEmptyString(receipt.runtime.platform) ||
    !isNonEmptyString(receipt.runtime.arch)
  ) {
    reasons.push("missing_node_v8_runtime_record");
  }

  // 5. Externally pinned workload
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

  // 6. Externally pinned sampling policy & sample floors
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
      !isPositiveSafeInt(sp.rawTargetSamplesPerClass) ||
      !isPositiveSafeInt(sp.croppedTargetSamplesPerClass) ||
      sp.rawTargetSamplesPerClass < policy.minNodeRawTargetSamplesPerClass ||
      sp.croppedTargetSamplesPerClass < policy.minNodeCroppedTargetSamplesPerClass ||
      !isPositiveSafeInt(sp.rawControlSamplesPerClass) ||
      !isPositiveSafeInt(sp.croppedControlSamplesPerClass) ||
      sp.rawControlSamplesPerClass < policy.minNodeRawControlSamplesPerClass ||
      sp.croppedControlSamplesPerClass < policy.minNodeCroppedControlSamplesPerClass
    ) {
      reasons.push("insufficient_node_samples");
    }
    if (
      !isPositiveSafeInt(sp.browserRawTargetSamplesPerClass) ||
      !isPositiveSafeInt(sp.browserCroppedTargetSamplesPerClass) ||
      sp.browserRawTargetSamplesPerClass < policy.minBrowserRawTargetSamplesPerClass ||
      sp.browserCroppedTargetSamplesPerClass < policy.minBrowserCroppedTargetSamplesPerClass ||
      !isPositiveSafeInt(sp.browserRawControlSamplesPerClass) ||
      !isPositiveSafeInt(sp.browserCroppedControlSamplesPerClass) ||
      sp.browserRawControlSamplesPerClass < policy.minBrowserRawControlSamplesPerClass ||
      sp.browserCroppedControlSamplesPerClass < policy.minBrowserCroppedControlSamplesPerClass
    ) {
      reasons.push("insufficient_browser_samples");
    }
  }

  // 7. Node leaky control, target observation, and calibrated minimal-leak ladder (SFC-030)
  // Recompute Welch statistics directly from raw sample arrays and enforce finite, integral, nonnegative bounds!
  const threshold = policy.welchTThreshold;
  const nodeLeakySampleCheck = validateSamplesAndRecompute({
    block: receipt.leakyControl,
    label: "node_leaky_control",
    threshold,
    cropRange: policy.cropPercentileRange,
    reasons,
  });
  const nodeLeakyRaw = receipt.leakyControl?.raw?.absT;
  const nodeLeakyCropped = receipt.leakyControl?.cropped?.absT;
  const nodeLeakyRecompRaw = nodeLeakySampleCheck.recomputed?.raw?.absT;
  const nodeLeakyRecompCropped = nodeLeakySampleCheck.recomputed?.cropped?.absT;
  if (
    receipt.leakyControl?.detected !== true ||
    !isFiniteNonNegativeNumber(nodeLeakyRaw) ||
    !isFiniteNonNegativeNumber(nodeLeakyCropped) ||
    nodeLeakyRaw < threshold ||
    nodeLeakyCropped < threshold ||
    (nodeLeakySampleCheck.recomputed &&
      (nodeLeakyRecompRaw < threshold || nodeLeakyRecompCropped < threshold)) ||
    !isPositiveSafeInt(receipt.leakyControl?.rawCountPerClass) ||
    !isPositiveSafeInt(receipt.leakyControl?.croppedCountPerClass) ||
    receipt.leakyControl.rawCountPerClass < policy.minNodeRawControlSamplesPerClass ||
    receipt.leakyControl.croppedCountPerClass < policy.minNodeCroppedControlSamplesPerClass ||
    (sp &&
      (receipt.leakyControl.rawCountPerClass !== sp.rawControlSamplesPerClass ||
        receipt.leakyControl.croppedCountPerClass !== sp.croppedControlSamplesPerClass))
  ) {
    reasons.push("leaky_control_not_detected");
  }
  const nodeTargetSampleCheck = validateSamplesAndRecompute({
    block: receipt.targetObservation,
    label: "node_target_observation",
    threshold,
    cropRange: policy.cropPercentileRange,
    reasons,
  });
  const nodeTargetCropped = receipt.targetObservation?.cropped?.absT;
  const nodeTargetRecompCropped = nodeTargetSampleCheck.recomputed?.cropped?.absT;
  if (
    receipt.targetObservation?.withinThresholdCropped !== true ||
    !isFiniteNonNegativeNumber(nodeTargetCropped) ||
    nodeTargetCropped >= threshold ||
    (nodeTargetSampleCheck.recomputed && nodeTargetRecompCropped >= threshold) ||
    !isPositiveSafeInt(receipt.targetObservation?.rawCountPerClass) ||
    !isPositiveSafeInt(receipt.targetObservation?.croppedCountPerClass) ||
    receipt.targetObservation.rawCountPerClass < policy.minNodeRawTargetSamplesPerClass ||
    receipt.targetObservation.croppedCountPerClass < policy.minNodeCroppedTargetSamplesPerClass ||
    (sp &&
      (receipt.targetObservation.rawCountPerClass !== sp.rawTargetSamplesPerClass ||
        receipt.targetObservation.croppedCountPerClass !== sp.croppedTargetSamplesPerClass))
  ) {
    reasons.push("target_exceeds_threshold");
  }

  validateCalibrationLadderSection({
    ladder: receipt.calibrationLadder,
    targetObservation: receipt.targetObservation,
    expectedTimerSource: policy.requiredNodeTimerSource,
    prefix: "node",
    policy,
    reasons,
  });

  // 8. Mandatory live Chromium profile matching exact approved runtime lock (SFC-011) & ladder (SFC-030)
  const bp = receipt.browserProfile;
  if (!bp || typeof bp !== "object" || bp.executed !== true) {
    reasons.push("browser_profile_not_executed");
  } else {
    if (bp.browser !== policy.requiredBrowser) {
      reasons.push("browser_profile_identity_mismatch");
    }
    if (!isNonEmptyString(bp.chromiumVersion)) {
      reasons.push("chromium_build_version_missing");
    } else if (lockCheck.valid && bp.chromiumVersion !== lock.chromium.chromiumVersion) {
      reasons.push(`chromium_build_version_mismatch:${bp.chromiumVersion}`);
    }

    if (lockCheck.valid) {
      if (
        bp.chromiumProduct !== lock.chromium.chromiumProduct ||
        bp.chromiumRevision !== lock.chromium.chromiumRevision ||
        bp.chromiumV8Version !== lock.chromium.chromiumV8Version
      ) {
        reasons.push("chromium_build_identity_mismatch");
      }
      if (
        bp.executablePath !== lock.chromium.executablePath ||
        bp.executableSha256 !== lock.chromium.executableSha256 ||
        bp.executableByteLength !== lock.chromium.executableByteLength
      ) {
        reasons.push("chromium_executable_digest_mismatch");
      }
      if (
        bp.liveProcessExePath !== lock.chromium.executablePath ||
        bp.liveProcessExeSha256 !== lock.chromium.executableSha256 ||
        bp.liveProcessExeByteLength !== lock.chromium.executableByteLength ||
        bp.liveProcessDescendantConsistent !== true
      ) {
        reasons.push("chromium_live_process_digest_mismatch");
      }
      if (
        !receipt.chromiumRuntimeLockRef ||
        receipt.chromiumRuntimeLockRef.pinnedChromiumVersion !== lock.chromium.chromiumVersion ||
        receipt.chromiumRuntimeLockRef.pinnedExecutableSha256 !== lock.chromium.executableSha256 ||
        receipt.chromiumRuntimeLockRef.pinnedImageManifestSha256 !== lock.chromium.imageManifestSha256
      ) {
        reasons.push("chromium_lock_ref_mismatch");
      }
      if (bp.imageManifestSha256 !== lock.chromium.imageManifestSha256) {
        reasons.push("chromium_image_digest_mismatch");
      }
      if (bp.platform !== lock.hostPlatform.platform || bp.arch !== lock.hostPlatform.arch) {
        reasons.push("chromium_platform_mismatch");
      }
      if (
        !bp.launchSettings ||
        bp.launchSettings.headless !== lock.chromium.launchSettings.headless ||
        !sameStringArray(bp.launchSettings.args, lock.chromium.launchSettings.args)
      ) {
        reasons.push("chromium_launch_settings_mismatch");
      }
      if (
        !bp.admissionAuthority ||
        bp.admissionAuthority.approverRole !== lock.admissionAuthority.approverRole ||
        bp.admissionAuthority.refreshCadence !== lock.admissionAuthority.refreshCadence ||
        bp.admissionAuthority.mismatchPolicy !== lock.admissionAuthority.mismatchPolicy
      ) {
        reasons.push("chromium_admission_authority_mismatch");
      }
    }

    // Strict DedicatedWorkerGlobalScope requirement (rejects page thread, ServiceWorker, or legacy strings)
    if (
      bp.executionScope !== policy.requiredBrowserExecutionScope ||
      bp.executionScopeKind !== policy.requiredBrowserExecutionScopeKind ||
      bp.globalScopeClass !== policy.requiredBrowserExecutionScope ||
      bp.isDedicatedWorkerGlobalScope !== true ||
      bp.windowUndefinedInWorker !== true
    ) {
      reasons.push("browser_execution_scope_mismatch");
    }

    if (
      bp.measuredWorkerPath !== expected.measuredWorkerPath ||
      bp.measuredWorkerUrl !== policy.requiredMeasuredWorkerUrl ||
      bp.measuredWorkerSha256 !== expected.measuredWorkerSha256 ||
      bp.measuredWorkerByteLength !== expected.measuredWorkerByteLength ||
      (lockCheck.valid &&
        (bp.measuredWorkerSha256 !== lock.dedicatedWorkerAsset.measuredWorkerSha256 ||
          bp.measuredWorkerByteLength !== lock.dedicatedWorkerAsset.measuredWorkerByteLength))
    ) {
      reasons.push("browser_measured_worker_identity_mismatch");
    }

    const expectedPinnedUrl = `/v/${expected.workerClosureTag ?? expected.workerClosureSha256}/src/wasm_loader.mjs`;
    if (bp.pinnedModuleUrl !== expectedPinnedUrl) {
      reasons.push("browser_pinned_module_url_mismatch");
    }

    if (
      bp.crossOriginIsolated !== true ||
      bp.pageCrossOriginIsolated !== true ||
      bp.workerCrossOriginIsolated !== true ||
      bp.isSecureContext !== true
    ) {
      reasons.push("browser_not_cross_origin_isolated");
    }

    const browserLeakySampleCheck = validateSamplesAndRecompute({
      block: bp.leakyControl,
      label: "browser_leaky_control",
      threshold,
      cropRange: policy.cropPercentileRange,
      reasons,
    });
    const bLeakyRaw = bp.leakyControl?.raw?.absT;
    const bLeakyCropped = bp.leakyControl?.cropped?.absT;
    const bLeakyRecompRaw = browserLeakySampleCheck.recomputed?.raw?.absT;
    const bLeakyRecompCropped = browserLeakySampleCheck.recomputed?.cropped?.absT;
    if (
      bp.leakyControl?.detected !== true ||
      !isFiniteNonNegativeNumber(bLeakyRaw) ||
      !isFiniteNonNegativeNumber(bLeakyCropped) ||
      bLeakyRaw < threshold ||
      bLeakyCropped < threshold ||
      (browserLeakySampleCheck.recomputed &&
        (bLeakyRecompRaw < threshold || bLeakyRecompCropped < threshold)) ||
      !isPositiveSafeInt(bp.leakyControl?.rawCountPerClass) ||
      !isPositiveSafeInt(bp.leakyControl?.croppedCountPerClass) ||
      bp.leakyControl.rawCountPerClass < policy.minBrowserRawControlSamplesPerClass ||
      bp.leakyControl.croppedCountPerClass < policy.minBrowserCroppedControlSamplesPerClass ||
      (sp &&
        (bp.leakyControl.rawCountPerClass !== sp.browserRawControlSamplesPerClass ||
          bp.leakyControl.croppedCountPerClass !== sp.browserCroppedControlSamplesPerClass))
    ) {
      reasons.push("browser_leaky_control_not_detected");
    }

    const browserTargetSampleCheck = validateSamplesAndRecompute({
      block: bp.targetObservation,
      label: "browser_target_observation",
      threshold,
      cropRange: policy.cropPercentileRange,
      reasons,
    });
    const bTargetCropped = bp.targetObservation?.cropped?.absT;
    const bTargetRecompCropped = browserTargetSampleCheck.recomputed?.cropped?.absT;
    if (
      bp.targetObservation?.withinThresholdCropped !== true ||
      !isFiniteNonNegativeNumber(bTargetCropped) ||
      bTargetCropped >= threshold ||
      (browserTargetSampleCheck.recomputed && bTargetRecompCropped >= threshold) ||
      !isPositiveSafeInt(bp.targetObservation?.rawCountPerClass) ||
      !isPositiveSafeInt(bp.targetObservation?.croppedCountPerClass) ||
      bp.targetObservation.rawCountPerClass < policy.minBrowserRawTargetSamplesPerClass ||
      bp.targetObservation.croppedCountPerClass < policy.minBrowserCroppedTargetSamplesPerClass ||
      (sp &&
        (bp.targetObservation.rawCountPerClass !== sp.browserRawTargetSamplesPerClass ||
          bp.targetObservation.croppedCountPerClass !== sp.browserCroppedTargetSamplesPerClass))
    ) {
      reasons.push("browser_target_exceeds_threshold");
    }

    // Mandatory calibrated minimal-leak ladder in browser DedicatedWorkerGlobalScope (SFC-030)
    validateCalibrationLadderSection({
      ladder: bp.calibrationLadder,
      targetObservation: bp.targetObservation,
      expectedTimerSource: policy.requiredBrowserTimerSource,
      prefix: "browser",
      policy,
      reasons,
    });
  }

  // 9. Permanent NonUpgradableEvidence boundary preservation (all 9 keys + 4 open boundaries)
  const nb = receipt.nonUpgradableBoundaries;
  if (
    !nb ||
    typeof nb !== "object" ||
    policy.requiredNonUpgradableBoundaryKeys.some((k) => nb[k] !== "NonUpgradableEvidence")
  ) {
    reasons.push("missing_permanent_non_upgradable_boundaries");
  }
  const preserved = receipt.permanentOpenBoundariesPreserved;
  if (
    !Array.isArray(preserved) ||
    policy.requiredPermanentOpenBoundariesPreserved.some((row) => !preserved.includes(row))
  ) {
    reasons.push("missing_permanent_open_boundaries_preserved");
  }

  return finalize();
}

// ============================================================================
// NODE HARNESS & RUNTIME LOCK HELPERS (Loaded ONLY in Node)
// ============================================================================
const IS_NODE =
  !IS_DEDICATED_WORKER &&
  typeof process !== "undefined" &&
  Boolean(process.versions?.node);

async function loadNodeDependencies() {
  const [
    { default: assert },
    { default: crypto },
    { default: fs },
    { default: os },
    { default: path },
    urlMod,
    wasmSigner,
    signerServer,
    verifyOracle,
  ] = await Promise.all([
    import("node:assert/strict"),
    import("node:crypto"),
    import("node:fs"),
    import("node:os"),
    import("node:path"),
    import("node:url"),
    import("../index.mjs"),
    import("../server/signer_server.mjs"),
    import("./verify_oracle.mjs"),
  ]);
  const __dirname = path.dirname(urlMod.fileURLToPath(import.meta.url));
  const pkgRoot = path.resolve(__dirname, "..");
  return {
    assert,
    crypto,
    fs,
    os,
    path,
    fileURLToPath: urlMod.fileURLToPath,
    pathToFileURL: urlMod.pathToFileURL,
    wasmSigner,
    signerServer,
    verifyOracle,
    pkgRoot,
    defaultReceiptPath: path.join(pkgRoot, "dist/scoped_timing_receipt.json"),
    defaultChromiumLockPath: path.join(pkgRoot, "chromium-runtime-lock.json"),
  };
}

NODE_DEPS = IS_NODE ? await loadNodeDependencies() : null;

export const DEFAULT_CHROMIUM_LOCK_PATH = NODE_DEPS ? NODE_DEPS.defaultChromiumLockPath : null;

export function sha256File(filePath) {
  if (!NODE_DEPS) throw new Error("sha256File requires Node runtime");
  const { crypto, fs } = NODE_DEPS;
  const buf = fs.readFileSync(filePath);
  return {
    sha256: crypto.createHash("sha256").update(buf).digest("hex"),
    byteLength: buf.byteLength,
  };
}

export function computeImageManifestDigest(imageDir, imageFileNames) {
  if (!NODE_DEPS) throw new Error("computeImageManifestDigest requires Node runtime");
  const { crypto, path } = NODE_DEPS;
  const entries = imageFileNames.map((file) => {
    const full = path.join(imageDir, file);
    const { sha256, byteLength } = sha256File(full);
    return { file, byteLength, sha256 };
  });
  const canonical = entries.map((e) => `${e.file}:${e.byteLength}:${e.sha256}\n`).join("");
  const imageManifestSha256 = crypto.createHash("sha256").update(canonical).digest("hex");
  return { imageManifestSha256, entries };
}

export function loadChromiumRuntimeLock(lockPath = DEFAULT_CHROMIUM_LOCK_PATH) {
  if (!NODE_DEPS) throw new Error("loadChromiumRuntimeLock requires Node runtime");
  const { fs } = NODE_DEPS;
  const raw = fs.readFileSync(lockPath, "utf8");
  const parsed = JSON.parse(raw);
  const check = validateChromiumRuntimeLock(parsed);
  if (!check.valid) {
    throw new Error(`Invalid Chromium runtime lock (${lockPath}): ${check.reasons.join(", ")}`);
  }
  return parsed;
}

function measureNodeTimerMinStepNs() {
  let minStep = Number.POSITIVE_INFINITY;
  let prev = process.hrtime.bigint();
  let ticks = 0;
  for (let i = 0; i < 100000 && ticks < 50; i += 1) {
    const cur = process.hrtime.bigint();
    if (cur > prev) {
      const delta = Number(cur - prev);
      if (delta < minStep) minStep = delta;
      prev = cur;
      ticks += 1;
    }
  }
  return Number.isFinite(minStep) ? minStep : 1;
}

async function measureNodeTargetAndCalibration(samplesPerClass, warmupCount) {
  const { assert, wasmSigner, verifyOracle } = NODE_DEPS;
  const { ABI_CONSTANTS, ProfileId, SigningProfile, instantiatePinnedWasmSigner } = wasmSigner;
  const { deriveSecp256k1PubkeyCompressed } = verifyOracle;

  const secretLowHw = new Uint8Array(32);
  secretLowHw[31] = 1;
  const pubLowHw = deriveSecp256k1PubkeyCompressed(secretLowHw);

  const secretHighHw = new Uint8Array(32).fill(0xff);
  secretHighHw[0] = 0x7f;
  const pubHighHw = deriveSecp256k1PubkeyCompressed(secretHighHw);

  const digest32 = new Uint8Array(32).fill(0x5a);
  const profileId = ProfileId[SigningProfile.Secp256k1Cip49Digest];
  const measuredTimerMinStep_ns = measureNodeTimerMinStepNs();

  let sink = 0;
  const runOnceWithPlantedLeak = async (secret, pub, plantedUnits) => {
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
    if (plantedUnits > 0) {
      sink = (sink + leakyWorkOperation(secret, digest32, plantedUnits)) | 0;
    }
    const t1 = process.hrtime.bigint();
    assert.equal(signRc, 0);

    wasm.exports.ws_clear();
    wasm.lockOutReentry();
    view.fill(0);
    return Number(t1 - t0);
  };

  const measurePair = async (count, plantedUnits) => {
    const a = [];
    const b = [];
    for (let i = 0; i < count; i += 1) {
      if (i % 2 === 0) {
        a.push(await runOnceWithPlantedLeak(secretLowHw, pubLowHw, plantedUnits));
        b.push(await runOnceWithPlantedLeak(secretHighHw, pubHighHw, plantedUnits));
      } else {
        b.push(await runOnceWithPlantedLeak(secretHighHw, pubHighHw, plantedUnits));
        a.push(await runOnceWithPlantedLeak(secretLowHw, pubLowHw, plantedUnits));
      }
    }
    return { a, b };
  };

  for (let i = 0; i < warmupCount; i += 1) {
    await runOnceWithPlantedLeak(
      i % 2 === 0 ? secretLowHw : secretHighHw,
      i % 2 === 0 ? pubLowHw : pubHighHw,
      0
    );
  }

  const targetPair = await measurePair(samplesPerClass, 0);
  const targetStats = computeRawAndCroppedStats(targetPair.a, targetPair.b);

  const rungSamplesByUnits = {};
  for (const rung of PREREGISTERED_CALIBRATION_LADDER) {
    // Allow background V8 sweeping to settle between ladder rungs
    await new Promise((resolve) => setTimeout(resolve, 15));
    for (let i = 0; i < 8; i += 1) {
      sink = (sink + leakyWorkOperation(i % 2 === 0 ? secretLowHw : secretHighHw, digest32, rung.workUnitsPerSetBit)) | 0;
    }
    rungSamplesByUnits[rung.workUnitsPerSetBit] = await measurePair(samplesPerClass, rung.workUnitsPerSetBit);
  }

  const calibrationLadder = evaluateCalibrationLadder({
    rungSamplesByUnits,
    targetObservation: targetStats,
    timerSource: PINNED_SCOPED_TIMING_POLICY.requiredNodeTimerSource,
    measuredTimerMinStep_ns,
  });

  return { targetStats, calibrationLadder, sink };
}

export async function measureNodeWasmTarget(samplesPerClass, warmupCount) {
  const { targetStats } = await measureNodeTargetAndCalibration(samplesPerClass, warmupCount);
  return targetStats;
}

function measureNodeLeakyControl(samplesPerClass, warmupCount) {
  const secretLowHw = new Uint8Array(32);
  secretLowHw[31] = 1;
  const secretHighHw = new Uint8Array(32).fill(0xff);
  secretHighHw[0] = 0x7f;
  const digest32 = new Uint8Array(32).fill(0x5a);

  let sink = 0;
  for (let i = 0; i < warmupCount; i += 1) {
    sink ^= leakyWorkOperation(i % 2 === 0 ? secretLowHw : secretHighHw, digest32, 24);
  }

  const samplesA = [];
  const samplesB = [];
  for (let i = 0; i < samplesPerClass; i += 1) {
    if (i % 2 === 0) {
      const t0 = process.hrtime.bigint();
      sink ^= leakyWorkOperation(secretLowHw, digest32, 24);
      const t1 = process.hrtime.bigint();
      samplesA.push(Number(t1 - t0));

      const t2 = process.hrtime.bigint();
      sink ^= leakyWorkOperation(secretHighHw, digest32, 24);
      const t3 = process.hrtime.bigint();
      samplesB.push(Number(t3 - t2));
    } else {
      const t2 = process.hrtime.bigint();
      sink ^= leakyWorkOperation(secretHighHw, digest32, 24);
      const t3 = process.hrtime.bigint();
      samplesB.push(Number(t3 - t2));

      const t0 = process.hrtime.bigint();
      sink ^= leakyWorkOperation(secretLowHw, digest32, 24);
      const t1 = process.hrtime.bigint();
      samplesA.push(Number(t1 - t0));
    }
  }
  return { stats: computeRawAndCroppedStats(samplesA, samplesB), sink };
}

async function loadPlaywright() {
  const { os, path, pathToFileURL } = NODE_DEPS;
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

// Walk Linux /proc descendants of this Node process to observe the actual OS-resolved
// executable path (`/proc/<pid>/exe`) of the live Playwright-launched Chromium process.
function inspectLiveChildChromiumProcess(expectedExePath) {
  const { fs, path } = NODE_DEPS;
  const expectedBase = path.basename(expectedExePath);
  const parentMap = new Map();
  let entries;
  try {
    entries = fs.readdirSync("/proc");
  } catch {
    return null;
  }
  for (const name of entries) {
    if (!/^\d+$/.test(name)) continue;
    const pid = Number(name);
    try {
      const stat = fs.readFileSync(`/proc/${pid}/stat`, "utf8");
      const rparen = stat.lastIndexOf(")");
      if (rparen < 0) continue;
      const fields = stat.slice(rparen + 2).split(" ");
      const ppid = Number(fields[1]);
      if (Number.isSafeInteger(ppid)) {
        parentMap.set(pid, ppid);
      }
    } catch {
      // Process exited during scan
    }
  }

  const isDescendant = (pid) => {
    let cur = pid;
    const seen = new Set();
    while (cur > 1 && !seen.has(cur)) {
      seen.add(cur);
      const parent = parentMap.get(cur);
      if (parent === process.pid) return true;
      if (!parent) return false;
      cur = parent;
    }
    return false;
  };

  const matched = [];
  for (const pid of parentMap.keys()) {
    if (!isDescendant(pid)) continue;
    try {
      const exe = fs.readlinkSync(`/proc/${pid}/exe`);
      const base = path.basename(exe);
      if (base === expectedBase || base.includes("chrome") || base.includes("chromium")) {
        matched.push({ pid, exe });
      }
    } catch {
      // ignore inaccessible / exited process
    }
  }
  if (matched.length === 0) return null;
  // Require all matched child browser processes to resolve to the exact same executable image
  const uniqueExes = [...new Set(matched.map((m) => m.exe))];
  const primary = matched[0];
  const digest = sha256File(primary.exe);
  return {
    pid: primary.pid,
    liveProcessExePath: primary.exe,
    liveProcessExeSha256: digest.sha256,
    liveProcessExeByteLength: digest.byteLength,
    consistentAcrossDescendants: uniqueExes.length === 1,
    descendantExeCount: matched.length,
  };
}

async function measureChromiumProfile(samplesPerClass, controlSamplesPerClass, chromiumLock) {
  const { crypto, fs, os, path, wasmSigner, signerServer, verifyOracle } = NODE_DEPS;
  const { WORKER_ASSET_BUNDLE_TAG } = wasmSigner;
  const { startSignerTestCluster } = signerServer;
  const { deriveSecp256k1PubkeyCompressed } = verifyOracle;

  const pw = await loadPlaywright();
  if (!pw) {
    return { executed: false, reason: "playwright_unavailable" };
  }

  // Strictly launch ONLY the exact executable pinned in chromium-runtime-lock.json
  // (NEVER silently fall back to an unpinned system Chromium binary!)
  const pinnedExePath = chromiumLock.chromium.executablePath;
  if (!fs.existsSync(pinnedExePath)) {
    return {
      executed: false,
      reason: `pinned_chromium_executable_missing:${pinnedExePath}`,
    };
  }
  const onDiskExeDigest = sha256File(pinnedExePath);
  const imageDir = path.dirname(pinnedExePath);
  const imageFileNames = chromiumLock.chromium.imageFiles.map((f) => f.file);
  const liveImageManifest = computeImageManifestDigest(imageDir, imageFileNames);

  const launchSettings = {
    headless: chromiumLock.chromium.launchSettings.headless,
    args: [...chromiumLock.chromium.launchSettings.args],
  };

  const cluster = await startSignerTestCluster();
  const browser = await pw.chromium.launch({
    headless: launchSettings.headless,
    executablePath: pinnedExePath,
    args: launchSettings.args,
  });

  try {
    const chromiumVersion = browser.version();
    const cdp = await browser.newBrowserCDPSession();
    const cdpVersion = await cdp.send("Browser.getVersion");
    const liveProc = inspectLiveChildChromiumProcess(pinnedExePath);

    const context = await browser.newContext();
    const page = await context.newPage();

    // Capture exact HTTP bytes served to Chromium for `/test/scoped_timing.mjs`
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
      async ({ bundleTag, pubA, pubB, targetN, controlN, workerUrl, ladderWorkUnits }) => {
        const workerRes = await new Promise((resolve, reject) => {
          const w = new Worker(workerUrl, { type: "module" });
          const timer = setTimeout(() => {
            w.terminate();
            reject(new Error("scoped_timing worker timed out"));
          }, 180000);
          w.addEventListener("message", (ev) => {
            clearTimeout(timer);
            w.terminate();
            if (!ev.data || ev.data.ok !== true) {
              reject(new Error(ev.data?.error ?? "scoped_timing worker failed"));
              return;
            }
            resolve(ev.data);
          });
          w.addEventListener("error", (ev) => {
            clearTimeout(timer);
            w.terminate();
            reject(new Error(String(ev?.message ?? "scoped_timing worker error")));
          });
          w.postMessage({ bundleTag, pubA, pubB, targetN, controlN, ladderWorkUnits });
        });

        return {
          executionScope: workerRes.executionScope,
          executionScopeKind: workerRes.executionScopeKind,
          globalScopeClass: workerRes.globalScopeClass,
          isDedicatedWorkerGlobalScope: Boolean(workerRes.isDedicatedWorkerGlobalScope),
          windowUndefinedInWorker: Boolean(workerRes.windowUndefinedInWorker),
          measuredWorkerUrl: workerRes.measuredWorkerUrl,
          pageCrossOriginIsolated: Boolean(window.crossOriginIsolated),
          crossOriginIsolated: Boolean(window.crossOriginIsolated && workerRes.workerCrossOriginIsolated),
          workerCrossOriginIsolated: Boolean(workerRes.workerCrossOriginIsolated),
          isSecureContext: Boolean(window.isSecureContext && workerRes.workerIsSecureContext),
          originAgentCluster: typeof window.originAgentCluster === "boolean" ? window.originAgentCluster : null,
          userAgent: navigator.userAgent,
          pinnedModuleUrl: workerRes.pinnedModuleUrl,
          timerSource: workerRes.timerSource,
          measuredTimerMinStep_ns: workerRes.measuredTimerMinStep_ns,
          targetA: workerRes.targetA,
          targetB: workerRes.targetB,
          ladderSamples: workerRes.ladderSamples,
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
        ladderWorkUnits: PINNED_SCOPED_TIMING_POLICY.calibration.ladderWorkUnitsPerSetBit,
      }
    );
    await Promise.all(workerResponseBodies);

    const target = computeRawAndCroppedStats(browserRaw.targetA, browserRaw.targetB);
    const leakyControl = computeRawAndCroppedStats(browserRaw.ctrlA, browserRaw.ctrlB);
    const calibrationLadder = evaluateCalibrationLadder({
      rungSamplesByUnits: browserRaw.ladderSamples,
      targetObservation: target,
      timerSource: browserRaw.timerSource,
      measuredTimerMinStep_ns: browserRaw.measuredTimerMinStep_ns,
    });

    await context.close();

    return {
      executed: true,
      browser: "chromium",
      platform: os.platform(),
      arch: os.arch(),
      chromiumVersion,
      chromiumProduct: cdpVersion?.product ?? "",
      chromiumRevision: cdpVersion?.revision ?? "",
      chromiumV8Version: cdpVersion?.jsVersion ?? "",
      userAgent: browserRaw.userAgent,
      executablePath: pinnedExePath,
      executableSha256: onDiskExeDigest.sha256,
      executableByteLength: onDiskExeDigest.byteLength,
      liveProcessExePath: liveProc?.liveProcessExePath ?? null,
      liveProcessExeSha256: liveProc?.liveProcessExeSha256 ?? null,
      liveProcessExeByteLength: liveProc?.liveProcessExeByteLength ?? null,
      liveProcessDescendantConsistent: liveProc?.consistentAcrossDescendants ?? false,
      imageManifestSha256: liveImageManifest.imageManifestSha256,
      launchSettings,
      admissionAuthority: { ...chromiumLock.admissionAuthority },
      executionScope: browserRaw.executionScope,
      executionScopeKind: browserRaw.executionScopeKind,
      globalScopeClass: browserRaw.globalScopeClass,
      isDedicatedWorkerGlobalScope: browserRaw.isDedicatedWorkerGlobalScope,
      windowUndefinedInWorker: browserRaw.windowUndefinedInWorker,
      measuredWorkerPath: MEASURED_TIMING_WORKER_REL_PATH,
      measuredWorkerUrl: browserRaw.measuredWorkerUrl,
      measuredWorkerSha256: servedWorkerSha256,
      measuredWorkerByteLength: servedWorkerByteLength,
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
      calibrationLadder,
    };
  } finally {
    await browser.close();
    await cluster.close();
  }
}

async function main() {
  const { assert, crypto, fs, os, path, wasmSigner, signerServer, pkgRoot, defaultReceiptPath } = NODE_DEPS;
  const {
    NON_UPGRADABLE_BOUNDARIES,
    SigningProfile,
    WASM_ARTIFACT_KIND,
    WASM_BYTE_LENGTH,
    WASM_SHA256,
    WORKER_ASSET_BUNDLE_SHA256,
    WORKER_ASSET_BUNDLE_TAG,
    WORKER_CLOSURE_ASSETS,
  } = wasmSigner;
  const { computeWorkerAssetBundleSha256, getStaticAssetSha256, verifyWorkerClosureCompleteness } = signerServer;

  const outIdx = process.argv.indexOf("--out");
  const extraOutPath = outIdx >= 0 && process.argv[outIdx + 1] ? path.resolve(process.argv[outIdx + 1]) : null;
  const writeDefaultAlso = process.argv.includes("--write-default");
  const lockIdx = process.argv.indexOf("--lock");
  const lockPath = lockIdx >= 0 && process.argv[lockIdx + 1]
    ? path.resolve(process.argv[lockIdx + 1])
    : DEFAULT_CHROMIUM_LOCK_PATH;
  const skipBrowser = process.argv.includes("--node-only");

  const chromiumLock = loadChromiumRuntimeLock(lockPath);

  const targetSamplesPerClass = Number(process.env.TIMING_TARGET_SAMPLES ?? 120);
  const controlSamplesPerClass = Number(process.env.TIMING_CONTROL_SAMPLES ?? 400);
  const browserTargetSamples = Number(process.env.TIMING_BROWSER_TARGET_SAMPLES ?? 100);
  const browserControlSamples = Number(process.env.TIMING_BROWSER_CONTROL_SAMPLES ?? 200);

  const closureCheck = verifyWorkerClosureCompleteness(WORKER_CLOSURE_ASSETS, pkgRoot);
  assert.equal(closureCheck.complete, true, `Worker closure incomplete: ${JSON.stringify(closureCheck)}`);
  const liveBundleSha256 = computeWorkerAssetBundleSha256();
  assert.equal(
    liveBundleSha256,
    WORKER_ASSET_BUNDLE_SHA256,
    `WORKER_ASSET_BUNDLE_SHA256 drift: live=${liveBundleSha256} pinned=${WORKER_ASSET_BUNDLE_SHA256}`
  );

  const measuredWorkerFull = path.join(pkgRoot, MEASURED_TIMING_WORKER_REL_PATH);
  const measuredWorkerBytes = fs.readFileSync(measuredWorkerFull);
  const measuredWorkerSha256 = crypto.createHash("sha256").update(measuredWorkerBytes).digest("hex");
  const measuredWorkerByteLength = measuredWorkerBytes.byteLength;

  const workerIdentity = {
    workerClosureAssetCount: WORKER_CLOSURE_ASSETS.length,
    workerClosureSha256: liveBundleSha256,
    workerClosureTag: WORKER_ASSET_BUNDLE_TAG,
    signingWorkerSha256: getStaticAssetSha256(path.join(pkgRoot, "src/signing_worker.mjs")),
    p256EnrollmentWorkerSha256: getStaticAssetSha256(path.join(pkgRoot, "src/p256_enrollment_worker.mjs")),
    signingCoreSha256: getStaticAssetSha256(path.join(pkgRoot, "src/signing_core.mjs")),
    measuredWorkerPath: MEASURED_TIMING_WORKER_REL_PATH,
    measuredWorkerSha256,
    measuredWorkerByteLength,
    closureComplete: closureCheck.complete,
  };

  console.log(
    `==> Running Calibrated Scoped Welch t-test Timing Harness (artifact=${WASM_ARTIFACT_KIND}, wasm=${WASM_SHA256.slice(0, 16)}, lock=${chromiumLock.chromium.chromiumVersion})`
  );

  const leaky = measureNodeLeakyControl(controlSamplesPerClass, 50);
  const leakyDetected = leaky.stats.raw.absT >= THRESHOLD_T && leaky.stats.cropped.absT >= THRESHOLD_T;
  console.log(
    `  Node gross control : raw |t|=${leaky.stats.raw.absT}, cropped |t|=${leaky.stats.cropped.absT} (n=${leaky.stats.rawCountPerClass}/${leaky.stats.croppedCountPerClass}) -> detected=${leakyDetected}`
  );
  assert.equal(
    leakyDetected,
    true,
    `Node gross control calibration FAILED: did not cross |t| >= ${THRESHOLD_T}`
  );

  const nodeRun = await measureNodeTargetAndCalibration(targetSamplesPerClass, 40);
  const targetStats = nodeRun.targetStats;
  const nodeLadder = nodeRun.calibrationLadder;
  console.log(
    `  Node Wasm target   : raw |t|=${targetStats.raw.absT}, cropped |t|=${targetStats.cropped.absT} (n=${targetStats.rawCountPerClass}/${targetStats.croppedCountPerClass})`
  );
  console.log(
    `  Node leak ladder   : minControlDetected=${nodeLadder.minimumControlDetected}, MDE=${nodeLadder.minimumDetectableEffect?.smallestDetectedStepId ?? "none"} (diff=${nodeLadder.minimumDetectableEffect?.observedMeanDiff_ns ?? "n/a"}ns, se=${nodeLadder.minimumDetectableEffect?.uncertaintySe_ns ?? "n/a"}ns, |t|=${nodeLadder.minimumDetectableEffect?.croppedAbsT ?? "n/a"})`
  );

  const browserProfile = skipBrowser
    ? { executed: false, reason: "skipped_by_flag" }
    : await measureChromiumProfile(browserTargetSamples, browserControlSamples, chromiumLock);

  if (browserProfile.executed) {
    const bMde = browserProfile.calibrationLadder?.minimumDetectableEffect;
    console.log(
      `  Chromium (${browserProfile.chromiumVersion}, ${browserProfile.executionScope}, COI=${browserProfile.crossOriginIsolated}):`
    );
    console.log(
      `    target cropped |t|=${browserProfile.targetObservation.cropped.absT} (n=${browserProfile.targetObservation.rawCountPerClass}/${browserProfile.targetObservation.croppedCountPerClass}, within=${browserProfile.targetObservation.withinThreshold})`
    );
    console.log(
      `    gross leaky cropped |t|=${browserProfile.leakyControl.cropped.absT} (detected=${browserProfile.leakyControl.detected})`
    );
    console.log(
      `    leak ladder: minControlDetected=${browserProfile.calibrationLadder.minimumControlDetected}, MDE=${bMde?.smallestDetectedStepId ?? "none"} (diff=${bMde?.observedMeanDiff_ns ?? "n/a"}ns, se=${bMde?.uncertaintySe_ns ?? "n/a"}ns, |t|=${bMde?.croppedAbsT ?? "n/a"})`
    );
  }

  const receipt = {
    schema: "selune.wasm_signer.scoped_timing_receipt.v3",
    obligation: "WASM-SIGN-051",
    requirements: ["SFC-011", "SFC-030", "SFC-021"],
    closureTarget: "openspec/changes/selune-wasm-signing/obligations.mars / WasmSign051ScopedBrowserTiming",
    evidenceLevel: "L0",
    promotesToConstantTimeProof: false,
    constantTimeClaimDisallowedReason:
      "Empirical browser/Wasm Welch t-test timing telemetry is L0 empirical evidence and cannot establish constant-time execution or exclude microarchitectural/JIT leakage (WASM-SIGN-030, WASM-SIGN-047, WASM-SIGN-051).",
    generatedAt: new Date().toISOString(),
    chromiumRuntimeLockRef: {
      path: "bindings/wasm-signer/chromium-runtime-lock.json",
      schema: chromiumLock.schema,
      sha256: sha256File(lockPath).sha256,
      pinnedChromiumVersion: chromiumLock.chromium.chromiumVersion,
      pinnedExecutableSha256: chromiumLock.chromium.executableSha256,
      pinnedImageManifestSha256: chromiumLock.chromium.imageManifestSha256,
      admissionAuthority: chromiumLock.admissionAuthority,
    },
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
      browserRawControlSamplesPerClass: browserProfile.executed
        ? browserProfile.leakyControl.rawCountPerClass
        : 0,
      browserCroppedControlSamplesPerClass: browserProfile.executed
        ? browserProfile.leakyControl.croppedCountPerClass
        : 0,
    },
    leakyControl: {
      description: "Standalone Hamming-weight-branching gross positive control (insufficient alone under SFC-030)",
      detected: leakyDetected,
      ...leaky.stats,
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
    calibrationLadder: nodeLadder,
    browserProfile,
    nonUpgradableBoundaries: NON_UPGRADABLE_BOUNDARIES,
    permanentOpenBoundariesPreserved: [...REQUIRED_PERMANENT_OPEN_BOUNDARIES_PRESERVED],
  };

  const expected = {
    wasmSha256: WASM_SHA256,
    workerClosureSha256: liveBundleSha256,
    workerClosureTag: WORKER_ASSET_BUNDLE_TAG,
    signingWorkerSha256: workerIdentity.signingWorkerSha256,
    p256EnrollmentWorkerSha256: workerIdentity.p256EnrollmentWorkerSha256,
    measuredWorkerPath: MEASURED_TIMING_WORKER_REL_PATH,
    measuredWorkerSha256,
    measuredWorkerByteLength,
    chromiumRuntimeLock: chromiumLock,
    chromiumRuntimeLockSha256: sha256File(lockPath).sha256,
  };

  const positiveAdmission = validateScopedTimingReceipt(receipt, expected);

  // Built-in negative controls covering SFC-011, SFC-030, SFC-021, and prior bindings
  const negEmptyChromiumVersion = validateScopedTimingReceipt(
    { ...receipt, browserProfile: { ...receipt.browserProfile, chromiumVersion: "" } },
    expected
  );
  const negWrongChromiumVersion = validateScopedTimingReceipt(
    { ...receipt, browserProfile: { ...receipt.browserProfile, chromiumVersion: "158.0.8127.88" } },
    expected
  );
  const negChangedExeSameVersion = validateScopedTimingReceipt(
    {
      ...receipt,
      browserProfile: { ...receipt.browserProfile, executableSha256: "a".repeat(64) },
    },
    expected
  );
  const negPageScopeMismatch = validateScopedTimingReceipt(
    {
      ...receipt,
      browserProfile: {
        ...receipt.browserProfile,
        executionScope: "Window",
        globalScopeClass: "Window",
        isDedicatedWorkerGlobalScope: false,
      },
    },
    expected
  );
  const negMinimalLeakSurvived = validateScopedTimingReceipt(
    {
      ...receipt,
      browserProfile: {
        ...receipt.browserProfile,
        calibrationLadder: {
          ...receipt.browserProfile.calibrationLadder,
          minimumControlDetected: false,
          rungs: receipt.browserProfile.calibrationLadder.rungs.map((r) =>
            r.id === "step_64"
              ? {
                  ...r,
                  detected: false,
                  cropped: { ...r.cropped, absT: 1.8, welchT: -1.8, meanDiff_ns: 6000 },
                }
              : r
          ),
        },
      },
    },
    expected
  );
  const negCalibrationSampleMismatch = validateScopedTimingReceipt(
    {
      ...receipt,
      browserProfile: {
        ...receipt.browserProfile,
        calibrationLadder: {
          ...receipt.browserProfile.calibrationLadder,
          sampleCountPerClass: receipt.browserProfile.targetObservation.rawCountPerClass + 100,
        },
      },
    },
    expected
  );
  const negWasmSign048Closure = validateScopedTimingReceipt(
    { ...receipt, closes: ["WasmSign048ErasureBoundary"] },
    expected
  );
  const negWasmSign049Upgrade = validateScopedTimingReceipt(
    { ...receipt, upgrades: ["WasmSign049WholeStoreFreshnessBoundary"] },
    expected
  );
  const negL1Evidence = validateScopedTimingReceipt(
    { ...receipt, evidenceLevel: "L1" },
    expected
  );
  const negPromoteCt = validateScopedTimingReceipt(
    { ...receipt, promotesToConstantTimeProof: true },
    expected
  );

  assert.equal(negEmptyChromiumVersion.admitted, false);
  assert.equal(negEmptyChromiumVersion.classification, "unmeasured");
  assert.ok(negEmptyChromiumVersion.reasons.includes("chromium_build_version_missing"));

  assert.equal(negWrongChromiumVersion.admitted, false);
  assert.equal(negWrongChromiumVersion.classification, "unmeasured");
  assert.ok(negWrongChromiumVersion.reasons.includes("chromium_build_version_mismatch:158.0.8127.88"));

  assert.equal(negChangedExeSameVersion.admitted, false);
  assert.equal(negChangedExeSameVersion.classification, "unmeasured");
  assert.ok(negChangedExeSameVersion.reasons.includes("chromium_executable_digest_mismatch"));

  assert.equal(negPageScopeMismatch.admitted, false);
  assert.equal(negPageScopeMismatch.classification, "unmeasured");
  assert.ok(negPageScopeMismatch.reasons.includes("browser_execution_scope_mismatch"));

  assert.equal(negMinimalLeakSurvived.admitted, false);
  assert.equal(negMinimalLeakSurvived.classification, "unmeasured");
  assert.ok(negMinimalLeakSurvived.reasons.includes("browser_minimal_leak_control_not_detected"));

  assert.equal(negCalibrationSampleMismatch.admitted, false);
  assert.equal(negCalibrationSampleMismatch.classification, "unmeasured");
  assert.ok(negCalibrationSampleMismatch.reasons.includes("browser_calibration_sample_count_mismatch"));

  assert.equal(negWasmSign048Closure.admitted, false);
  assert.equal(negWasmSign048Closure.classification, "unmeasured");
  assert.ok(negWasmSign048Closure.reasons.some((r) => r.startsWith("sfc021_permanent_boundary_closure_or_upgrade_forbidden")));

  assert.equal(negWasmSign049Upgrade.admitted, false);
  assert.equal(negWasmSign049Upgrade.classification, "unmeasured");
  assert.ok(negWasmSign049Upgrade.reasons.some((r) => r.startsWith("sfc021_permanent_boundary_closure_or_upgrade_forbidden")));

  assert.equal(negL1Evidence.admitted, false);
  assert.ok(negL1Evidence.reasons.includes("invalid_evidence_level:L1"));

  assert.equal(negPromoteCt.admitted, false);
  assert.ok(negPromoteCt.reasons.includes("cannot_promote_timing_to_ct_proof"));

  receipt.admissionCheck = {
    admitted: positiveAdmission.admitted,
    classification: positiveAdmission.classification,
    timingClaimsInherited: positiveAdmission.timingClaimsInherited,
    reasons: positiveAdmission.reasons,
    negativeControls: {
      emptyChromiumVersionUnmeasured:
        !negEmptyChromiumVersion.admitted && negEmptyChromiumVersion.classification === "unmeasured",
      wrongChromiumVersionUnmeasured:
        !negWrongChromiumVersion.admitted && negWrongChromiumVersion.classification === "unmeasured",
      changedExecutableSameVersionUnmeasured:
        !negChangedExeSameVersion.admitted && negChangedExeSameVersion.classification === "unmeasured",
      pageScopeMismatchUnmeasured:
        !negPageScopeMismatch.admitted && negPageScopeMismatch.classification === "unmeasured",
      minimalLeakSurvivedUnmeasured:
        !negMinimalLeakSurvived.admitted && negMinimalLeakSurvived.classification === "unmeasured",
      calibrationSampleCountMismatchUnmeasured:
        !negCalibrationSampleMismatch.admitted && negCalibrationSampleMismatch.classification === "unmeasured",
      wasmSign048ClosureRejected:
        !negWasmSign048Closure.admitted &&
        negWasmSign048Closure.reasons.some((r) => r.startsWith("sfc021_permanent_boundary_closure_or_upgrade_forbidden")),
      wasmSign049UpgradeRejected:
        !negWasmSign049Upgrade.admitted &&
        negWasmSign049Upgrade.reasons.some((r) => r.startsWith("sfc021_permanent_boundary_closure_or_upgrade_forbidden")),
      l1EvidenceLevelRejected:
        !negL1Evidence.admitted && negL1Evidence.reasons.includes("invalid_evidence_level:L1"),
      promoteToCtProofRejected:
        !negPromoteCt.admitted && negPromoteCt.reasons.includes("cannot_promote_timing_to_ct_proof"),
    },
  };

  assert.equal(
    positiveAdmission.admitted,
    true,
    `Scoped timing receipt admission FAILED: ${JSON.stringify(positiveAdmission.reasons)}`
  );

  const jsonText = JSON.stringify(receipt, null, 2) + "\n";
  if (!extraOutPath || writeDefaultAlso) {
    fs.mkdirSync(path.dirname(defaultReceiptPath), { recursive: true });
    fs.writeFileSync(defaultReceiptPath, jsonText, "utf8");
    console.log(`==> Wrote scoped timing receipt: ${path.relative(pkgRoot, defaultReceiptPath)}`);
  }

  if (extraOutPath) {
    fs.mkdirSync(path.dirname(extraOutPath), { recursive: true });
    fs.writeFileSync(extraOutPath, jsonText, "utf8");
    console.log(`==> Wrote calibrated v0.4.0 timing receipt: ${extraOutPath}`);
  }
  console.log("==> PASS: Exact Chromium runtime lock, calibrated minimal-leak ladder, and SFC-021 guards verified!");
}

if (
  IS_NODE &&
  process.argv[1] &&
  import.meta.url === NODE_DEPS.pathToFileURL(NODE_DEPS.path.resolve(process.argv[1])).href
) {
  main().catch((err) => {
    console.error(err);
    process.exit(1);
  });
}
