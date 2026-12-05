#!/usr/bin/env node
/**
 * Silverfire v0.4.0 — Unit & Live Negative-Control Test Suite for SFC-006, 007, 036 & CFP-020
 *
 * Uses Node's built-in `node:test` and `node:assert/strict` (zero Python, zero external deps).
 * Compiles live scratch ELFs (both aarch64 and x86_64) and independent invariant/timing
 * receipts under `/mnt/ai-scratch/selune-v040-c05/test-elfs` and removes scratch files in teardown.
 */

import assert from "node:assert/strict";
import crypto from "node:crypto";
import { execFileSync, spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { after, before, describe, test } from "node:test";
import { fileURLToPath } from "node:url";

import {
  PREREGISTERED_SFC007_POLICY,
  computeBcaRatioUcb,
  createPrng,
  deriveCReferenceBudget,
  evaluatePairedCell,
  evaluateSfc007Matrix,
  normCdf,
  normInv,
} from "../../examples/oracles/ecdsa/bench/bootstrap_bca.mjs";
import {
  computeSampleArraySha256,
  verifyAttributionReceipt,
  verifyAuthoritativeHostPins,
  verifyCfp020Isolation,
  verifyLatencyAdmission,
  verifyProductionInvariants,
  verifySfcLatencyGate,
  verifyTimingCells,
} from "./verify_sfc_latency_gate.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(__dirname, "../..");
const GUARD_SCRIPT = path.join(REPO_ROOT, "tools/bench/ablation_marker_guard.sh");
const VERIFY_SCRIPT = path.join(REPO_ROOT, "tools/bench/verify_sfc_latency_gate.mjs");
const BASELINE_RECEIPT_PATH = path.join(
  REPO_ROOT,
  "receipts/sfc-latency-attribution-baseline-v040.json"
);
const TEST_ELF_DIR = `/mnt/ai-scratch/selune-v040-c05/test-elfs-${process.pid}`;

const AUTHORITATIVE_MBCRYPTO_SHA = "c".repeat(64);

function sha256File(p) {
  return crypto.createHash("sha256").update(fs.readFileSync(p)).digest("hex");
}

function readBuildId(elfPath) {
  const out = execFileSync("readelf", ["-n", elfPath], { encoding: "utf8" });
  const m = out.match(/Build ID:\s*([0-9a-fA-F]+)/);
  return m ? m[1].toLowerCase() : "";
}

function writeJsonAndDigest(filePath, obj) {
  const raw = JSON.stringify(obj, null, 2);
  fs.writeFileSync(filePath, raw);
  return sha256File(filePath);
}

/**
 * Deterministic paired latency generator with realistic micro-jitter.
 */
function makePairedSamples(n, baseMean, ratio, jitter = 0.015, seed = 0x13572468) {
  const rng = createPrng(seed);
  const baseline = [];
  const candidate = [];
  for (let i = 0; i < n; i += 1) {
    const u1 = rng.nextUint32() / 0xffffffff - 0.5;
    const u2 = rng.nextUint32() / 0xffffffff - 0.5;
    const common = u1 * 0.04;
    const b = baseMean * (1 + common + u2 * jitter);
    const cNoise = (rng.nextUint32() / 0xffffffff - 0.5) * jitter;
    const c = baseMean * ratio * (1 + common + cNoise);
    baseline.push(Number(b.toFixed(6)));
    candidate.push(Number(c.toFixed(6)));
  }
  return { baseline, candidate };
}

function makeValidAttributionCell(cellId, arch, curve, totalUs = 18.0) {
  const stages = {
    vault_hot_lease_and_release: {
      samples: 100,
      median_us: 0.36,
      p95_us: 0.38,
      mean_us: 0.36,
      stddev_us: 0.01,
      included_in_prod_e2e: true,
    },
    rfc6979_fixed_window_drbg: {
      samples: 100,
      median_us: 7.5,
      p95_us: 7.7,
      mean_us: 7.52,
      stddev_us: 0.08,
      included_in_prod_e2e: true,
    },
    dit_enter_readback_restore: {
      samples: 100,
      median_us: arch === "arm64" ? 0.04 : 0.0,
      p95_us: arch === "arm64" ? 0.05 : 0.0,
      mean_us: arch === "arm64" ? 0.04 : 0.0,
      stddev_us: 0.002,
      included_in_prod_e2e: true,
    },
    point_mul_base_ct: {
      samples: 100,
      median_us: 7.1,
      p95_us: 7.25,
      mean_us: 7.11,
      stddev_us: 0.06,
      included_in_prod_e2e: true,
    },
    scalar_arith_and_norm: {
      samples: 100,
      median_us: 1.4,
      p95_us: 1.48,
      mean_us: 1.41,
      stddev_us: 0.03,
      included_in_prod_e2e: true,
    },
    wipe_volatile_readback: {
      samples: 100,
      median_us: 0.44,
      p95_us: 0.46,
      mean_us: 0.44,
      stddev_us: 0.01,
      included_in_prod_e2e: true,
    },
    sf02_r_from_k_check: {
      samples: 100,
      median_us: 0.0,
      p95_us: 0.0,
      mean_us: 0.0,
      stddev_us: 0.0,
      included_in_prod_e2e: true,
    },
    pthread_sigmask_guard: {
      samples: 100,
      median_us: 0.19,
      p95_us: 0.21,
      mean_us: 0.19,
      stddev_us: 0.005,
      included_in_prod_e2e: true,
    },
  };
  const sumExcl = Number(
    Object.values(stages)
      .filter((s) => s.included_in_prod_e2e)
      .reduce((a, s) => a + s.median_us, 0)
      .toFixed(6)
  );
  const residualMed = Number((totalUs - sumExcl).toFixed(6));
  return {
    cell_id: cellId,
    arch,
    curve,
    pairs: 100,
    production_e2e_us: {
      samples: 100,
      median_us: totalUs,
      p95_us: Number((totalUs * 1.02).toFixed(6)),
      mean_us: totalUs,
      stddev_us: 0.1,
    },
    exclusive_stages: stages,
    sum_exclusive_stages_us: sumExcl,
    unexplained_residual_us: {
      median_us: residualMed,
      p95_us: Number((residualMed * 1.05).toFixed(6)),
      mean_us: residualMed,
      stddev_us: 0.04,
    },
  };
}

function makeConcreteInvariants(arch) {
  return {
    vault: {
      pass: true,
      ws_pool_mlocked: true,
      cross_curve_rejected: true,
    },
    sf02: {
      pass: true,
      positive_split_match: true,
      tampered_r_rejected: true,
      replay_k_rejected: true,
    },
    dit:
      arch === "arm64"
        ? {
            pass: true,
            arm_dit_cap: 1,
            caller_dit0_preserved: true,
            caller_dit1_preserved: true,
          }
        : {
            pass: true,
            applicable: false,
            doitm_posture_recorded: true,
          },
    wipe_readback: {
      pass: true,
      wipes_before: 0,
      wipes_after: 5,
      slots_verified_wiped: true,
    },
    stored_key_verify: {
      pass: true,
      pubkeys_match: true,
      k1_kat_match: true,
      p256_kat_match: true,
    },
    cfp003_withhold: {
      pass: true,
      blinded_profile_active: false,
      error_withhold_verified: true,
    },
  };
}

let prodElfPath = "";
let ablElfPath = "";
let ablStrippedElfPath = "";
let switchElfPath = "";
let prodElfSha = "";
let prodElfBuildId = "";
let ablElfSha = "";
let ablElfBuildId = "";

let x86ProdElfPath = "";
let x86AblElfPath = "";
let x86ProdElfSha = "";
let x86ProdElfBuildId = "";
let x86AblElfSha = "";
let x86AblElfBuildId = "";

let arm64InvReceiptPath = "";
let arm64InvReceiptSha = "";
let x86InvReceiptPath = "";
let x86InvReceiptSha = "";

const timingReceipts = {};

function makeAuthoritativeOptions(overrides = {}) {
  const hostPins = {
    arm64: {
      host: "muninn",
      production_elf_sha256: prodElfSha,
      production_gnu_build_id: prodElfBuildId,
      ablation_elf_sha256: ablElfSha,
      ablation_gnu_build_id: ablElfBuildId,
      mbcrypto_c_sha256: AUTHORITATIVE_MBCRYPTO_SHA,
      prod_elf_path: prodElfPath,
      abl_elf_path: ablElfPath,
      invariant_receipt_path: arm64InvReceiptPath,
      timing_receipt_paths: {
        arm64_idle: timingReceipts.arm64_idle.path,
        arm64_saturated_16w: timingReceipts.arm64_saturated_16w.path,
      },
    },
    x86_64: {
      host: "huginn",
      production_elf_sha256: x86ProdElfSha,
      production_gnu_build_id: x86ProdElfBuildId,
      ablation_elf_sha256: x86AblElfSha,
      ablation_gnu_build_id: x86AblElfBuildId,
      mbcrypto_c_sha256: AUTHORITATIVE_MBCRYPTO_SHA,
      prod_elf_path: x86ProdElfPath,
      abl_elf_path: x86AblElfPath,
      invariant_receipt_path: x86InvReceiptPath,
      timing_receipt_paths: {
        x86_64_idle: timingReceipts.x86_64_idle.path,
        x86_64_saturated_16w: timingReceipts.x86_64_saturated_16w.path,
      },
    },
  };
  return {
    hostPins,
    ...overrides,
  };
}

function makeCompleteValidBundle(
  pSha = prodElfSha,
  pBuildId = prodElfBuildId,
  aSha = ablElfSha,
  aBuildId = ablElfBuildId,
  ratio = 0.99
) {
  const attrId = "sfc-attr-independent-v040-001";
  const attrSha = "a".repeat(64);
  const latId = "sfc-lat-confirmatory-v040-001";

  const makeLatCell = (cellId, seed, baseMean, refMean, guardOh) => {
    const { baseline, candidate } = makePairedSamples(100, baseMean, ratio, 0.012, seed);
    const { baseline: cRefSamples } = makePairedSamples(100, refMean, 1.0, 0.01, seed ^ 0x5555);
    const evaluated = evaluatePairedCell({
      cell_id: cellId,
      baseline_samples: baseline,
      candidate_samples: candidate,
      seed,
    });
    const budget = deriveCReferenceBudget({
      cell_id: cellId,
      reference_engine: cellId.endsWith("secp256k1") ? "libsecp256k1" : "openssl",
      attribution_receipt_id: attrId,
      attribution_receipt_sha256: attrSha,
      confirmatory_run_id: latId,
      c_reference_median_us: refMean,
      c_reference_p95_us: refMean * 1.01,
      guard_overhead_median_us: guardOh,
      guard_overhead_p95_us: guardOh * 1.02,
      tolerance_factor: 1.02,
    });
    return {
      cell_id: cellId,
      seed,
      bootstrap_resamples: 10000,
      baseline_samples: baseline,
      baseline_samples_sha256: computeSampleArraySha256(baseline),
      candidate_samples: candidate,
      candidate_samples_sha256: computeSampleArraySha256(candidate),
      c_reference_samples: cRefSamples,
      c_reference_samples_sha256: computeSampleArraySha256(cRefSamples),
      guarded_vs_baseline: evaluated,
      vs_c_reference: {
        status: "pass",
        budget,
      },
    };
  };

  return {
    schema: "silverfire.sfc.latency-admission-bundle.v1",
    evidence_ceiling: "L0",
    promotes_to_ct: false,
    host: { hostname: "muninn", arch: "arm64" },
    attribution_receipt_id: attrId,
    attribution_receipt_sha256: attrSha,
    provenance: {
      clock_calibration_ns: 24.5,
      frozen_code_baseline: PREREGISTERED_SFC007_POLICY.frozen_code_baseline,
      mbcrypto_c_sha256: AUTHORITATIVE_MBCRYPTO_SHA,
    },
    production_artifact: {
      elf_sha256: pSha,
      gnu_build_id: pBuildId,
      ablation_marker_guard_release_passed: true,
    },
    ablation_artifact: {
      elf_sha256: aSha,
      gnu_build_id: aBuildId,
      cfp020_marker: "SELUNE_NONPROD_ABLATION_ARTIFACT",
      synthetic_inputs_only: true,
      loader_release_rejection_verified: true,
    },
    production_artifacts_by_arch: {
      arm64: {
        elf_sha256: pSha,
        gnu_build_id: pBuildId,
        ablation_marker_guard_release_passed: true,
      },
      x86_64: {
        elf_sha256: x86ProdElfSha,
        gnu_build_id: x86ProdElfBuildId,
        ablation_marker_guard_release_passed: true,
      },
    },
    ablation_artifacts_by_arch: {
      arm64: {
        elf_sha256: aSha,
        gnu_build_id: aBuildId,
        cfp020_marker: "SELUNE_NONPROD_ABLATION_ARTIFACT",
        synthetic_inputs_only: true,
        loader_release_rejection_verified: true,
      },
      x86_64: {
        elf_sha256: x86AblElfSha,
        gnu_build_id: x86AblElfBuildId,
        cfp020_marker: "SELUNE_NONPROD_ABLATION_ARTIFACT",
        synthetic_inputs_only: true,
        loader_release_rejection_verified: true,
      },
    },
    cold_mlock_vault_admission: {
      separated_from_hot_stages: true,
      fresh_process_runs: 15,
    },
    cells: {
      "arm64/secp256k1": makeValidAttributionCell("arm64/secp256k1", "arm64", "secp256k1", 18.0),
      "arm64/p256": makeValidAttributionCell("arm64/p256", "arm64", "p256", 19.5),
      "x86_64/secp256k1": makeValidAttributionCell("x86_64/secp256k1", "x86_64", "secp256k1", 13.0),
      "x86_64/p256": makeValidAttributionCell("x86_64/p256", "x86_64", "p256", 15.0),
    },
    production_invariants_by_arch: {
      arm64: {
        receipt_id: "sfc036-inv-arm64-independent-001",
        receipt_sha256: arm64InvReceiptSha,
        measured_elf_sha256: pSha,
        ...makeConcreteInvariants("arm64"),
      },
      x86_64: {
        receipt_id: "sfc036-inv-x86_64-independent-001",
        receipt_sha256: x86InvReceiptSha,
        measured_elf_sha256: x86ProdElfSha,
        ...makeConcreteInvariants("x86_64"),
      },
    },
    timing_cells: {
      arm64_idle: {
        evidence_ceiling: "L0",
        promotes_to_ct: false,
        receipt_id: timingReceipts.arm64_idle.id,
        receipt_sha256: timingReceipts.arm64_idle.sha256,
        verdict: "Admitted",
        max_abs_t: 1.82,
        retained_samples: 10000,
        positive_control_detected: true,
        binary_sha256: pSha,
        mbcrypto_c_sha256: AUTHORITATIVE_MBCRYPTO_SHA,
      },
      arm64_saturated_16w: {
        evidence_ceiling: "L0",
        promotes_to_ct: false,
        receipt_id: timingReceipts.arm64_saturated_16w.id,
        receipt_sha256: timingReceipts.arm64_saturated_16w.sha256,
        verdict: "Admitted",
        max_abs_t: 2.14,
        retained_samples: 10000,
        positive_control_detected: true,
        binary_sha256: pSha,
        mbcrypto_c_sha256: AUTHORITATIVE_MBCRYPTO_SHA,
      },
      x86_64_idle: {
        evidence_ceiling: "L0",
        promotes_to_ct: false,
        receipt_id: timingReceipts.x86_64_idle.id,
        receipt_sha256: timingReceipts.x86_64_idle.sha256,
        verdict: "Admitted",
        max_abs_t: 1.55,
        retained_samples: 10000,
        positive_control_detected: true,
        binary_sha256: x86ProdElfSha,
        mbcrypto_c_sha256: AUTHORITATIVE_MBCRYPTO_SHA,
      },
      x86_64_saturated_16w: {
        evidence_ceiling: "L0",
        promotes_to_ct: false,
        receipt_id: timingReceipts.x86_64_saturated_16w.id,
        receipt_sha256: timingReceipts.x86_64_saturated_16w.sha256,
        verdict: "Admitted",
        max_abs_t: 2.41,
        retained_samples: 10000,
        positive_control_detected: true,
        binary_sha256: x86ProdElfSha,
        mbcrypto_c_sha256: AUTHORITATIVE_MBCRYPTO_SHA,
      },
    },
    latency: {
      evidence_ceiling: "L0",
      promotes_to_ct: false,
      latency_receipt_id: latId,
      attribution_receipt_id: attrId,
      attribution_receipt_sha256: attrSha,
      frozen_code_baseline: PREREGISTERED_SFC007_POLICY.frozen_code_baseline,
      cells: {
        "arm64/secp256k1": makeLatCell("arm64/secp256k1", 0x1001, 14.5, 14.2, 1.1),
        "arm64/p256": makeLatCell("arm64/p256", 0x1002, 15.0, 14.7, 1.1),
        "x86_64/secp256k1": makeLatCell("x86_64/secp256k1", 0x1003, 12.8, 12.5, 1.0),
        "x86_64/p256": makeLatCell("x86_64/p256", 0x1004, 14.9, 14.6, 1.0),
      },
    },
  };
}

before(() => {
  fs.mkdirSync(TEST_ELF_DIR, { recursive: true });

  // 1. Native host (arm64) clean prod + marked ablation + stripped ablation + forbidden switch ELFs
  const prodSrc = path.join(TEST_ELF_DIR, "clean_prod.c");
  prodElfPath = path.join(TEST_ELF_DIR, "clean_prod");
  fs.writeFileSync(
    prodSrc,
    `#include <stdio.h>\nint main(void) { puts("clean production fixture"); return 0; }\n`
  );
  execFileSync("clang", ["-O2", "-Wl,--build-id=sha1", prodSrc, "-o", prodElfPath]);

  const ablSrc = path.join(TEST_ELF_DIR, "marked_ablation.c");
  ablElfPath = path.join(TEST_ELF_DIR, "marked_ablation");
  ablStrippedElfPath = path.join(TEST_ELF_DIR, "marked_ablation_stripped");
  fs.writeFileSync(
    ablSrc,
    `#include <stdio.h>
__attribute__((used, visibility("default"), section(".selune_nonprod_ablation")))
const char SELUNE_NONPROD_ABLATION_ARTIFACT[] = "SELUNE_NONPROD_ABLATION_ARTIFACT:test";
int main(void) { puts(SELUNE_NONPROD_ABLATION_ARTIFACT); return 0; }
`
  );
  execFileSync("clang", ["-O2", "-Wl,--build-id=sha1", ablSrc, "-o", ablElfPath]);
  fs.copyFileSync(ablElfPath, ablStrippedElfPath);
  execFileSync("strip", ["--strip-all", ablStrippedElfPath]);

  const switchSrc = path.join(TEST_ELF_DIR, "bench_switch.c");
  switchElfPath = path.join(TEST_ELF_DIR, "bench_switch");
  fs.writeFileSync(
    switchSrc,
    `#include <stdio.h>
__attribute__((noinline, used))
int mbcrypto_test_sign_scalar_with_verify_r_flag(int x) { return x ^ 1; }
int main(void) { printf("%d\\n", mbcrypto_test_sign_scalar_with_verify_r_flag(0)); return 0; }
`
  );
  execFileSync("clang", ["-O2", "-Wl,--build-id=sha1", switchSrc, "-o", switchElfPath]);

  // 2. Cross-compiled x86_64 clean prod + marked ablation ELFs with real GNU Build-IDs
  const x86ProdSrc = path.join(TEST_ELF_DIR, "clean_prod_x86.c");
  x86ProdElfPath = path.join(TEST_ELF_DIR, "clean_prod_x86");
  fs.writeFileSync(x86ProdSrc, `void _start(void) { __asm__ volatile ("nop"); }\n`);
  execFileSync("clang", [
    "--target=x86_64-linux-gnu",
    "-O2",
    "-nostdlib",
    "-fuse-ld=lld",
    "-Wl,--build-id=sha1",
    "-Wl,-e,_start",
    x86ProdSrc,
    "-o",
    x86ProdElfPath,
  ]);

  const x86AblSrc = path.join(TEST_ELF_DIR, "marked_ablation_x86.c");
  x86AblElfPath = path.join(TEST_ELF_DIR, "marked_ablation_x86");
  fs.writeFileSync(
    x86AblSrc,
    `__attribute__((used, visibility("default"), section(".selune_nonprod_ablation")))
const char SELUNE_NONPROD_ABLATION_ARTIFACT[] = "SELUNE_NONPROD_ABLATION_ARTIFACT:x86_test";
void _start(void) { volatile char c = SELUNE_NONPROD_ABLATION_ARTIFACT[0]; (void)c; }
`
  );
  execFileSync("clang", [
    "--target=x86_64-linux-gnu",
    "-O2",
    "-nostdlib",
    "-fuse-ld=lld",
    "-Wl,--build-id=sha1",
    "-Wl,-e,_start",
    x86AblSrc,
    "-o",
    x86AblElfPath,
  ]);

  prodElfSha = sha256File(prodElfPath);
  prodElfBuildId = readBuildId(prodElfPath);
  ablElfSha = sha256File(ablElfPath);
  ablElfBuildId = readBuildId(ablElfPath);

  x86ProdElfSha = sha256File(x86ProdElfPath);
  x86ProdElfBuildId = readBuildId(x86ProdElfPath);
  x86AblElfSha = sha256File(x86AblElfPath);
  x86AblElfBuildId = readBuildId(x86AblElfPath);

  // 3. Independent on-disk invariant receipts (arm64 + x86_64)
  arm64InvReceiptPath = path.join(TEST_ELF_DIR, "inv-receipt-arm64.json");
  arm64InvReceiptSha = writeJsonAndDigest(arm64InvReceiptPath, {
    schema: "silverfire.sfc036.invariant-receipt.v1",
    evidence_ceiling: "L0",
    promotes_to_ct: false,
    receipt_id: "sfc036-inv-arm64-independent-001",
    arch: "arm64",
    measured_elf_sha256: prodElfSha,
    measured_gnu_build_id: prodElfBuildId,
    mbcrypto_c_sha256: AUTHORITATIVE_MBCRYPTO_SHA,
    invariants: makeConcreteInvariants("arm64"),
  });

  x86InvReceiptPath = path.join(TEST_ELF_DIR, "inv-receipt-x86_64.json");
  x86InvReceiptSha = writeJsonAndDigest(x86InvReceiptPath, {
    schema: "silverfire.sfc036.invariant-receipt.v1",
    evidence_ceiling: "L0",
    promotes_to_ct: false,
    receipt_id: "sfc036-inv-x86_64-independent-001",
    arch: "x86_64",
    measured_elf_sha256: x86ProdElfSha,
    measured_gnu_build_id: x86ProdElfBuildId,
    mbcrypto_c_sha256: AUTHORITATIVE_MBCRYPTO_SHA,
    invariants: makeConcreteInvariants("x86_64"),
  });

  // 4. Independent distinct on-disk timing cell receipts (all 4 native timing cells)
  const timingSpecs = [
    { cell: "arm64_idle", t: 1.82, bin: prodElfSha },
    { cell: "arm64_saturated_16w", t: 2.14, bin: prodElfSha },
    { cell: "x86_64_idle", t: 1.55, bin: x86ProdElfSha },
    { cell: "x86_64_saturated_16w", t: 2.41, bin: x86ProdElfSha },
  ];
  for (const spec of timingSpecs) {
    const id = `sfc036-timing-${spec.cell}-independent-001`;
    const rPath = path.join(TEST_ELF_DIR, `timing-receipt-${spec.cell}.json`);
    const digest = writeJsonAndDigest(rPath, {
      schema: "silverfire.sfc036.timing-cell-receipt.v1",
      evidence_ceiling: "L0",
      promotes_to_ct: false,
      receipt_id: id,
      cell_id: spec.cell,
      verdict: "Admitted",
      max_abs_t: spec.t,
      retained_samples: 10000,
      positive_control_detected: true,
      binary_sha256: spec.bin,
      mbcrypto_c_sha256: AUTHORITATIVE_MBCRYPTO_SHA,
    });
    timingReceipts[spec.cell] = { id, path: rPath, sha256: digest };
  }
});

after(() => {
  fs.rmSync(TEST_ELF_DIR, { recursive: true, force: true });
});

describe("1. Deterministic BCa Paired Bootstrap Engine (SFC-007)", () => {
  test("normal CDF and inverse CDF satisfy high-precision round-trip", () => {
    for (const p of [0.001, 0.025, 0.05, 0.5, 0.95, 0.975, 0.999]) {
      const z = normInv(p);
      assert.ok(Math.abs(normCdf(z) - p) < 1e-6, `round-trip failed for p=${p}`);
    }
    assert.ok(Math.abs(normInv(0.95) - 1.6448536269514722) < 1e-8);
  });

  test("pinned-seed determinism produces bit-identical BCa UCB across runs", () => {
    const { baseline, candidate } = makePairedSamples(100, 19.2, 0.995, 0.015, 0xabcdef01);
    const r1 = computeBcaRatioUcb(baseline, candidate, { quantile: 0.5, seed: 0x53464337 });
    const r2 = computeBcaRatioUcb(baseline, candidate, { quantile: 0.5, seed: 0x53464337 });
    assert.deepEqual(r1, r2);
    assert.equal(r1.status, "pass");
    assert.equal(r1.degenerate, false);
    assert.ok(r1.ucb_one_sided <= 1.02);
    assert.equal(r1.promotes_to_ct, false);
    assert.equal(r1.evidence_ceiling, "L0");
  });

  test("detects 4% latency regression (UCB > 1.02) and marks owed", () => {
    const { baseline, candidate } = makePairedSamples(100, 19.2, 1.04, 0.012, 0x22223333);
    const res = evaluatePairedCell({
      cell_id: "arm64/secp256k1",
      baseline_samples: baseline,
      candidate_samples: candidate,
    });
    assert.equal(res.status, "owed");
    assert.ok(res.median.ucb_one_sided > 1.02);
    assert.equal(res.median.status, "owed");
    assert.equal(res.median.reason, "exceeds_margin");
  });

  test("enforces minimum retained pair floor (>= 100) and resample floor (>= 10000)", () => {
    const small = makePairedSamples(99, 19.0, 0.95);
    const rSmall = computeBcaRatioUcb(small.baseline, small.candidate, { quantile: 0.5 });
    assert.equal(rSmall.status, "owed");
    assert.equal(rSmall.reason, "insufficient_retained_pairs");

    const ok100 = makePairedSamples(100, 19.0, 0.95);
    const rLowB = computeBcaRatioUcb(ok100.baseline, ok100.candidate, {
      quantile: 0.5,
      resamples: 5000,
    });
    assert.equal(rLowB.status, "owed");
    assert.equal(rLowB.reason, "insufficient_bootstrap_resamples");

    const withNaN = [...ok100.candidate];
    withNaN[17] = Number.NaN;
    const rExcl = computeBcaRatioUcb(ok100.baseline, withNaN, { quantile: 0.5 });
    assert.equal(rExcl.excluded_pair_count, 1);
    assert.equal(rExcl.retained_pair_count, 99);
    assert.equal(rExcl.status, "owed");
    assert.equal(rExcl.reason, "insufficient_retained_pairs");
  });

  test("flags degenerate zero-variance paired intervals honestly as owed", () => {
    const b = new Array(100).fill(15.0);
    const c = new Array(100).fill(15.0);
    const res = computeBcaRatioUcb(b, c, { quantile: 0.5 });
    assert.equal(res.status, "owed");
    assert.equal(res.degenerate, true);
    assert.equal(res.reason, "degenerate_zero_variance");
  });

  test("receipt-derived C-reference budget enforces independence and honest owed on miss", () => {
    const nonIndep = deriveCReferenceBudget({
      cell_id: "arm64/secp256k1",
      reference_engine: "libsecp256k1",
      attribution_receipt_id: "same-run-001",
      attribution_receipt_sha256: "a".repeat(64),
      confirmatory_run_id: "same-run-001",
      c_reference_median_us: 14.18,
      c_reference_p95_us: 14.19,
      guard_overhead_median_us: 1.03,
      guard_overhead_p95_us: 1.05,
    });
    assert.equal(nonIndep.valid, false);
    assert.ok(nonIndep.errors.includes("non_independent_attribution_receipt"));

    const valid = deriveCReferenceBudget({
      cell_id: "arm64/secp256k1",
      reference_engine: "libsecp256k1",
      attribution_receipt_id: "attr-run-001",
      attribution_receipt_sha256: "a".repeat(64),
      confirmatory_run_id: "conf-run-002",
      c_reference_median_us: 14.18,
      c_reference_p95_us: 14.19,
      guard_overhead_median_us: 1.03,
      guard_overhead_p95_us: 1.05,
    });
    assert.equal(valid.valid, true);
    assert.ok(Math.abs(valid.derived_budget_median_us - (14.18 + 1.03) * 1.02) < 1e-9);

    const slowPair = makePairedSamples(100, 19.0, 0.99, 0.01, 0x9999);
    const fastRef = makePairedSamples(100, 14.18, 1.0, 0.01, 0x8888).baseline;
    const mat = evaluateSfc007Matrix({
      cells: {
        "arm64/secp256k1": {
          baseline_samples: slowPair.baseline,
          candidate_samples: slowPair.candidate,
          c_reference_samples: fastRef,
          c_reference_budget: {
            reference_engine: "libsecp256k1",
            attribution_receipt_id: "attr-run-001",
            attribution_receipt_sha256: "a".repeat(64),
            confirmatory_run_id: "conf-run-002",
            c_reference_median_us: 14.18,
            c_reference_p95_us: 14.19,
            guard_overhead_median_us: 1.03,
            guard_overhead_p95_us: 1.05,
          },
        },
      },
    });
    assert.equal(mat.overall_status, "owed");
    assert.equal(mat.cells["arm64/secp256k1"].guarded_vs_baseline.status, "pass");
    assert.equal(mat.cells["arm64/secp256k1"].vs_c_reference.status, "owed");
    assert.equal(mat.cells["arm64/secp256k1"].status, "owed");
  });
});

describe("2. Live CFP-020 ELF Guard Negative Controls (ablation_marker_guard.sh)", () => {
  test("admits clean production ELF in release mode (both arm64 and x86_64)", () => {
    for (const p of [prodElfPath, x86ProdElfPath]) {
      const res = spawnSync(GUARD_SCRIPT, ["--mode", "release", "--json", p], {
        encoding: "utf8",
      });
      assert.equal(res.status, 0);
      const json = JSON.parse(res.stdout);
      assert.equal(json.status, "pass");
    }
  });

  test("NEGATIVE CONTROL: rejects ablation ELF containing SELUNE_NONPROD_ABLATION_ARTIFACT from release", () => {
    const res = spawnSync(GUARD_SCRIPT, ["--mode", "release", "--json", ablElfPath], {
      encoding: "utf8",
    });
    assert.equal(res.status, 1);
    const json = JSON.parse(res.stdout);
    assert.equal(json.status, "rejected");
    assert.ok(json.artifacts[0].matched_symbols.includes("SELUNE_NONPROD_ABLATION_ARTIFACT"));
    assert.ok(json.artifacts[0].matched_sections.includes(".selune_nonprod_ablation"));
  });

  test("NEGATIVE CONTROL: rejects STRIPPED ablation ELF from release via section/string scan", () => {
    const res = spawnSync(GUARD_SCRIPT, ["--mode", "release", "--json", ablStrippedElfPath], {
      encoding: "utf8",
    });
    assert.equal(res.status, 1);
    const json = JSON.parse(res.stdout);
    assert.equal(json.status, "rejected");
    assert.ok(json.artifacts[0].matched_strings.includes("SELUNE_NONPROD_ABLATION_ARTIFACT"));
  });

  test("NEGATIVE CONTROL: rejects ELF linking forbidden benchmark-only switch (verify_r_flag)", () => {
    const res = spawnSync(GUARD_SCRIPT, ["--mode", "release", "--json", switchElfPath], {
      encoding: "utf8",
    });
    assert.equal(res.status, 1);
    const json = JSON.parse(res.stdout);
    assert.equal(json.status, "rejected");
    assert.ok(
      json.artifacts[0].matched_symbols.includes(
        "mbcrypto_test_sign_scalar_with_verify_r_flag"
      )
    );
  });

  test("ablation mode verifies marker + rejects reused production Build-ID", () => {
    const okRes = spawnSync(
      GUARD_SCRIPT,
      [
        "--mode",
        "ablation",
        "--production-build-id",
        prodElfBuildId,
        "--production-sha256",
        prodElfSha,
        "--json",
        ablElfPath,
      ],
      { encoding: "utf8" }
    );
    assert.equal(okRes.status, 0);

    const dupRes = spawnSync(
      GUARD_SCRIPT,
      [
        "--mode",
        "ablation",
        "--production-build-id",
        ablElfBuildId,
        "--json",
        ablElfPath,
      ],
      { encoding: "utf8" }
    );
    assert.equal(dupRes.status, 1);
    const json = JSON.parse(dupRes.stdout);
    assert.ok(json.artifacts[0].reasons.includes("ablation_reuses_production_build_id"));
  });
});

describe("3. SFC-006 / SFC-007 / SFC-036 Release Gate Positive & Negative Controls", () => {
  test("admits complete 4-cell bundle ONLY with authoritative per-host pins, live dual-arch CFP-020 ELFs, independent invariant/timing receipts, and digest-pinned paired arrays", () => {
    const bundle = makeCompleteValidBundle(
      prodElfSha,
      prodElfBuildId,
      ablElfSha,
      ablElfBuildId,
      0.99
    );
    const res = verifySfcLatencyGate(bundle, makeAuthoritativeOptions());
    assert.equal(
      res.verdict,
      "admitted",
      `Unexpected rejections: ${JSON.stringify(res.rejections)} owed_cells: ${JSON.stringify(res.owed_cells)} owed_evidence: ${JSON.stringify(res.owed_evidence)}`
    );
    assert.equal(res.rejections.length, 0);
    assert.equal(res.owed_cells.length, 0);
    assert.equal(res.owed_evidence.length, 0);
  });

  test("NEGATIVE CONTROL (R1-#5): omitting live CFP-020 release ELF path MUST NOT admit (classified strictly as owed)", () => {
    const bundle = makeCompleteValidBundle();
    const opts = makeAuthoritativeOptions();
    opts.hostPins.arm64.prod_elf_path = null;
    const res = verifySfcLatencyGate(bundle, opts);
    assert.equal(res.verdict, "owed");
    assert.equal(res.rejections.length, 0);
    assert.ok(
      res.owed_evidence.some((e) => e.includes("live_cfp020_release_elf_verification_owed"))
    );
  });

  test("NEGATIVE CONTROL (R1-#5): omitting live CFP-020 ablation ELF path MUST NOT admit (classified strictly as owed)", () => {
    const bundle = makeCompleteValidBundle();
    const opts = makeAuthoritativeOptions();
    opts.hostPins.x86_64.abl_elf_path = null;
    const res = verifySfcLatencyGate(bundle, opts);
    assert.equal(res.verdict, "owed");
    assert.equal(res.rejections.length, 0);
    assert.ok(
      res.owed_evidence.some((e) => e.includes("live_cfp020_ablation_elf_verification_owed"))
    );
  });

  test("NEGATIVE CONTROL (R1-#5): omitting authoritative hostPins (even with self-asserted bundle.timing_expected_bindings) MUST NOT admit", () => {
    const bundle = makeCompleteValidBundle();
    bundle.timing_expected_bindings = {
      arm64: { binary_sha256: prodElfSha, mbcrypto_c_sha256: AUTHORITATIVE_MBCRYPTO_SHA },
      x86_64: { binary_sha256: x86ProdElfSha, mbcrypto_c_sha256: AUTHORITATIVE_MBCRYPTO_SHA },
    };
    const res = verifySfcLatencyGate(bundle, {});
    assert.equal(res.verdict, "owed");
    assert.ok(res.owed_evidence.some((e) => e.includes("missing_authoritative_host_pins")));
  });

  test("NEGATIVE CONTROL (R1-#5): timing cell binary/source mismatch vs authoritative hostPins REJECTED even if bundle.timing_expected_bindings agrees", () => {
    const bundle = makeCompleteValidBundle();
    const fakeSha = "d".repeat(64);
    bundle.timing_expected_bindings = {
      x86_64: { binary_sha256: fakeSha, mbcrypto_c_sha256: fakeSha },
    };
    bundle.timing_cells.x86_64_idle.binary_sha256 = fakeSha;
    bundle.timing_cells.x86_64_idle.mbcrypto_c_sha256 = fakeSha;
    const res = verifySfcLatencyGate(bundle, makeAuthoritativeOptions());
    assert.equal(res.verdict, "rejected");
    assert.ok(res.rejections.some((r) => r.includes("timing_cell_binary_sha256_mismatch:x86_64_idle")));
    assert.ok(res.rejections.some((r) => r.includes("timing_cell_mbcrypto_sha256_mismatch:x86_64_idle")));
  });

  test("NEGATIVE CONTROL (R1-#5): self-asserted invariant booleans without independent on-disk receipt MUST NOT admit (owed)", () => {
    const bundle = makeCompleteValidBundle();
    delete bundle.production_invariants_by_arch.arm64.receipt_id;
    delete bundle.production_invariants_by_arch.arm64.receipt_sha256;
    const opts = makeAuthoritativeOptions();
    opts.hostPins.arm64.invariant_receipt_path = null;
    const res = verifySfcLatencyGate(bundle, opts);
    assert.equal(res.verdict, "owed");
    assert.ok(
      res.owed_evidence.some((e) => e.includes("independent_invariant_receipt_owed"))
    );
  });

  test("NEGATIVE CONTROL (R1-#5): independent invariant receipt containing bare {pass:true} without concrete probes or wrong digest MUST be rejected", () => {
    const bareInvPath = path.join(TEST_ELF_DIR, "bare-inv-arm64.json");
    const bareInvSha = writeJsonAndDigest(bareInvPath, {
      schema: "silverfire.sfc036.invariant-receipt.v1",
      evidence_ceiling: "L0",
      promotes_to_ct: false,
      receipt_id: "sfc036-inv-arm64-bare-001",
      arch: "arm64",
      measured_elf_sha256: prodElfSha,
      measured_gnu_build_id: prodElfBuildId,
      mbcrypto_c_sha256: AUTHORITATIVE_MBCRYPTO_SHA,
      invariants: {
        vault: { pass: true },
        sf02: { pass: true },
        dit: { pass: true },
        wipe_readback: { pass: true },
        stored_key_verify: { pass: true },
        cfp003_withhold: { pass: true },
      },
    });
    const bundle = makeCompleteValidBundle();
    bundle.production_invariants_by_arch.arm64.receipt_id = "sfc036-inv-arm64-bare-001";
    bundle.production_invariants_by_arch.arm64.receipt_sha256 = bareInvSha;
    const opts = makeAuthoritativeOptions();
    opts.hostPins.arm64.invariant_receipt_path = bareInvPath;
    const res = verifySfcLatencyGate(bundle, opts);
    assert.equal(res.verdict, "rejected");
    assert.ok(res.rejections.some((r) => r.includes("missing_concrete_probe_evidence")));

    // Digest tamper check
    const b2 = makeCompleteValidBundle();
    b2.production_invariants_by_arch.arm64.receipt_sha256 = "e".repeat(64);
    const res2 = verifySfcLatencyGate(b2, makeAuthoritativeOptions());
    assert.equal(res2.verdict, "rejected");
    assert.ok(res2.rejections.some((r) => r.includes("invariant_receipt_sha256_mismatch")));
  });

  test("NEGATIVE CONTROL (R1-#5): missing independent timing receipt MUST NOT admit (owed), and aliased timing receipt MUST be rejected", () => {
    const bMissing = makeCompleteValidBundle();
    delete bMissing.timing_cells.arm64_idle.receipt_id;
    delete bMissing.timing_cells.arm64_idle.receipt_sha256;
    const optsMissing = makeAuthoritativeOptions();
    optsMissing.hostPins.arm64.timing_receipt_paths.arm64_idle = null;
    const rMissing = verifySfcLatencyGate(bMissing, optsMissing);
    assert.equal(rMissing.verdict, "owed");
    assert.ok(
      rMissing.owed_evidence.some((e) => e.includes("independent_timing_receipt_owed:arm64_idle"))
    );

    const bAlias = makeCompleteValidBundle();
    bAlias.timing_cells.arm64_saturated_16w.receipt_id = bAlias.timing_cells.arm64_idle.receipt_id;
    bAlias.timing_cells.arm64_saturated_16w.receipt_sha256 =
      bAlias.timing_cells.arm64_idle.receipt_sha256;
    const optsAlias = makeAuthoritativeOptions();
    optsAlias.hostPins.arm64.timing_receipt_paths.arm64_saturated_16w =
      timingReceipts.arm64_idle.path;
    const rAlias = verifySfcLatencyGate(bAlias, optsAlias);
    assert.equal(rAlias.verdict, "rejected");
    assert.ok(rAlias.rejections.some((r) => r.includes("timing_receipt_aliased:arm64_saturated_16w")));
  });

  test("NEGATIVE CONTROL (R1-#5): summary-only latency cell (omitting raw paired sample arrays) MUST NOT admit (strictly owed)", () => {
    const bundle = makeCompleteValidBundle();
    delete bundle.latency.cells["arm64/secp256k1"].baseline_samples;
    delete bundle.latency.cells["arm64/secp256k1"].candidate_samples;
    const res = verifySfcLatencyGate(bundle, makeAuthoritativeOptions());
    assert.equal(res.verdict, "owed");
    assert.equal(res.rejections.length, 0);
    assert.ok(res.owed_cells.includes("arm64/secp256k1"));
    assert.ok(
      res.checks.sfc007_latency.owed_reasons["arm64/secp256k1"].includes(
        "summary_only_raw_paired_samples_owed"
      )
    );
  });

  test("NEGATIVE CONTROL (R1-#5): unpinned raw sample arrays classified strictly as owed; tampered sample digest REJECTED", () => {
    const bUnpinned = makeCompleteValidBundle();
    delete bUnpinned.latency.cells["arm64/p256"].baseline_samples_sha256;
    const rUnpinned = verifySfcLatencyGate(bUnpinned, makeAuthoritativeOptions());
    assert.equal(rUnpinned.verdict, "owed");
    assert.ok(rUnpinned.owed_cells.includes("arm64/p256"));
    assert.ok(
      rUnpinned.checks.sfc007_latency.owed_reasons["arm64/p256"].includes(
        "missing_baseline_samples_sha256_pin"
      )
    );

    const bTampered = makeCompleteValidBundle();
    bTampered.latency.cells["arm64/p256"].candidate_samples[0] += 0.001;
    const rTampered = verifySfcLatencyGate(bTampered, makeAuthoritativeOptions());
    assert.equal(rTampered.verdict, "rejected");
    assert.ok(
      rTampered.rejections.some((r) => r.includes("candidate_samples_sha256_mismatch"))
    );
  });

  test("NEGATIVE CONTROL (R1-#5): omitted C-reference block or summary-only C-reference MUST NOT admit (owed); tampered C-ref digest REJECTED", () => {
    const bNoCRef = makeCompleteValidBundle();
    delete bNoCRef.latency.cells["x86_64/p256"].vs_c_reference;
    const rNoCRef = verifySfcLatencyGate(bNoCRef, makeAuthoritativeOptions());
    assert.equal(rNoCRef.verdict, "owed");
    assert.ok(rNoCRef.owed_cells.includes("x86_64/p256"));
    assert.ok(
      rNoCRef.checks.sfc007_latency.owed_reasons["x86_64/p256"].includes(
        "missing_c_reference_evaluation"
      )
    );

    const bSummaryCRef = makeCompleteValidBundle();
    delete bSummaryCRef.latency.cells["x86_64/secp256k1"].c_reference_samples;
    const rSummaryCRef = verifySfcLatencyGate(bSummaryCRef, makeAuthoritativeOptions());
    assert.equal(rSummaryCRef.verdict, "owed");
    assert.ok(rSummaryCRef.owed_cells.includes("x86_64/secp256k1"));
    assert.ok(
      rSummaryCRef.checks.sfc007_latency.owed_reasons["x86_64/secp256k1"].includes(
        "c_ref:summary_only_raw_c_reference_samples_owed"
      )
    );

    const bBadCRefSha = makeCompleteValidBundle();
    bBadCRefSha.latency.cells["x86_64/secp256k1"].c_reference_samples_sha256 = "f".repeat(64);
    const rBadCRefSha = verifySfcLatencyGate(bBadCRefSha, makeAuthoritativeOptions());
    assert.equal(rBadCRefSha.verdict, "rejected");
    assert.ok(
      rBadCRefSha.rejections.some((r) => r.includes("c_reference_samples_sha256_mismatch"))
    );
  });

  test("NEGATIVE CONTROL: rejects ablation marker present in live production ELF", () => {
    const bundle = makeCompleteValidBundle(
      ablElfSha,
      ablElfBuildId,
      "f".repeat(64),
      "deadbeef",
      0.95
    );
    const opts = makeAuthoritativeOptions();
    opts.hostPins.arm64.production_elf_sha256 = ablElfSha;
    opts.hostPins.arm64.production_gnu_build_id = ablElfBuildId;
    opts.hostPins.arm64.ablation_elf_sha256 = "f".repeat(64);
    opts.hostPins.arm64.ablation_gnu_build_id = "deadbeef";
    opts.hostPins.arm64.prod_elf_path = ablElfPath;
    const res = verifySfcLatencyGate(bundle, opts);
    assert.equal(res.verdict, "rejected");
    assert.ok(res.rejections.some((r) => r.includes("cfp020_release_elf_rejected")));
  });

  test("NEGATIVE CONTROL: rejects missing attribution receipt ID", () => {
    const bundle = makeCompleteValidBundle();
    bundle.attribution_receipt_id = "";
    bundle.latency.attribution_receipt_id = "";
    const res = verifySfcLatencyGate(bundle, makeAuthoritativeOptions());
    assert.equal(res.verdict, "rejected");
    assert.ok(res.rejections.some((r) => r.includes("missing_attribution_receipt_id")));
  });

  test("NEGATIVE CONTROL: rejects non-independent attribution receipt ID (same as latency run ID)", () => {
    const bundle = makeCompleteValidBundle();
    bundle.latency.attribution_receipt_id = bundle.latency.latency_receipt_id;
    const res = verifySfcLatencyGate(bundle, makeAuthoritativeOptions());
    assert.equal(res.verdict, "rejected");
    assert.ok(res.rejections.some((r) => r.includes("non_independent_attribution_receipt")));
  });

  test("NEGATIVE CONTROL: rejects invariant failure on a 15% FASTER build (SFC-036)", () => {
    for (const invName of ["sf02", "dit", "wipe_readback", "cfp003_withhold"]) {
      const faster = makeCompleteValidBundle(
        prodElfSha,
        prodElfBuildId,
        ablElfSha,
        ablElfBuildId,
        0.85
      );
      faster.production_invariants_by_arch.arm64[invName].pass = false;
      const res = verifySfcLatencyGate(faster, makeAuthoritativeOptions());
      assert.equal(res.verdict, "rejected");
      assert.ok(res.rejections.some((r) => r.includes(`invariant_failed:${invName}`)));
    }
  });

  test("NEGATIVE CONTROL: rejects invariant report measured on a different binary SHA-256", () => {
    const bundle = makeCompleteValidBundle();
    bundle.production_invariants_by_arch.arm64.measured_elf_sha256 = "9".repeat(64);
    const res = verifySfcLatencyGate(bundle, makeAuthoritativeOptions());
    assert.equal(res.verdict, "rejected");
    assert.ok(res.rejections.some((r) => r.includes("invariant_elf_sha256_mismatch")));
  });

  test("NEGATIVE CONTROL: UCB > 1.02 regression withholds closure as owed (and rejects forged pass)", () => {
    const regBundle = makeCompleteValidBundle();
    const regPairs = makePairedSamples(100, 14.5, 1.04, 0.01, 0x7777);
    regBundle.latency.cells["arm64/secp256k1"].baseline_samples = regPairs.baseline;
    regBundle.latency.cells["arm64/secp256k1"].baseline_samples_sha256 =
      computeSampleArraySha256(regPairs.baseline);
    regBundle.latency.cells["arm64/secp256k1"].candidate_samples = regPairs.candidate;
    regBundle.latency.cells["arm64/secp256k1"].candidate_samples_sha256 =
      computeSampleArraySha256(regPairs.candidate);
    regBundle.latency.cells["arm64/secp256k1"].guarded_vs_baseline = evaluatePairedCell({
      cell_id: "arm64/secp256k1",
      baseline_samples: regPairs.baseline,
      candidate_samples: regPairs.candidate,
      seed: regBundle.latency.cells["arm64/secp256k1"].seed,
    });
    const resOwed = verifySfcLatencyGate(regBundle, makeAuthoritativeOptions());
    assert.equal(resOwed.verdict, "owed");
    assert.ok(resOwed.owed_cells.includes("arm64/secp256k1"));

    regBundle.latency.cells["arm64/secp256k1"].guarded_vs_baseline.status = "pass";
    const resForged = verifySfcLatencyGate(regBundle, makeAuthoritativeOptions());
    assert.equal(resForged.verdict, "rejected");
    assert.ok(
      resForged.rejections.some((r) =>
        r.includes("claimed_pass_contradicts_raw_bca_recompute")
      )
    );
  });

  test("NEGATIVE CONTROL: rejects missing unexplained_residual_us field", () => {
    const bundle = makeCompleteValidBundle();
    delete bundle.cells["arm64/secp256k1"].unexplained_residual_us;
    const res = verifySfcLatencyGate(bundle, makeAuthoritativeOptions());
    assert.equal(res.verdict, "rejected");
    assert.ok(res.rejections.some((r) => r.includes("missing_unexplained_residual")));
  });

  test("NEGATIVE CONTROL: rejects double-counted stages (sum + residual != total)", () => {
    const bundle = makeCompleteValidBundle();
    bundle.cells["arm64/p256"].exclusive_stages.point_mul_base_ct.median_us += 5.0;
    bundle.cells["arm64/p256"].sum_exclusive_stages_us += 5.0;
    const res = verifySfcLatencyGate(bundle, makeAuthoritativeOptions());
    assert.equal(res.verdict, "rejected");
    assert.ok(res.rejections.some((r) => r.includes("stage_accounting_mismatch")));
  });

  test("NEGATIVE CONTROL: rejects omitted timing cell and L0 promotes_to_ct=true", () => {
    const b1 = makeCompleteValidBundle();
    delete b1.timing_cells.x86_64_saturated_16w;
    const r1 = verifySfcLatencyGate(b1, makeAuthoritativeOptions());
    assert.equal(r1.verdict, "rejected");
    assert.ok(r1.rejections.some((r) => r.includes("missing_timing_cell:x86_64_saturated_16w")));

    const b2 = makeCompleteValidBundle();
    b2.timing_cells.arm64_idle.promotes_to_ct = true;
    const r2 = verifySfcLatencyGate(b2, makeAuthoritativeOptions());
    assert.equal(r2.verdict, "rejected");
    assert.ok(r2.rejections.some((r) => r.includes("l0_promotes_to_ct_forbidden")));
  });

  test("NEGATIVE CONTROL: rejects targeting permanent NonUpgradableEvidence row", () => {
    const bundle = makeCompleteValidBundle();
    bundle.closes = ["WasmSign048ErasureBoundary"];
    const res = verifySfcLatencyGate(bundle, makeAuthoritativeOptions());
    assert.equal(res.verdict, "rejected");
    assert.ok(
      res.rejections.some((r) =>
        r.includes("immutable_boundary_targeted:WasmSign048ErasureBoundary")
      )
    );
  });

  test("NEGATIVE CONTROL: rejects ablation artifact reusing production Build-ID", () => {
    const bundle = makeCompleteValidBundle(prodElfSha, prodElfBuildId, ablElfSha, prodElfBuildId);
    const res = verifySfcLatencyGate(bundle, makeAuthoritativeOptions());
    assert.equal(res.verdict, "rejected");
    assert.ok(res.rejections.some((r) => r.includes("ablation_reuses_production_identity")));
  });

  test("CLI exit codes: 0 on admitted (with authoritative --host-pins), 2 on owed (without --host-pins), 1 on rejected", () => {
    const tmpAdmitted = path.join(TEST_ELF_DIR, "bundle-admitted.json");
    const tmpRejected = path.join(TEST_ELF_DIR, "bundle-rejected.json");
    const tmpPins = path.join(TEST_ELF_DIR, "host-pins.json");
    const valid = makeCompleteValidBundle();
    fs.writeFileSync(tmpAdmitted, JSON.stringify(valid));
    fs.writeFileSync(tmpPins, JSON.stringify(makeAuthoritativeOptions().hostPins));

    const okRun = spawnSync("node", [VERIFY_SCRIPT, "--receipt", tmpAdmitted, "--host-pins", tmpPins], {
      encoding: "utf8",
    });
    assert.equal(okRun.status, 0, `Expected exit 0, got ${okRun.status}: ${okRun.stdout} ${okRun.stderr}`);

    // Without --host-pins (and without live ELFs), MUST exit 2 (owed), NEVER 0!
    const owedRun = spawnSync("node", [VERIFY_SCRIPT, "--receipt", tmpAdmitted], {
      encoding: "utf8",
    });
    assert.equal(owedRun.status, 2);

    const bad = structuredClone(valid);
    delete bad.cells["arm64/secp256k1"].unexplained_residual_us;
    fs.writeFileSync(tmpRejected, JSON.stringify(bad));
    const badRun = spawnSync("node", [VERIFY_SCRIPT, "--receipt", tmpRejected, "--host-pins", tmpPins], {
      encoding: "utf8",
    });
    assert.equal(badRun.status, 1);
  });
});

describe("4. Live Baseline Attribution Receipt Verification (muninn v0.4.0)", () => {
  test("baseline receipt passes CFP-020, SFC-006, and muninn SFC-036 invariants while honestly marking Wave 2 x86_64 & live closure evidence owed", () => {
    if (!fs.existsSync(BASELINE_RECEIPT_PATH)) {
      assert.fail(`Expected baseline receipt missing: ${BASELINE_RECEIPT_PATH}`);
    }
    const receipt = JSON.parse(fs.readFileSync(BASELINE_RECEIPT_PATH, "utf8"));
    const res = verifySfcLatencyGate(receipt, { attributionOnly: true });
    assert.equal(
      res.rejections.length,
      0,
      `Baseline attribution receipt had integrity rejections: ${JSON.stringify(res.rejections)}`
    );
    assert.equal(res.verdict, "owed");
    assert.deepEqual(res.owed_cells.sort(), ["x86_64/p256", "x86_64/secp256k1"]);
    assert.equal(receipt.evidence_ceiling, "L0");
    assert.equal(receipt.promotes_to_ct, false);
    assert.equal(receipt.ablation_artifact.cfp020_marker, "SELUNE_NONPROD_ABLATION_ARTIFACT");
    assert.equal(receipt.ablation_artifact.loader_release_rejection_verified, true);
    assert.ok(receipt.cells["arm64/secp256k1"].pairs >= 100);
    assert.ok(receipt.cells["arm64/p256"].pairs >= 100);
  });
});
