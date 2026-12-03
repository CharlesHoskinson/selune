#!/usr/bin/env node
/**
 * Silverfire v0.4.0 — Guarded Signing Latency & Invariant-Preservation Gate
 * Requirements: SFC-006, SFC-007, SFC-036, CFP-003, CFP-004, CFP-020, SFC-021
 *
 * Enforces fail-closed admission rules before admitting any latency receipt:
 *   1. Strict L0-L3 non-upgradable evidence lattice (`evidence_ceiling: "L0"`,
 *      `promotes_to_ct: false` on all timing/dudect/latency receipts) and ban on
 *      targeting permanent NonUpgradableEvidence rows.
 *   2. CFP-020 ablation isolation: production ELF passes `ablation_marker_guard.sh`
 *      (`--mode release`) with zero `SELUNE_NONPROD_ABLATION_ARTIFACT` or
 *      benchmark-only switches; ablation ELF carries distinct identity & marker.
 *   3. SFC-006 exclusive cost attribution: requires attribution receipt ID &
 *      digest, cold/hot separation, all required exclusive stages, explicit
 *      `unexplained_residual_us`, and exact zero-double-counting accounting.
 *   4. SFC-036 invariant preservation: requires verified pass of ALL registered
 *      invariants (`vault`, `sf02`, `dit`, `wipe_readback`, `stored_key_verify`,
 *      `cfp003_withhold`) bound to the EXACT measured production ELF SHA-256,
 *      PLUS all four registered native timing cells (`arm64_idle`,
 *      `arm64_saturated_16w`, `x86_64_idle`, `x86_64_saturated_16w`).
 *   5. SFC-007 latency budget: enforces 100+ retained pairs, 10,000+ BCa
 *      resamples, `UCB <= 1.02` vs frozen baseline `29dfe2d` for both median
 *      and p95 across all four arch/curve cells, and independent receipt-derived
 *      C-reference budgets — recording misses honestly as `"owed"`.
 *
 * Exit codes:
 *   0  verdict == "admitted" (or "owed" when --allow-owed-report is passed)
 *   1  verdict == "rejected" (integrity, invariant, CFP-020, or lattice defect)
 *   2  verdict == "owed" (all integrity/invariant gates passed, latency closure owed)
 */

import crypto from "node:crypto";
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  PREREGISTERED_SFC007_POLICY,
  computeBcaRatioUcb,
  deriveCReferenceBudget,
  evaluatePairedCell,
} from "../../examples/oracles/ecdsa/bench/bootstrap_bca.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(__dirname, "../..");
const DEFAULT_GUARD_SCRIPT = path.join(REPO_ROOT, "tools/bench/ablation_marker_guard.sh");

export const REQUIRED_TIMING_CELLS = Object.freeze([
  "arm64_idle",
  "arm64_saturated_16w",
  "x86_64_idle",
  "x86_64_saturated_16w",
]);

export const REQUIRED_EXCLUSIVE_STAGES = Object.freeze([
  "vault_hot_lease_and_release",
  "rfc6979_fixed_window_drbg",
  "dit_enter_readback_restore",
  "point_mul_base_ct",
  "scalar_arith_and_norm",
  "wipe_volatile_readback",
  "sf02_r_from_k_check",
  "pthread_sigmask_guard",
]);

export const REQUIRED_INVARIANTS = Object.freeze([
  "vault",
  "sf02",
  "dit",
  "wipe_readback",
  "stored_key_verify",
  "cfp003_withhold",
]);

// Permanent NonUpgradableEvidence rows from design.md (must NEVER appear in closes/upgrades).
export const PERMANENT_BOUNDARY_ROWS = new Set([
  "A1_ECDLP",
  "A2_SHA256_CR",
  "A2b_SHA256_RO",
  "A3_HMAC_SHA256_PRF",
  "A4_HardwareMicroarch",
  "A5_SingleFaultSelfVerify",
  "InstA1Ecdlp",
  "InstA2Sha256Cr",
  "InstA2bSha256Ro",
  "InstA3HmacSha256Prf",
  "InstA4HardwareMicroarch",
  "InstA5SingleFaultSelfVerify",
  "JasminSf023",
  "JasminSf024",
  "WasmSign030BrowserTrustBoundaries",
  "WasmSign047ProcessPlacementBoundary",
  "WasmSign048ErasureBoundary",
  "WasmSign049WholeStoreFreshnessBoundary",
  "WasmSign048",
  "WasmSign049",
  "NonUpgradableAssumptions",
  "LeanCoreStdlib",
  "MulticoreTrustBoundary",
  "A1_KernelMadvDontforkEnforcement",
  "A2_HostMicroarchUnderSaturation",
  "InstA1KernelMadvDontfork",
  "InstA2HostMicroarchSaturation",
  "A1_ScriptHookFidelity",
  "A2_CryptoHardnessConway",
  "InstA1ScriptHookFidelity",
  "InstA2CryptoHardnessConway",
  "ClReq041",
  "ClReq042",
  "ClReq044",
  "ClReq045",
  "ClReq046",
  "ClReq047",
  "ClReq048",
  "ClReq049",
  "ClReq063",
  "ClReq065",
]);

const HEX64_RE = /^[0-9a-f]{64}$/i;

function isHex64(v) {
  return typeof v === "string" && HEX64_RE.test(v);
}

function sha256File(filePath) {
  return crypto.createHash("sha256").update(fs.readFileSync(filePath)).digest("hex");
}

function checkL0LatticeFields(obj, scopeLabel, rejections) {
  if (!obj || typeof obj !== "object") return;
  if (obj.evidence_ceiling !== undefined && obj.evidence_ceiling !== "L0") {
    rejections.push(`${scopeLabel}:invalid_evidence_ceiling:${obj.evidence_ceiling}`);
  }
  if (obj.promotes_to_ct !== false) {
    rejections.push(`${scopeLabel}:l0_promotes_to_ct_forbidden`);
  }
  if (obj.promotesToConstantTimeProof === true) {
    rejections.push(`${scopeLabel}:l0_promotes_to_ct_forbidden`);
  }
  for (const field of ["closes", "upgrades"]) {
    if (Array.isArray(obj[field])) {
      for (const entry of obj[field]) {
        const id = typeof entry === "string" ? entry : entry && entry.id;
        if (typeof id === "string" && PERMANENT_BOUNDARY_ROWS.has(id)) {
          rejections.push(`${scopeLabel}:immutable_boundary_targeted:${id}`);
        }
      }
    }
  }
}

/**
 * Verify CFP-020 ablation isolation and optional live ELF guard check.
 */
export function verifyCfp020Isolation(bundle, options = {}) {
  const rejections = [];
  const guardScript = options.guardScript ?? DEFAULT_GUARD_SCRIPT;

  const prod = bundle.production_artifact;
  if (!prod || typeof prod !== "object") {
    rejections.push("cfp020:missing_production_artifact");
    return { passed: false, rejections };
  }

  if (!isHex64(prod.elf_sha256)) {
    rejections.push("cfp020:invalid_production_elf_sha256");
  }
  if (typeof prod.gnu_build_id !== "string" || prod.gnu_build_id.trim() === "") {
    rejections.push("cfp020:missing_production_gnu_build_id");
  }
  if (prod.ablation_marker_guard_release_passed !== true) {
    rejections.push("cfp020:production_release_guard_not_passed");
  }

  // Optional live binary verification against ablation_marker_guard.sh.
  const prodElfPath = options.prodElfPath ?? null;
  if (prodElfPath) {
    if (!fs.existsSync(prodElfPath)) {
      rejections.push(`cfp020:prod_elf_missing_on_disk:${prodElfPath}`);
    } else {
      const liveSha = sha256File(prodElfPath);
      if (isHex64(prod.elf_sha256) && liveSha !== prod.elf_sha256.toLowerCase()) {
        rejections.push("cfp020:live_prod_elf_sha256_mismatch");
      }
      const res = spawnSync(guardScript, ["--mode", "release", "--json", prodElfPath], {
        encoding: "utf8",
      });
      if (res.status !== 0) {
        rejections.push("cfp020:cfp020_release_elf_rejected");
      }
    }
  }

  const abl = bundle.ablation_artifact;
  if (!abl || typeof abl !== "object") {
    rejections.push("cfp020:missing_ablation_artifact");
    return { passed: false, rejections };
  }

  if (abl.cfp020_marker !== "SELUNE_NONPROD_ABLATION_ARTIFACT") {
    rejections.push("cfp020:missing_or_wrong_ablation_marker");
  }
  if (abl.synthetic_inputs_only !== true) {
    rejections.push("cfp020:ablation_not_restricted_to_synthetic_inputs");
  }
  if (abl.loader_release_rejection_verified !== true) {
    rejections.push("cfp020:ablation_loader_rejection_not_verified");
  }
  if (!isHex64(abl.elf_sha256)) {
    rejections.push("cfp020:invalid_ablation_elf_sha256");
  } else if (isHex64(prod.elf_sha256) && abl.elf_sha256.toLowerCase() === prod.elf_sha256.toLowerCase()) {
    rejections.push("cfp020:ablation_reuses_production_sha256");
  }
  if (typeof abl.gnu_build_id !== "string" || abl.gnu_build_id.trim() === "") {
    rejections.push("cfp020:missing_ablation_gnu_build_id");
  } else if (
    typeof prod.gnu_build_id === "string" &&
    abl.gnu_build_id.toLowerCase() === prod.gnu_build_id.toLowerCase()
  ) {
    rejections.push("cfp020:ablation_reuses_production_identity");
  }

  const ablElfPath = options.ablElfPath ?? null;
  if (ablElfPath) {
    if (!fs.existsSync(ablElfPath)) {
      rejections.push(`cfp020:abl_elf_missing_on_disk:${ablElfPath}`);
    } else {
      const ablCheck = spawnSync(
        guardScript,
        [
          "--mode",
          "ablation",
          "--production-build-id",
          prod.gnu_build_id || "",
          "--production-sha256",
          prod.elf_sha256 || "",
          "--json",
          ablElfPath,
        ],
        { encoding: "utf8" }
      );
      if (ablCheck.status !== 0) {
        rejections.push("cfp020:live_ablation_elf_failed_ablation_guard");
      }
      const negCheck = spawnSync(guardScript, ["--mode", "release", "--json", ablElfPath], {
        encoding: "utf8",
      });
      if (negCheck.status === 0) {
        rejections.push("cfp020:live_ablation_elf_not_rejected_by_release_guard");
      }
    }
  }

  return { passed: rejections.length === 0, rejections };
}

/**
 * Verify SFC-006 exclusive cost attribution and residual accounting integrity.
 */
export function verifyAttributionReceipt(receipt) {
  const rejections = [];
  const measuredCells = [];
  const owedCells = [];

  if (!receipt || typeof receipt !== "object") {
    return {
      passed: false,
      rejections: ["sfc006:missing_attribution_receipt"],
      measured_cells: [],
      owed_cells: [...PREREGISTERED_SFC007_POLICY.required_cells],
    };
  }

  checkL0LatticeFields(receipt, "sfc006", rejections);

  if (
    typeof receipt.attribution_receipt_id !== "string" ||
    receipt.attribution_receipt_id.trim() === ""
  ) {
    rejections.push("sfc006:missing_attribution_receipt_id");
  }
  if (!isHex64(receipt.attribution_receipt_sha256)) {
    rejections.push("sfc006:invalid_attribution_receipt_sha256");
  }

  if (
    !receipt.cold_mlock_vault_admission ||
    receipt.cold_mlock_vault_admission.separated_from_hot_stages !== true
  ) {
    rejections.push("sfc006:cold_mlock_not_separated_from_hot");
  }

  if (
    !receipt.provenance ||
    !Number.isFinite(receipt.provenance.clock_calibration_ns) ||
    receipt.provenance.clock_calibration_ns < 0
  ) {
    rejections.push("sfc006:missing_clock_calibration");
  }

  const cells = receipt.cells;
  if (!cells || typeof cells !== "object") {
    rejections.push("sfc006:missing_cells");
    return { passed: false, rejections, measured_cells: [], owed_cells: [...PREREGISTERED_SFC007_POLICY.required_cells] };
  }

  for (const cellId of PREREGISTERED_SFC007_POLICY.required_cells) {
    const cell = cells[cellId];
    if (!cell || cell.status === "owed") {
      owedCells.push(cellId);
      continue;
    }
    measuredCells.push(cellId);

    const prodE2e = cell.production_e2e_us;
    if (
      !prodE2e ||
      !Number.isFinite(prodE2e.median_us) ||
      prodE2e.median_us <= 0 ||
      !Number.isFinite(prodE2e.p95_us) ||
      prodE2e.p95_us <= 0
    ) {
      rejections.push(`sfc006:${cellId}:invalid_production_e2e_us`);
      continue;
    }

    const stages = cell.exclusive_stages;
    if (!stages || typeof stages !== "object") {
      rejections.push(`sfc006:${cellId}:missing_exclusive_stages`);
      continue;
    }

    let recomputedMedianSum = 0;
    const seenStages = new Set();
    for (const reqStage of REQUIRED_EXCLUSIVE_STAGES) {
      const st = stages[reqStage];
      if (!st || typeof st !== "object") {
        rejections.push(`sfc006:${cellId}:missing_stage:${reqStage}`);
        continue;
      }
      if (seenStages.has(reqStage)) {
        rejections.push(`sfc006:${cellId}:duplicate_stage:${reqStage}`);
      }
      seenStages.add(reqStage);
      if (
        !Number.isFinite(st.median_us) ||
        st.median_us < 0 ||
        !Number.isFinite(st.p95_us) ||
        st.p95_us < 0
      ) {
        rejections.push(`sfc006:${cellId}:invalid_stage_timing:${reqStage}`);
      }
      if (!Number.isFinite(st.stddev_us) || st.stddev_us < 0) {
        rejections.push(`sfc006:${cellId}:missing_stage_uncertainty:${reqStage}`);
      }
      if (typeof st.included_in_prod_e2e !== "boolean") {
        rejections.push(`sfc006:${cellId}:missing_included_flag:${reqStage}`);
      } else if (st.included_in_prod_e2e) {
        recomputedMedianSum += st.median_us;
      }
    }

    // Also include any additional registered exclusive stages marked included_in_prod_e2e.
    for (const [stageId, st] of Object.entries(stages)) {
      if (seenStages.has(stageId)) continue;
      if (st && st.included_in_prod_e2e === true) {
        if (!Number.isFinite(st.median_us) || st.median_us < 0) {
          rejections.push(`sfc006:${cellId}:invalid_extra_stage:${stageId}`);
        } else {
          recomputedMedianSum += st.median_us;
        }
      }
    }

    const residual = cell.unexplained_residual_us;
    if (
      !residual ||
      typeof residual !== "object" ||
      !Number.isFinite(residual.median_us) ||
      !Number.isFinite(residual.p95_us) ||
      !Number.isFinite(residual.mean_us)
    ) {
      rejections.push(`sfc006:${cellId}:missing_unexplained_residual`);
      continue;
    }

    if (!Number.isFinite(cell.sum_exclusive_stages_us)) {
      rejections.push(`sfc006:${cellId}:missing_sum_exclusive_stages_us`);
      continue;
    }

    // Strict zero-double-counting & accounting consistency checks.
    const sumDiff = Math.abs(recomputedMedianSum - cell.sum_exclusive_stages_us);
    if (sumDiff > 0.05) {
      rejections.push(
        `sfc006:${cellId}:stage_sum_mismatch(recomputed=${recomputedMedianSum.toFixed(4)},claimed=${cell.sum_exclusive_stages_us.toFixed(4)})`
      );
    }

    const accountingDiff = Math.abs(
      recomputedMedianSum + residual.median_us - prodE2e.median_us
    );
    if (accountingDiff > 0.05) {
      rejections.push(
        `sfc006:${cellId}:stage_accounting_mismatch(sum+res=${(recomputedMedianSum + residual.median_us).toFixed(4)},total=${prodE2e.median_us.toFixed(4)})`
      );
    }
  }

  return {
    passed: rejections.length === 0,
    rejections,
    measured_cells: measuredCells,
    owed_cells: owedCells,
  };
}

/**
 * Verify SFC-036 invariant preservation on the EXACT measured production ELF SHA-256.
 */
export function verifyProductionInvariants(invariantsBlock, expectedElfSha256, scopeLabel = "sfc036") {
  const rejections = [];

  if (!invariantsBlock || typeof invariantsBlock !== "object") {
    return {
      passed: false,
      rejections: [`${scopeLabel}:missing_production_invariants`],
    };
  }

  if (!isHex64(expectedElfSha256)) {
    rejections.push(`${scopeLabel}:invalid_expected_elf_sha256`);
  }
  if (!isHex64(invariantsBlock.measured_elf_sha256)) {
    rejections.push(`${scopeLabel}:missing_invariant_measured_elf_sha256`);
  } else if (
    isHex64(expectedElfSha256) &&
    invariantsBlock.measured_elf_sha256.toLowerCase() !== expectedElfSha256.toLowerCase()
  ) {
    rejections.push(`${scopeLabel}:invariant_elf_sha256_mismatch`);
  }

  for (const invName of REQUIRED_INVARIANTS) {
    const entry = invariantsBlock[invName];
    if (!entry || typeof entry !== "object") {
      rejections.push(`${scopeLabel}:missing_invariant:${invName}`);
      continue;
    }
    if (entry.pass !== true) {
      rejections.push(`${scopeLabel}:invariant_failed:${invName}`);
    }
    if (invName === "sf02" && entry.tampered_r_rejected === false) {
      rejections.push(`${scopeLabel}:sf02_tampered_r_control_failed`);
    }
    if (invName === "cfp003_withhold" && entry.blinded_profile_active === true) {
      if (entry.entropy_fail_withhold_verified !== true) {
        rejections.push(`${scopeLabel}:cfp003_entropy_fail_withhold_unverified`);
      }
      if (entry.wipe_fail_withhold_verified !== true) {
        rejections.push(`${scopeLabel}:cfp003_wipe_fail_withhold_unverified`);
      }
    }
  }

  return { passed: rejections.length === 0, rejections };
}

/**
 * Verify all four registered native timing/dudect cells (SFC-036, CFP-004).
 * Requires `promotes_to_ct: false` and `evidence_ceiling: "L0"` on every cell.
 */
export function verifyTimingCells(timingCells, expectedBindings = {}) {
  const rejections = [];

  if (!timingCells || typeof timingCells !== "object") {
    return {
      passed: false,
      rejections: ["sfc036:missing_timing_cells"],
    };
  }

  for (const cellName of REQUIRED_TIMING_CELLS) {
    const cell = timingCells[cellName];
    if (!cell || typeof cell !== "object") {
      rejections.push(`sfc036:missing_timing_cell:${cellName}`);
      continue;
    }

    checkL0LatticeFields(cell, `timing:${cellName}`, rejections);

    if (cell.verdict !== "Admitted") {
      rejections.push(`sfc036:timing_cell_not_admitted:${cellName}`);
    }
    if (!Number.isFinite(cell.max_abs_t) || cell.max_abs_t < 0 || cell.max_abs_t >= 4.5) {
      rejections.push(`sfc036:timing_cell_welch_exceeded:${cellName}`);
    }
    if (!Number.isInteger(cell.retained_samples) || cell.retained_samples < 10000) {
      rejections.push(`sfc036:timing_cell_undersampled:${cellName}`);
    }
    if (cell.positive_control_detected !== true) {
      rejections.push(`sfc036:timing_cell_positive_control_missing:${cellName}`);
    }
    if (!isHex64(cell.binary_sha256)) {
      rejections.push(`sfc036:timing_cell_invalid_binary_sha256:${cellName}`);
    } else {
      const archKey = cellName.startsWith("arm64") ? "arm64" : "x86_64";
      const expectedSha = expectedBindings[archKey]?.binary_sha256;
      if (isHex64(expectedSha) && cell.binary_sha256.toLowerCase() !== expectedSha.toLowerCase()) {
        rejections.push(`sfc036:timing_cell_binary_sha256_mismatch:${cellName}`);
      }
      const expectedMbc = expectedBindings[archKey]?.mbcrypto_c_sha256;
      if (
        isHex64(expectedMbc) &&
        isHex64(cell.mbcrypto_c_sha256) &&
        cell.mbcrypto_c_sha256.toLowerCase() !== expectedMbc.toLowerCase()
      ) {
        rejections.push(`sfc036:timing_cell_mbcrypto_sha256_mismatch:${cellName}`);
      }
    }
  }

  return { passed: rejections.length === 0, rejections };
}

/**
 * Verify SFC-007 paired latency budget admission across all four arch/curve cells.
 * Structural/integrity tampering -> rejections (fail-closed).
 * Latency misses, missing host cells, undersampling, or degeneracy -> owed.
 */
export function verifyLatencyAdmission(latencyBlock) {
  const rejections = [];
  const owedCells = [];
  const owedReasons = {};

  if (!latencyBlock || typeof latencyBlock !== "object") {
    return {
      passed: false,
      rejections: ["sfc007:missing_latency_block"],
      owed_cells: [...PREREGISTERED_SFC007_POLICY.required_cells],
      owed_reasons: {},
    };
  }

  checkL0LatticeFields(latencyBlock, "sfc007", rejections);

  if (
    typeof latencyBlock.attribution_receipt_id !== "string" ||
    latencyBlock.attribution_receipt_id.trim() === ""
  ) {
    rejections.push("sfc007:missing_attribution_receipt_id");
  }
  if (!isHex64(latencyBlock.attribution_receipt_sha256)) {
    rejections.push("sfc007:invalid_attribution_receipt_sha256");
  }
  if (
    typeof latencyBlock.latency_receipt_id === "string" &&
    latencyBlock.latency_receipt_id.trim() !== "" &&
    latencyBlock.attribution_receipt_id === latencyBlock.latency_receipt_id
  ) {
    rejections.push("sfc007:non_independent_attribution_receipt");
  }
  if (
    latencyBlock.frozen_code_baseline !==
    PREREGISTERED_SFC007_POLICY.frozen_code_baseline
  ) {
    rejections.push("sfc007:wrong_frozen_code_baseline");
  }

  const margin = PREREGISTERED_SFC007_POLICY.guarded_non_inferiority_margin;
  const cells = latencyBlock.cells || {};

  for (const cellId of PREREGISTERED_SFC007_POLICY.required_cells) {
    const cell = cells[cellId];
    const reasons = [];

    if (!cell || typeof cell !== "object" || cell.status === "owed") {
      reasons.push(cell?.reason || "missing_or_owed_cell");
      owedCells.push(cellId);
      owedReasons[cellId] = reasons;
      continue;
    }

    // If raw paired arrays are embedded, recompute BCa live to detect tampered summaries.
    if (Array.isArray(cell.baseline_samples) && Array.isArray(cell.candidate_samples)) {
      const recomputed = evaluatePairedCell({
        cell_id: cellId,
        baseline_samples: cell.baseline_samples,
        candidate_samples: cell.candidate_samples,
        valid_flags: cell.valid_flags ?? null,
        margin,
        resamples:
          cell.bootstrap_resamples ?? PREREGISTERED_SFC007_POLICY.min_bootstrap_resamples,
        min_pairs: PREREGISTERED_SFC007_POLICY.min_retained_pairs,
        seed: cell.seed ?? PREREGISTERED_SFC007_POLICY.default_seed,
      });

      if (
        cell.guarded_vs_baseline?.status === "pass" &&
        recomputed.status !== "pass"
      ) {
        rejections.push(`sfc007:${cellId}:claimed_pass_contradicts_raw_bca_recompute`);
      }

      if (recomputed.status !== "pass") {
        reasons.push(...recomputed.owed_reasons);
      }
    } else {
      const g = cell.guarded_vs_baseline;
      if (!g || typeof g !== "object") {
        rejections.push(`sfc007:${cellId}:missing_guarded_vs_baseline`);
      } else {
        for (const metricName of ["median", "p95"]) {
          const m = g[metricName];
          if (!m || typeof m !== "object") {
            rejections.push(`sfc007:${cellId}:missing_metric:${metricName}`);
            continue;
          }
          if (!Number.isInteger(m.retained_pair_count) || m.retained_pair_count < 100) {
            reasons.push(`${metricName}:insufficient_retained_pairs`);
          }
          if (!Number.isInteger(m.bootstrap_resamples) || m.bootstrap_resamples < 10000) {
            reasons.push(`${metricName}:insufficient_bootstrap_resamples`);
          }
          if (m.degenerate === true) {
            reasons.push(`${metricName}:degenerate_interval`);
          }
          if (!Number.isFinite(m.ucb_one_sided)) {
            reasons.push(`${metricName}:missing_ucb_one_sided`);
          } else if (m.ucb_one_sided > margin) {
            reasons.push(`${metricName}:exceeds_guarded_margin(${m.ucb_one_sided.toFixed(4)}>${margin})`);
          }
        }
      }
    }

    // Check receipt-derived C-reference budget if present.
    if (cell.vs_c_reference) {
      const cr = cell.vs_c_reference;
      if (cr.budget) {
        const bCheck = deriveCReferenceBudget({
          cell_id: cellId,
          ...cr.budget,
          confirmatory_run_id: latencyBlock.latency_receipt_id ?? cr.budget.confirmatory_run_id,
        });
        if (!bCheck.valid) {
          for (const err of bCheck.errors) {
            if (
              err === "missing_attribution_receipt_id" ||
              err === "invalid_attribution_receipt_sha256" ||
              err === "non_independent_attribution_receipt"
            ) {
              rejections.push(`sfc007:${cellId}:c_ref_budget:${err}`);
            } else {
              reasons.push(`c_ref_budget:${err}`);
            }
          }
        } else if (
          Array.isArray(cell.c_reference_samples) &&
          Array.isArray(cell.candidate_samples)
        ) {
          const cMed = computeBcaRatioUcb(cell.c_reference_samples, cell.candidate_samples, {
            quantile: 0.5,
            metric: "median",
            margin: bCheck.derived_margin_ratio_median,
            resamples:
              cell.bootstrap_resamples ?? PREREGISTERED_SFC007_POLICY.min_bootstrap_resamples,
            seed: ((cell.seed ?? PREREGISTERED_SFC007_POLICY.default_seed) ^ 0x33333333) >>> 0,
          });
          const cP95 = computeBcaRatioUcb(cell.c_reference_samples, cell.candidate_samples, {
            quantile: 0.95,
            metric: "p95",
            margin: bCheck.derived_margin_ratio_p95,
            resamples:
              cell.bootstrap_resamples ?? PREREGISTERED_SFC007_POLICY.min_bootstrap_resamples,
            seed: ((cell.seed ?? PREREGISTERED_SFC007_POLICY.default_seed) ^ 0x44444444) >>> 0,
          });
          if (cMed.status !== "pass") reasons.push(`c_ref_median:${cMed.reason}`);
          if (cP95.status !== "pass") reasons.push(`c_ref_p95:${cP95.reason}`);
        } else if (cr.status !== "pass") {
          reasons.push(`c_ref:${cr.reason || "exceeds_derived_c_reference_budget"}`);
        }
      } else if (cr.status !== "pass") {
        reasons.push(`c_ref:${cr.reason || "c_reference_budget_owed"}`);
      }
    }

    if (reasons.length > 0) {
      owedCells.push(cellId);
      owedReasons[cellId] = reasons;
    }
  }

  return {
    passed: rejections.length === 0 && owedCells.length === 0,
    rejections,
    owed_cells: owedCells,
    owed_reasons: owedReasons,
  };
}

/**
 * Run the complete SFC-006 / SFC-007 / SFC-036 / CFP-020 release admission gate.
 */
export function verifySfcLatencyGate(bundle, options = {}) {
  const rejections = [];

  if (!bundle || typeof bundle !== "object") {
    return {
      schema: "silverfire.sfc.latency-gate-result.v1",
      verdict: "rejected",
      evidence_ceiling: "L0",
      promotes_to_ct: false,
      rejections: ["bundle:missing_or_invalid_json"],
      owed_cells: [...PREREGISTERED_SFC007_POLICY.required_cells],
    };
  }

  checkL0LatticeFields(bundle, "bundle", rejections);

  // 1. CFP-020 isolation
  const cfp020 = verifyCfp020Isolation(bundle, options);
  rejections.push(...cfp020.rejections);

  // 2. SFC-006 attribution & residual integrity
  const attributionInput = bundle.attribution ?? bundle;
  const sfc006 = verifyAttributionReceipt(attributionInput);
  rejections.push(...sfc006.rejections);

  // 3. SFC-036 invariant preservation bound to exact measured production ELF SHA-256
  const invReports = {};
  if (bundle.production_invariants_by_arch && typeof bundle.production_invariants_by_arch === "object") {
    for (const arch of ["arm64", "x86_64"]) {
      const expectedSha =
        bundle.production_artifacts_by_arch?.[arch]?.elf_sha256 ??
        bundle.production_artifact?.elf_sha256;
      const r = verifyProductionInvariants(
        bundle.production_invariants_by_arch[arch],
        expectedSha,
        `sfc036:${arch}`
      );
      invReports[arch] = r;
      rejections.push(...r.rejections);
    }
  } else {
    const r = verifyProductionInvariants(
      bundle.production_invariants,
      bundle.production_artifact?.elf_sha256,
      "sfc036"
    );
    invReports.primary = r;
    rejections.push(...r.rejections);
  }

  // 4. SFC-036 / CFP-004 all four native timing cells (skipped only if explicit attribution-only check)
  let timingReport = { passed: true, rejections: [] };
  if (!options.attributionOnly) {
    const expectedBindings = bundle.timing_expected_bindings ?? {};
    timingReport = verifyTimingCells(bundle.timing_cells, expectedBindings);
    rejections.push(...timingReport.rejections);
  }

  // 5. SFC-007 latency admission matrix
  let sfc007 = {
    passed: false,
    rejections: [],
    owed_cells: sfc006.owed_cells,
    owed_reasons: {},
  };
  if (bundle.latency) {
    sfc007 = verifyLatencyAdmission(bundle.latency);
    rejections.push(...sfc007.rejections);
  } else if (!options.attributionOnly) {
    // Attribution-only receipt without paired latency matrix keeps SFC-007 honestly owed.
    sfc007 = {
      passed: false,
      rejections: [],
      owed_cells: [...PREREGISTERED_SFC007_POLICY.required_cells],
      owed_reasons: { all: ["paired_confirmatory_latency_matrix_owed"] },
    };
  }

  let verdict = "admitted";
  if (rejections.length > 0) {
    verdict = "rejected";
  } else if (sfc007.owed_cells.length > 0 || sfc006.owed_cells.length > 0) {
    verdict = "owed";
  }

  const mergedOwedCells = Array.from(
    new Set([...(sfc006.owed_cells || []), ...(sfc007.owed_cells || [])])
  );

  return {
    schema: "silverfire.sfc.latency-gate-result.v1",
    verdict,
    evidence_ceiling: "L0",
    promotes_to_ct: false,
    rejections,
    owed_cells: mergedOwedCells,
    checks: {
      cfp020_isolation: cfp020,
      sfc006_attribution: sfc006,
      sfc036_invariants: invReports,
      sfc036_timing_cells: timingReport,
      sfc007_latency: sfc007,
    },
  };
}

// CLI entrypoint
const isMain =
  process.argv[1] &&
  path.resolve(process.argv[1]) === path.resolve(fileURLToPath(import.meta.url));

if (isMain) {
  const args = process.argv.slice(2);
  let receiptPath = null;
  let prodElfPath = null;
  let ablElfPath = null;
  let attributionOnly = false;
  let allowOwedReport = false;

  for (let i = 0; i < args.length; i += 1) {
    const a = args[i];
    if (a === "--receipt" && args[i + 1]) receiptPath = path.resolve(args[++i]);
    else if (a === "--prod-elf" && args[i + 1]) prodElfPath = path.resolve(args[++i]);
    else if (a === "--abl-elf" && args[i + 1]) ablElfPath = path.resolve(args[++i]);
    else if (a === "--attribution-only") attributionOnly = true;
    else if (a === "--allow-owed-report") allowOwedReport = true;
    else if (a === "-h" || a === "--help") {
      console.log(
        "Usage: node tools/bench/verify_sfc_latency_gate.mjs --receipt PATH " +
          "[--prod-elf PATH] [--abl-elf PATH] [--attribution-only] [--allow-owed-report]"
      );
      process.exit(0);
    }
  }

  if (!receiptPath) {
    console.error("Missing required --receipt PATH");
    process.exit(2);
  }

  const bundle = JSON.parse(fs.readFileSync(receiptPath, "utf8"));
  const result = verifySfcLatencyGate(bundle, {
    prodElfPath,
    ablElfPath,
    attributionOnly,
  });
  console.log(JSON.stringify(result, null, 2));

  if (result.verdict === "admitted") process.exit(0);
  if (result.verdict === "owed") process.exit(allowOwedReport ? 0 : 2);
  process.exit(1);
}
