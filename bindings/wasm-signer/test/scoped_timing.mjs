#!/usr/bin/env node
// Scoped Welch t-test Timing Harness with Explicit Detectable Leaky Control (WASM-SIGN-051).
//
// Binds every measurement strictly to:
//   - exact Wasm artifact SHA-256 & artifactKind
//   - exact runtime version (Node / V8) & CPU arch
//   - exact workload (fixed-vs-random secret scalar classes on secp256k1 ECDSA)
//   - an explicit intentionally variable-time LEAKY CONTROL that MUST exceed |t| >= 4.5
//     to prove the harness detects real timing leakage!
//
// Explicitly classifies timing observations as L1 empirical telemetry and REFUSES
// to promote any browser/Wasm timing measurement to a proof of constant time.

import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

import {
  ABI_CONSTANTS,
  NON_UPGRADABLE_BOUNDARIES,
  ProfileId,
  SigningProfile,
  WASM_ARTIFACT_KIND,
  WASM_SHA256,
  instantiatePinnedWasmSigner,
} from "../index.mjs";
import { deriveSecp256k1PubkeyCompressed } from "./verify_oracle.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PKG_ROOT = path.resolve(__dirname, "..");
const RECEIPT_PATH = path.join(PKG_ROOT, "dist/scoped_timing_receipt.json");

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

// Intentionally variable-time leaky control (Hamming-weight-dependent inner loop)
// Proves the Welch t-test harness actually detects timing differences between secret classes!
function leakyControlOperation(secret32, digest32) {
  let acc = 0;
  for (let i = 0; i < secret32.length; i += 1) {
    let byte = secret32[i];
    for (let bit = 0; bit < 8; bit += 1) {
      if ((byte & 1) !== 0) {
        // Intentional secret-dependent branch + extra arithmetic work
        for (let k = 0; k < 24; k += 1) {
          acc = (acc * 33 + digest32[(i + k) & 31] + k) | 0;
        }
      }
      byte >>>= 1;
    }
  }
  return acc;
}

async function measureWasmTarget(samplesPerClass, warmupCount) {
  // Class A: low Hamming weight secret scalar (0x00...0001)
  const secretLowHw = new Uint8Array(32);
  secretLowHw[31] = 1;
  const pubLowHw = deriveSecp256k1PubkeyCompressed(secretLowHw);

  // Class B: high Hamming weight secret scalar (0x7fff...ffff, valid < n)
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
    // Guarantee non-zero slices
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
  // Interleaved sampling to reduce drift bias
  for (let i = 0; i < samplesPerClass; i += 1) {
    if (i % 2 === 0) {
      samplesA.push(await runOnce(secretLowHw, pubLowHw));
      samplesB.push(await runOnce(secretHighHw, pubHighHw));
    } else {
      samplesB.push(await runOnce(secretHighHw, pubHighHw));
      samplesA.push(await runOnce(secretLowHw, pubLowHw));
    }
  }

  return welchTTest(samplesA, samplesB);
}

function measureLeakyControl(samplesPerClass, warmupCount) {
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
  return { stats: welchTTest(samplesA, samplesB), sink };
}

async function main() {
  const targetSamplesPerClass = Number(process.env.TIMING_TARGET_SAMPLES ?? 80);
  const controlSamplesPerClass = Number(process.env.TIMING_CONTROL_SAMPLES ?? 400);
  const thresholdT = 4.5;

  console.log(`==> Running Scoped Welch t-test Timing Harness (artifact=${WASM_ARTIFACT_KIND}, sha256=${WASM_SHA256.slice(0, 16)}...)`);

  const leaky = measureLeakyControl(controlSamplesPerClass, 50);
  const leakyDetected = leaky.stats.absT >= thresholdT;
  console.log(`  Leaky control : |t|=${leaky.stats.absT} (meanA=${leaky.stats.meanA_ns}ns, meanB=${leaky.stats.meanB_ns}ns) -> detected=${leakyDetected}`);
  assert.equal(
    leakyDetected,
    true,
    `Harness calibration FAILED: detectable leaky control did not cross |t| >= ${thresholdT} (got ${leaky.stats.absT})`
  );

  const targetStats = await measureWasmTarget(targetSamplesPerClass, 10);
  console.log(`  Wasm target   : |t|=${targetStats.absT} (meanA=${targetStats.meanA_ns}ns, meanB=${targetStats.meanB_ns}ns, n=${targetStats.nA}+${targetStats.nB})`);

  const receipt = {
    schema: "selune.wasm_signer.scoped_timing_receipt.v1",
    obligation: "WASM-SIGN-051",
    evidenceLevel: "L1",
    promotesToConstantTimeProof: false,
    constantTimeClaimDisallowedReason:
      "Empirical browser/Wasm Welch t-test timing telemetry cannot establish constant-time execution or exclude microarchitectural/JIT leakage (WASM-SIGN-030, WASM-SIGN-051).",
    generatedAt: new Date().toISOString(),
    artifact: {
      artifactKind: WASM_ARTIFACT_KIND,
      wasmSha256: WASM_SHA256,
      abiContract: "selune-wasm-signer-abi-v1",
    },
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
      samplesPerClass: targetSamplesPerClass,
      welchTThreshold: thresholdT,
    },
    leakyControl: {
      description: "Intentional Hamming-weight-branching variable-time control proving harness sensitivity",
      samplesPerClass: controlSamplesPerClass,
      detected: leakyDetected,
      ...leaky.stats,
    },
    targetObservation: {
      withinThresholdAtObservedSampleSize: targetStats.absT < thresholdT,
      ...targetStats,
    },
    nonUpgradableBoundaries: NON_UPGRADABLE_BOUNDARIES,
  };

  fs.mkdirSync(path.dirname(RECEIPT_PATH), { recursive: true });
  fs.writeFileSync(RECEIPT_PATH, JSON.stringify(receipt, null, 2) + "\n", "utf8");
  console.log(`==> Wrote scoped timing receipt: ${path.relative(PKG_ROOT, RECEIPT_PATH)}`);
  console.log("==> PASS: Scoped timing harness calibrated (leaky control detected) and bound to pinned Wasm artifact!");
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
