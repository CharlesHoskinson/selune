#!/usr/bin/env node
/**
 * Silverfire v0.4.0 — Guarded Signing Latency & Invariant-Preservation Gate
 * Requirements: SFC-006, SFC-007, SFC-036, CFP-003, CFP-004, CFP-020, SFC-021
 *
 * Enforces fail-closed admission rules before admitting any latency receipt:
 *   1. Strict L0-L3 non-upgradable evidence lattice (`evidence_ceiling: "L0"`,
 *      `promotes_to_ct: false` on all timing/dudect/latency receipts) and ban on
 *      targeting permanent NonUpgradableEvidence rows.
 *   2. Authoritative per-host ELF & source pins (`options.hostPins` / `--host-pins`)
 *      covering BOTH `arm64` and `x86_64` (NEVER sourced from submitted bundle
 *      self-claims). Any mismatch is `rejected`; missing pins are strictly `owed`.
 *   3. Mandatory live CFP-020 release & ablation ELF verification via
 *      `ablation_marker_guard.sh` on BOTH hosts (never skipped when optional ELF
 *      paths are omitted; omitted ELF paths keep closure strictly `owed`).
 *   4. SFC-006 exclusive cost attribution: requires attribution receipt ID &
 *      digest, cold/hot separation, all required exclusive stages, explicit
 *      `unexplained_residual_us`, and exact zero-double-counting accounting.
 *   5. SFC-036 invariant preservation: requires independent on-disk digest-pinned
 *      invariant receipts with concrete machine-checked probe fields (not bare
 *      self-asserted booleans) bound to the EXACT authoritative production ELF
 *      SHA-256, GNU Build-ID, and `mbcrypto.c` source SHA-256 on BOTH hosts,
 *      PLUS independent distinct on-disk timing receipts for all four registered
 *      native timing cells (`arm64_idle`, `arm64_saturated_16w`, `x86_64_idle`,
 *      `x86_64_saturated_16w`).
 *   6. SFC-007 latency budget: requires digest-pinned raw paired sample arrays
 *      (`baseline_samples`, `candidate_samples`, `c_reference_samples` with exact
 *      SHA-256 pins) for live BCa recomputation (100+ retained pairs, 10,000+ BCa
 *      resamples, `UCB <= 1.02` vs frozen baseline `29dfe2d` AND mandatory
 *      receipt-derived C-reference budgets across all four arch/curve cells).
 *      Summary-only cells or missing evidence are classified strictly as `owed`.
 *
 * Exit codes:
 *   0  verdict == "admitted" (or "owed" when --allow-owed-report is passed)
 *   1  verdict == "rejected" (integrity, invariant, CFP-020, or lattice defect)
 *   2  verdict == "owed" (all integrity/invariant gates passed, closure evidence owed)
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

export const REQUIRED_ARCHES = Object.freeze(["arm64", "x86_64"]);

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

function isNonEmptyString(v) {
  return typeof v === "string" && v.trim() !== "";
}

function sha256File(filePath) {
  return crypto.createHash("sha256").update(fs.readFileSync(filePath)).digest("hex");
}

function readElfBuildId(elfPath) {
  const res = spawnSync("readelf", ["-n", elfPath], { encoding: "utf8" });
  if (res.status !== 0 || typeof res.stdout !== "string") return "";
  const m = res.stdout.match(/Build ID:\s*([0-9a-fA-F]+)/);
  return m ? m[1].toLowerCase() : "";
}

/**
 * Deterministic canonical SHA-256 digest of a numeric sample array.
 */
export function computeSampleArraySha256(samples) {
  if (!Array.isArray(samples)) {
    throw new TypeError("computeSampleArraySha256 expects an Array");
  }
  return crypto.createHash("sha256").update(JSON.stringify(samples)).digest("hex");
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

function resolvePrimaryArch(bundle) {
  const hArch = bundle?.host?.arch;
  if (hArch === "arm64" || hArch === "x86_64") return hArch;
  return "arm64";
}

function getBundleArchArtifact(bundle, kind, arch) {
  const byArchKey =
    kind === "production" ? "production_artifacts_by_arch" : "ablation_artifacts_by_arch";
  const singleKey = kind === "production" ? "production_artifact" : "ablation_artifact";
  if (bundle?.[byArchKey] && typeof bundle[byArchKey] === "object" && bundle[byArchKey][arch]) {
    return bundle[byArchKey][arch];
  }
  if (arch === resolvePrimaryArch(bundle) && bundle?.[singleKey]) {
    return bundle[singleKey];
  }
  return null;
}

/**
 * Validate authoritative per-host ELF & source pins supplied externally (NEVER from bundle).
 * Missing pins classify strictly as `owed`; malformed or contradictory pins are `rejected`.
 */
export function verifyAuthoritativeHostPins(bundle, options = {}) {
  const rejections = [];
  const owed = [];
  const hostPins = options.hostPins ?? null;
  const archesToCheck = options.attributionOnly ? [resolvePrimaryArch(bundle)] : REQUIRED_ARCHES;

  if (!hostPins || typeof hostPins !== "object") {
    for (const arch of REQUIRED_ARCHES) {
      owed.push(`pins:${arch}:missing_authoritative_host_pins`);
    }
    return { passed: false, closure_admissible: false, rejections, owed, resolved_pins: {} };
  }

  const resolvedPins = {};
  for (const arch of REQUIRED_ARCHES) {
    const pin = hostPins[arch];
    if (!pin || typeof pin !== "object") {
      owed.push(`pins:${arch}:missing_authoritative_host_pin`);
      continue;
    }

    const pinErrors = [];
    if (!isNonEmptyString(pin.host)) pinErrors.push(`pins:${arch}:invalid_pin_host`);
    if (!isHex64(pin.production_elf_sha256)) {
      pinErrors.push(`pins:${arch}:invalid_pin_production_elf_sha256`);
    }
    if (!isNonEmptyString(pin.production_gnu_build_id)) {
      pinErrors.push(`pins:${arch}:invalid_pin_production_gnu_build_id`);
    }
    if (!isHex64(pin.ablation_elf_sha256)) {
      pinErrors.push(`pins:${arch}:invalid_pin_ablation_elf_sha256`);
    }
    if (!isNonEmptyString(pin.ablation_gnu_build_id)) {
      pinErrors.push(`pins:${arch}:invalid_pin_ablation_gnu_build_id`);
    }
    if (!isHex64(pin.mbcrypto_c_sha256)) {
      pinErrors.push(`pins:${arch}:invalid_pin_mbcrypto_c_sha256`);
    }
    if (
      isHex64(pin.production_elf_sha256) &&
      isHex64(pin.ablation_elf_sha256) &&
      pin.production_elf_sha256.toLowerCase() === pin.ablation_elf_sha256.toLowerCase()
    ) {
      pinErrors.push(`pins:${arch}:pin_ablation_reuses_production_sha256`);
    }
    if (
      isNonEmptyString(pin.production_gnu_build_id) &&
      isNonEmptyString(pin.ablation_gnu_build_id) &&
      pin.production_gnu_build_id.toLowerCase() === pin.ablation_gnu_build_id.toLowerCase()
    ) {
      pinErrors.push(`pins:${arch}:pin_ablation_reuses_production_build_id`);
    }

    if (pinErrors.length > 0) {
      rejections.push(...pinErrors);
      continue;
    }

    resolvedPins[arch] = {
      host: pin.host,
      production_elf_sha256: pin.production_elf_sha256.toLowerCase(),
      production_gnu_build_id: pin.production_gnu_build_id.toLowerCase(),
      ablation_elf_sha256: pin.ablation_elf_sha256.toLowerCase(),
      ablation_gnu_build_id: pin.ablation_gnu_build_id.toLowerCase(),
      mbcrypto_c_sha256: pin.mbcrypto_c_sha256.toLowerCase(),
      prod_elf_path: pin.prod_elf_path ?? null,
      abl_elf_path: pin.abl_elf_path ?? null,
      invariant_receipt_path: pin.invariant_receipt_path ?? null,
      timing_receipt_paths: pin.timing_receipt_paths ?? null,
    };

    if (!archesToCheck.includes(arch)) continue;

    // Cross-check bundle artifacts and provenance against authoritative pins
    const prod = getBundleArchArtifact(bundle, "production", arch);
    if (prod) {
      if (
        isHex64(prod.elf_sha256) &&
        prod.elf_sha256.toLowerCase() !== resolvedPins[arch].production_elf_sha256
      ) {
        rejections.push(`pins:${arch}:production_elf_sha256_mismatch_vs_authoritative_pin`);
      }
      if (
        isNonEmptyString(prod.gnu_build_id) &&
        prod.gnu_build_id.toLowerCase() !== resolvedPins[arch].production_gnu_build_id
      ) {
        rejections.push(`pins:${arch}:production_gnu_build_id_mismatch_vs_authoritative_pin`);
      }
    }

    const abl = getBundleArchArtifact(bundle, "ablation", arch);
    if (abl) {
      if (
        isHex64(abl.elf_sha256) &&
        abl.elf_sha256.toLowerCase() !== resolvedPins[arch].ablation_elf_sha256
      ) {
        rejections.push(`pins:${arch}:ablation_elf_sha256_mismatch_vs_authoritative_pin`);
      }
      if (
        isNonEmptyString(abl.gnu_build_id) &&
        abl.gnu_build_id.toLowerCase() !== resolvedPins[arch].ablation_gnu_build_id
      ) {
        rejections.push(`pins:${arch}:ablation_gnu_build_id_mismatch_vs_authoritative_pin`);
      }
    }

    const provMbc =
      bundle?.provenance_by_arch?.[arch]?.mbcrypto_c_sha256 ??
      bundle?.provenance?.mbcrypto_c_sha256;
    if (provMbc !== undefined) {
      if (!isHex64(provMbc)) {
        rejections.push(`pins:${arch}:invalid_provenance_mbcrypto_c_sha256`);
      } else if (provMbc.toLowerCase() !== resolvedPins[arch].mbcrypto_c_sha256) {
        rejections.push(`pins:${arch}:provenance_mbcrypto_c_sha256_mismatch_vs_authoritative_pin`);
      }
    } else if (!options.attributionOnly) {
      owed.push(`pins:${arch}:missing_provenance_mbcrypto_c_sha256`);
    }
  }

  return {
    passed: rejections.length === 0,
    closure_admissible: rejections.length === 0 && owed.length === 0,
    rejections,
    owed,
    resolved_pins: resolvedPins,
  };
}

function resolveElfPath(arch, kind, primaryArch, options) {
  const byArch = options.elfPathsByArch?.[arch];
  const pin = options.hostPins?.[arch];
  if (kind === "prod") {
    return (
      byArch?.prodElfPath ??
      pin?.prod_elf_path ??
      (arch === primaryArch ? options.prodElfPath ?? null : null)
    );
  }
  return (
    byArch?.ablElfPath ??
    pin?.abl_elf_path ??
    (arch === primaryArch ? options.ablElfPath ?? null : null)
  );
}

/**
 * Verify CFP-020 ablation isolation and MANDATORY live ELF guard checks.
 * Omitting live ELF paths NEVER silently passes for closure: it records `owed`
 * so closure remains withheld until live `ablation_marker_guard.sh` executes on
 * real ELFs for every required architecture.
 */
export function verifyCfp020Isolation(bundle, options = {}) {
  const rejections = [];
  const owed = [];
  const guardScript = options.guardScript ?? DEFAULT_GUARD_SCRIPT;
  const primaryArch = resolvePrimaryArch(bundle);
  const archesToVerify = options.attributionOnly ? [primaryArch] : REQUIRED_ARCHES;
  const liveVerifiedByArch = {};

  for (const arch of archesToVerify) {
    const scope = archesToVerify.length === 1 && arch === primaryArch ? "cfp020" : `cfp020:${arch}`;
    const prod = getBundleArchArtifact(bundle, "production", arch);
    const abl = getBundleArchArtifact(bundle, "ablation", arch);
    const pin = options.hostPins?.[arch] ?? null;

    if (!prod || typeof prod !== "object") {
      if (arch === primaryArch) {
        rejections.push("cfp020:missing_production_artifact");
      } else {
        owed.push(`${scope}:missing_peer_production_artifact`);
      }
      liveVerifiedByArch[arch] = { prod: false, abl: false };
      continue;
    }

    if (!isHex64(prod.elf_sha256)) {
      rejections.push(`${scope}:invalid_production_elf_sha256`);
    }
    if (!isNonEmptyString(prod.gnu_build_id)) {
      rejections.push(`${scope}:missing_production_gnu_build_id`);
    }
    if (prod.ablation_marker_guard_release_passed !== true) {
      rejections.push(`${scope}:production_release_guard_not_passed`);
    }

    let prodLiveVerified = false;
    const prodElfPath = resolveElfPath(arch, "prod", primaryArch, options);
    if (!prodElfPath) {
      owed.push(`${scope}:live_cfp020_release_elf_verification_owed`);
    } else if (!fs.existsSync(prodElfPath)) {
      rejections.push(`${scope}:prod_elf_missing_on_disk:${prodElfPath}`);
    } else {
      const liveSha = sha256File(prodElfPath);
      const liveBuildId = readElfBuildId(prodElfPath);
      if (isHex64(prod.elf_sha256) && liveSha !== prod.elf_sha256.toLowerCase()) {
        rejections.push(`${scope}:live_prod_elf_sha256_mismatch`);
      }
      if (
        pin &&
        isHex64(pin.production_elf_sha256) &&
        liveSha !== pin.production_elf_sha256.toLowerCase()
      ) {
        rejections.push(`${scope}:live_prod_elf_sha256_mismatch_vs_pin`);
      }
      if (!liveBuildId) {
        rejections.push(`${scope}:live_prod_elf_missing_gnu_build_id`);
      } else {
        if (
          isNonEmptyString(prod.gnu_build_id) &&
          liveBuildId !== prod.gnu_build_id.toLowerCase()
        ) {
          rejections.push(`${scope}:live_prod_elf_build_id_mismatch`);
        }
        if (
          pin &&
          isNonEmptyString(pin.production_gnu_build_id) &&
          liveBuildId !== pin.production_gnu_build_id.toLowerCase()
        ) {
          rejections.push(`${scope}:live_prod_elf_build_id_mismatch_vs_pin`);
        }
      }
      const res = spawnSync(guardScript, ["--mode", "release", "--json", prodElfPath], {
        encoding: "utf8",
      });
      let guardPassed = false;
      if (res.status === 0) {
        try {
          const parsed = JSON.parse(res.stdout);
          guardPassed = parsed && parsed.status === "pass";
        } catch {
          guardPassed = false;
        }
      }
      if (!guardPassed) {
        rejections.push(`${scope}:cfp020_release_elf_rejected`);
      } else {
        prodLiveVerified = true;
      }
    }

    if (!abl || typeof abl !== "object") {
      if (arch === primaryArch) {
        rejections.push("cfp020:missing_ablation_artifact");
      } else {
        owed.push(`${scope}:missing_peer_ablation_artifact`);
      }
      liveVerifiedByArch[arch] = { prod: prodLiveVerified, abl: false };
      continue;
    }

    if (abl.cfp020_marker !== "SELUNE_NONPROD_ABLATION_ARTIFACT") {
      rejections.push(`${scope}:missing_or_wrong_ablation_marker`);
    }
    if (abl.synthetic_inputs_only !== true) {
      rejections.push(`${scope}:ablation_not_restricted_to_synthetic_inputs`);
    }
    if (abl.loader_release_rejection_verified !== true) {
      rejections.push(`${scope}:ablation_loader_rejection_not_verified`);
    }
    if (!isHex64(abl.elf_sha256)) {
      rejections.push(`${scope}:invalid_ablation_elf_sha256`);
    } else if (
      isHex64(prod.elf_sha256) &&
      abl.elf_sha256.toLowerCase() === prod.elf_sha256.toLowerCase()
    ) {
      rejections.push(`${scope}:ablation_reuses_production_sha256`);
    }
    if (!isNonEmptyString(abl.gnu_build_id)) {
      rejections.push(`${scope}:missing_ablation_gnu_build_id`);
    } else if (
      isNonEmptyString(prod.gnu_build_id) &&
      abl.gnu_build_id.toLowerCase() === prod.gnu_build_id.toLowerCase()
    ) {
      rejections.push(`${scope}:ablation_reuses_production_identity`);
    }

    let ablLiveVerified = false;
    const ablElfPath = resolveElfPath(arch, "abl", primaryArch, options);
    if (!ablElfPath) {
      owed.push(`${scope}:live_cfp020_ablation_elf_verification_owed`);
    } else if (!fs.existsSync(ablElfPath)) {
      rejections.push(`${scope}:abl_elf_missing_on_disk:${ablElfPath}`);
    } else {
      const liveAblSha = sha256File(ablElfPath);
      const liveAblBuildId = readElfBuildId(ablElfPath);
      if (isHex64(abl.elf_sha256) && liveAblSha !== abl.elf_sha256.toLowerCase()) {
        rejections.push(`${scope}:live_abl_elf_sha256_mismatch`);
      }
      if (
        pin &&
        isHex64(pin.ablation_elf_sha256) &&
        liveAblSha !== pin.ablation_elf_sha256.toLowerCase()
      ) {
        rejections.push(`${scope}:live_abl_elf_sha256_mismatch_vs_pin`);
      }
      if (!liveAblBuildId) {
        rejections.push(`${scope}:live_abl_elf_missing_gnu_build_id`);
      } else if (
        isNonEmptyString(abl.gnu_build_id) &&
        liveAblBuildId !== abl.gnu_build_id.toLowerCase()
      ) {
        rejections.push(`${scope}:live_abl_elf_build_id_mismatch`);
      }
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
        rejections.push(`${scope}:live_ablation_elf_failed_ablation_guard`);
      }
      const negCheck = spawnSync(guardScript, ["--mode", "release", "--json", ablElfPath], {
        encoding: "utf8",
      });
      if (negCheck.status === 0) {
        rejections.push(`${scope}:live_ablation_elf_not_rejected_by_release_guard`);
      }
      if (ablCheck.status === 0 && negCheck.status !== 0) {
        ablLiveVerified = true;
      }
    }

    liveVerifiedByArch[arch] = { prod: prodLiveVerified, abl: ablLiveVerified };
  }

  return {
    passed: rejections.length === 0,
    closure_admissible: rejections.length === 0 && owed.length === 0,
    rejections,
    owed,
    live_verified_by_arch: liveVerifiedByArch,
  };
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

  if (!isNonEmptyString(receipt.attribution_receipt_id)) {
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
    return {
      passed: false,
      rejections,
      measured_cells: [],
      owed_cells: [...PREREGISTERED_SFC007_POLICY.required_cells],
    };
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

function validateConcreteInvariantProbes(invObj, arch, scopeLabel, rejections) {
  for (const invName of REQUIRED_INVARIANTS) {
    const entry = invObj[invName];
    if (!entry || typeof entry !== "object") {
      rejections.push(`${scopeLabel}:missing_invariant:${invName}`);
      continue;
    }
    if (entry.pass !== true) {
      rejections.push(`${scopeLabel}:invariant_failed:${invName}`);
    }
    if (invName === "vault") {
      if (entry.ws_pool_mlocked !== true || entry.cross_curve_rejected !== true) {
        rejections.push(`${scopeLabel}:vault_missing_concrete_probe_evidence`);
      }
    } else if (invName === "sf02") {
      if (
        entry.positive_split_match !== true ||
        entry.tampered_r_rejected !== true ||
        entry.replay_k_rejected !== true
      ) {
        rejections.push(`${scopeLabel}:sf02_missing_concrete_probe_evidence`);
      }
    } else if (invName === "dit") {
      if (arch === "arm64") {
        if (
          entry.arm_dit_cap !== 1 ||
          entry.caller_dit0_preserved !== true ||
          entry.caller_dit1_preserved !== true
        ) {
          rejections.push(`${scopeLabel}:dit_arm64_missing_concrete_probe_evidence`);
        }
      } else if (
        entry.applicable !== false &&
        entry.doitm_posture_recorded !== true
      ) {
        rejections.push(`${scopeLabel}:dit_x86_64_missing_posture_evidence`);
      }
    } else if (invName === "wipe_readback") {
      const before = Number.isInteger(entry.wipes_before) ? entry.wipes_before : 0;
      if (
        entry.slots_verified_wiped !== true ||
        !Number.isInteger(entry.wipes_after) ||
        entry.wipes_after <= before
      ) {
        rejections.push(`${scopeLabel}:wipe_readback_missing_concrete_probe_evidence`);
      }
    } else if (invName === "stored_key_verify") {
      if (
        entry.pubkeys_match !== true ||
        entry.k1_kat_match !== true ||
        entry.p256_kat_match !== true
      ) {
        rejections.push(`${scopeLabel}:stored_key_verify_missing_concrete_probe_evidence`);
      }
    } else if (invName === "cfp003_withhold") {
      if (entry.error_withhold_verified !== true) {
        rejections.push(`${scopeLabel}:cfp003_error_withhold_unverified`);
      }
      if (entry.blinded_profile_active === true) {
        if (entry.entropy_fail_withhold_verified !== true) {
          rejections.push(`${scopeLabel}:cfp003_entropy_fail_withhold_unverified`);
        }
        if (entry.wipe_fail_withhold_verified !== true) {
          rejections.push(`${scopeLabel}:cfp003_wipe_fail_withhold_unverified`);
        }
      }
    }
  }
}

/**
 * Verify SFC-036 invariant preservation on the EXACT measured production ELF SHA-256.
 * Self-asserted booleans alone can NEVER reach `admitted`: closure requires an
 * independent on-disk digest-pinned invariant receipt with concrete probe evidence
 * bound to the authoritative production ELF SHA-256, Build-ID, and `mbcrypto.c` pin.
 */
export function verifyProductionInvariants(
  invariantsBlock,
  expectedElfSha256,
  scopeLabel = "sfc036",
  options = {}
) {
  const rejections = [];
  const owed = [];
  const arch = options.arch ?? "arm64";
  const pin = options.hostPin ?? null;
  const receiptPath = options.invariantReceiptPath ?? null;
  const forbiddenIds = new Set(
    (options.nonIndependentIds || []).filter((v) => isNonEmptyString(v))
  );

  if (!invariantsBlock || typeof invariantsBlock !== "object") {
    return {
      passed: false,
      closure_admissible: false,
      rejections: [`${scopeLabel}:missing_production_invariants`],
      owed,
      independent_receipt_verified: false,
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

  // Structural / fail-fast validation on bundle's inline summary fields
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

  // Independent on-disk invariant receipt verification (R1-#5)
  let independentVerified = false;
  const declaredId = invariantsBlock.receipt_id;
  const declaredSha = invariantsBlock.receipt_sha256;

  if (!receiptPath || !isNonEmptyString(declaredId) || !isHex64(declaredSha)) {
    if (declaredSha !== undefined && !isHex64(declaredSha)) {
      rejections.push(`${scopeLabel}:invalid_invariant_receipt_sha256`);
    } else {
      owed.push(`${scopeLabel}:independent_invariant_receipt_owed`);
    }
  } else {
    if (forbiddenIds.has(declaredId)) {
      rejections.push(`${scopeLabel}:non_independent_invariant_receipt_id`);
    }
    if (!fs.existsSync(receiptPath)) {
      rejections.push(`${scopeLabel}:invariant_receipt_missing_on_disk:${receiptPath}`);
    } else {
      const liveSha = sha256File(receiptPath);
      if (liveSha !== declaredSha.toLowerCase()) {
        rejections.push(`${scopeLabel}:invariant_receipt_sha256_mismatch`);
      } else {
        let ind = null;
        try {
          ind = JSON.parse(fs.readFileSync(receiptPath, "utf8"));
        } catch {
          rejections.push(`${scopeLabel}:invariant_receipt_invalid_json`);
        }
        if (ind && typeof ind === "object") {
          const prevRejCount = rejections.length;
          checkL0LatticeFields(ind, `${scopeLabel}:receipt`, rejections);
          if (ind.schema !== "silverfire.sfc036.invariant-receipt.v1") {
            rejections.push(`${scopeLabel}:invariant_receipt_invalid_schema`);
          }
          if (ind.receipt_id !== declaredId) {
            rejections.push(`${scopeLabel}:invariant_receipt_id_mismatch`);
          }
          if (ind.arch !== arch) {
            rejections.push(`${scopeLabel}:invariant_receipt_arch_mismatch`);
          }
          if (
            !isHex64(ind.measured_elf_sha256) ||
            (isHex64(expectedElfSha256) &&
              ind.measured_elf_sha256.toLowerCase() !== expectedElfSha256.toLowerCase())
          ) {
            rejections.push(`${scopeLabel}:invariant_receipt_elf_sha256_mismatch`);
          }
          if (pin) {
            if (
              !isHex64(ind.measured_elf_sha256) ||
              ind.measured_elf_sha256.toLowerCase() !== pin.production_elf_sha256
            ) {
              rejections.push(`${scopeLabel}:invariant_receipt_elf_sha256_mismatch_vs_pin`);
            }
            if (
              !isNonEmptyString(ind.measured_gnu_build_id) ||
              ind.measured_gnu_build_id.toLowerCase() !== pin.production_gnu_build_id
            ) {
              rejections.push(`${scopeLabel}:invariant_receipt_build_id_mismatch_vs_pin`);
            }
            if (
              !isHex64(ind.mbcrypto_c_sha256) ||
              ind.mbcrypto_c_sha256.toLowerCase() !== pin.mbcrypto_c_sha256
            ) {
              rejections.push(`${scopeLabel}:invariant_receipt_mbcrypto_sha256_mismatch_vs_pin`);
            }
          }
          validateConcreteInvariantProbes(ind.invariants || {}, arch, `${scopeLabel}:receipt`, rejections);
          if (rejections.length === prevRejCount) {
            independentVerified = true;
          }
        }
      }
    }
  }

  return {
    passed: rejections.length === 0,
    closure_admissible: rejections.length === 0 && owed.length === 0 && independentVerified,
    rejections,
    owed,
    independent_receipt_verified: independentVerified,
  };
}

/**
 * Verify all four registered native timing/dudect cells (SFC-036, CFP-004).
 * Requires:
 *   - `promotes_to_ct: false` and `evidence_ceiling: "L0"` on every cell
 *   - Authoritative per-host ELF & `mbcrypto.c` pins (NEVER bundle-provided expected bindings!)
 *   - Independent, distinct on-disk digest-pinned timing receipts for all 4 cells
 */
export function verifyTimingCells(timingCells, authoritativeHostPins = null, options = {}) {
  const rejections = [];
  const owed = [];
  const timingReceiptPaths = options.timingReceiptPaths ?? {};
  const forbiddenIds = new Set(
    (options.nonIndependentIds || []).filter((v) => isNonEmptyString(v))
  );
  const seenReceiptShas = new Map();

  if (!timingCells || typeof timingCells !== "object") {
    return {
      passed: false,
      closure_admissible: false,
      rejections: ["sfc036:missing_timing_cells"],
      owed,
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

    const archKey = cellName.startsWith("arm64") ? "arm64" : "x86_64";
    const pin = authoritativeHostPins?.[archKey] ?? null;

    if (!isHex64(cell.binary_sha256)) {
      rejections.push(`sfc036:timing_cell_invalid_binary_sha256:${cellName}`);
    }
    if (!isHex64(cell.mbcrypto_c_sha256)) {
      rejections.push(`sfc036:timing_cell_missing_mbcrypto_c_sha256:${cellName}`);
    }

    if (!pin) {
      owed.push(`sfc036:timing_cell_authoritative_pin_owed:${cellName}`);
    } else {
      const expectedElf = pin.production_elf_sha256 ?? pin.binary_sha256;
      const expectedMbc = pin.mbcrypto_c_sha256;
      if (!isHex64(expectedElf) || !isHex64(expectedMbc)) {
        owed.push(`sfc036:timing_cell_incomplete_authoritative_pin_owed:${cellName}`);
      } else {
        if (
          isHex64(cell.binary_sha256) &&
          cell.binary_sha256.toLowerCase() !== expectedElf.toLowerCase()
        ) {
          rejections.push(`sfc036:timing_cell_binary_sha256_mismatch:${cellName}`);
        }
        if (
          isHex64(cell.mbcrypto_c_sha256) &&
          cell.mbcrypto_c_sha256.toLowerCase() !== expectedMbc.toLowerCase()
        ) {
          rejections.push(`sfc036:timing_cell_mbcrypto_sha256_mismatch:${cellName}`);
        }
      }
    }

    // Independent on-disk timing receipt verification (R1-#5)
    const rPath =
      timingReceiptPaths[cellName] ?? pin?.timing_receipt_paths?.[cellName] ?? null;
    const declaredId = cell.receipt_id;
    const declaredSha = cell.receipt_sha256;

    if (!rPath || !isNonEmptyString(declaredId) || !isHex64(declaredSha)) {
      if (declaredSha !== undefined && !isHex64(declaredSha)) {
        rejections.push(`sfc036:timing_cell_invalid_receipt_sha256:${cellName}`);
      } else {
        owed.push(`sfc036:independent_timing_receipt_owed:${cellName}`);
      }
      continue;
    }

    if (forbiddenIds.has(declaredId)) {
      rejections.push(`sfc036:non_independent_timing_receipt_id:${cellName}`);
    }

    const normSha = declaredSha.toLowerCase();
    if (seenReceiptShas.has(normSha)) {
      rejections.push(
        `sfc036:timing_receipt_aliased:${cellName}:same_as:${seenReceiptShas.get(normSha)}`
      );
    } else {
      seenReceiptShas.set(normSha, cellName);
    }

    if (!fs.existsSync(rPath)) {
      rejections.push(`sfc036:timing_receipt_missing_on_disk:${cellName}:${rPath}`);
      continue;
    }

    const liveSha = sha256File(rPath);
    if (liveSha !== normSha) {
      rejections.push(`sfc036:timing_receipt_sha256_mismatch:${cellName}`);
      continue;
    }

    let ind = null;
    try {
      ind = JSON.parse(fs.readFileSync(rPath, "utf8"));
    } catch {
      rejections.push(`sfc036:timing_receipt_invalid_json:${cellName}`);
      continue;
    }

    checkL0LatticeFields(ind, `timing_receipt:${cellName}`, rejections);
    if (ind.schema !== "silverfire.sfc036.timing-cell-receipt.v1") {
      rejections.push(`sfc036:timing_receipt_invalid_schema:${cellName}`);
    }
    if (ind.receipt_id !== declaredId) {
      rejections.push(`sfc036:timing_receipt_id_mismatch:${cellName}`);
    }
    if (ind.cell_id !== cellName) {
      rejections.push(`sfc036:timing_receipt_cell_id_mismatch:${cellName}`);
    }
    if (ind.verdict !== "Admitted") {
      rejections.push(`sfc036:timing_receipt_not_admitted:${cellName}`);
    }
    if (!Number.isFinite(ind.max_abs_t) || ind.max_abs_t < 0 || ind.max_abs_t >= 4.5) {
      rejections.push(`sfc036:timing_receipt_welch_exceeded:${cellName}`);
    } else if (Number.isFinite(cell.max_abs_t) && Math.abs(ind.max_abs_t - cell.max_abs_t) > 1e-9) {
      rejections.push(`sfc036:timing_receipt_welch_mismatch:${cellName}`);
    }
    if (!Number.isInteger(ind.retained_samples) || ind.retained_samples < 10000) {
      rejections.push(`sfc036:timing_receipt_undersampled:${cellName}`);
    } else if (ind.retained_samples !== cell.retained_samples) {
      rejections.push(`sfc036:timing_receipt_samples_mismatch:${cellName}`);
    }
    if (ind.positive_control_detected !== true) {
      rejections.push(`sfc036:timing_receipt_positive_control_missing:${cellName}`);
    }
    if (
      !isHex64(ind.binary_sha256) ||
      (isHex64(cell.binary_sha256) &&
        ind.binary_sha256.toLowerCase() !== cell.binary_sha256.toLowerCase())
    ) {
      rejections.push(`sfc036:timing_receipt_binary_sha256_mismatch:${cellName}`);
    }
    if (
      !isHex64(ind.mbcrypto_c_sha256) ||
      (isHex64(cell.mbcrypto_c_sha256) &&
        ind.mbcrypto_c_sha256.toLowerCase() !== cell.mbcrypto_c_sha256.toLowerCase())
    ) {
      rejections.push(`sfc036:timing_receipt_mbcrypto_sha256_mismatch:${cellName}`);
    }
    if (pin && isHex64(pin.production_elf_sha256 ?? pin.binary_sha256)) {
      const wantElf = (pin.production_elf_sha256 ?? pin.binary_sha256).toLowerCase();
      if (isHex64(ind.binary_sha256) && ind.binary_sha256.toLowerCase() !== wantElf) {
        rejections.push(`sfc036:timing_receipt_binary_sha256_mismatch_vs_pin:${cellName}`);
      }
    }
    if (pin && isHex64(pin.mbcrypto_c_sha256)) {
      if (
        isHex64(ind.mbcrypto_c_sha256) &&
        ind.mbcrypto_c_sha256.toLowerCase() !== pin.mbcrypto_c_sha256.toLowerCase()
      ) {
        rejections.push(`sfc036:timing_receipt_mbcrypto_sha256_mismatch_vs_pin:${cellName}`);
      }
    }
  }

  return {
    passed: rejections.length === 0,
    closure_admissible: rejections.length === 0 && owed.length === 0,
    rejections,
    owed,
  };
}

/**
 * Verify SFC-007 paired latency budget admission across all four arch/curve cells.
 * Structural/integrity tampering -> rejections (fail-closed).
 * Summary-only cells, unpinned sample arrays, missing C-reference blocks/samples,
 * latency misses, missing host cells, undersampling, or degeneracy -> strictly `owed`.
 */
export function verifyLatencyAdmission(latencyBlock, options = {}) {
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

  if (!isNonEmptyString(latencyBlock.attribution_receipt_id)) {
    rejections.push("sfc007:missing_attribution_receipt_id");
  }
  if (!isHex64(latencyBlock.attribution_receipt_sha256)) {
    rejections.push("sfc007:invalid_attribution_receipt_sha256");
  }
  if (
    isNonEmptyString(latencyBlock.latency_receipt_id) &&
    latencyBlock.attribution_receipt_id === latencyBlock.latency_receipt_id
  ) {
    rejections.push("sfc007:non_independent_attribution_receipt");
  }
  if (
    options.expectedAttributionId &&
    isNonEmptyString(latencyBlock.attribution_receipt_id) &&
    latencyBlock.attribution_receipt_id !== options.expectedAttributionId
  ) {
    rejections.push("sfc007:attribution_receipt_id_mismatch_with_bundle");
  }
  if (
    options.expectedAttributionSha &&
    isHex64(latencyBlock.attribution_receipt_sha256) &&
    latencyBlock.attribution_receipt_sha256.toLowerCase() !==
      options.expectedAttributionSha.toLowerCase()
  ) {
    rejections.push("sfc007:attribution_receipt_sha256_mismatch_with_bundle");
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

    // 1. Digest-pinned raw paired baseline/candidate sample arrays are MANDATORY for closure.
    //    Summary-only cells can NEVER be admitted; they are classified strictly as `owed`.
    const hasRawPairs =
      Array.isArray(cell.baseline_samples) && Array.isArray(cell.candidate_samples);
    if (!hasRawPairs) {
      reasons.push("summary_only_raw_paired_samples_owed");
      const g = cell.guarded_vs_baseline;
      if (g && typeof g === "object") {
        for (const metricName of ["median", "p95"]) {
          const m = g[metricName];
          if (m && typeof m === "object") {
            if (!Number.isInteger(m.retained_pair_count) || m.retained_pair_count < 100) {
              reasons.push(`${metricName}:insufficient_retained_pairs`);
            }
            if (!Number.isInteger(m.bootstrap_resamples) || m.bootstrap_resamples < 10000) {
              reasons.push(`${metricName}:insufficient_bootstrap_resamples`);
            }
            if (m.degenerate === true) {
              reasons.push(`${metricName}:degenerate_interval`);
            }
            if (Number.isFinite(m.ucb_one_sided) && m.ucb_one_sided > margin) {
              reasons.push(
                `${metricName}:exceeds_guarded_margin(${m.ucb_one_sided.toFixed(4)}>${margin})`
              );
            }
          }
        }
      }
    } else {
      // Verify SHA-256 digest pins on raw paired baseline and candidate arrays
      const liveBaseSha = computeSampleArraySha256(cell.baseline_samples);
      const liveCandSha = computeSampleArraySha256(cell.candidate_samples);

      if (cell.baseline_samples_sha256 === undefined) {
        reasons.push("missing_baseline_samples_sha256_pin");
      } else if (!isHex64(cell.baseline_samples_sha256)) {
        rejections.push(`sfc007:${cellId}:invalid_baseline_samples_sha256`);
      } else if (cell.baseline_samples_sha256.toLowerCase() !== liveBaseSha) {
        rejections.push(`sfc007:${cellId}:baseline_samples_sha256_mismatch`);
      }

      if (cell.candidate_samples_sha256 === undefined) {
        reasons.push("missing_candidate_samples_sha256_pin");
      } else if (!isHex64(cell.candidate_samples_sha256)) {
        rejections.push(`sfc007:${cellId}:invalid_candidate_samples_sha256`);
      } else if (cell.candidate_samples_sha256.toLowerCase() !== liveCandSha) {
        rejections.push(`sfc007:${cellId}:candidate_samples_sha256_mismatch`);
      }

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
    }

    // 2. Receipt-derived C-reference budget & digest-pinned raw C-reference samples are MANDATORY for closure.
    if (!cell.vs_c_reference || typeof cell.vs_c_reference !== "object") {
      reasons.push("missing_c_reference_evaluation");
    } else {
      const cr = cell.vs_c_reference;
      if (!cr.budget || typeof cr.budget !== "object") {
        reasons.push(`c_ref:${cr.reason || "missing_c_reference_budget"}`);
      } else {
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
          !Array.isArray(cell.c_reference_samples) ||
          !Array.isArray(cell.candidate_samples)
        ) {
          reasons.push("c_ref:summary_only_raw_c_reference_samples_owed");
        } else {
          const liveCRefSha = computeSampleArraySha256(cell.c_reference_samples);
          if (cell.c_reference_samples_sha256 === undefined) {
            reasons.push("c_ref:missing_c_reference_samples_sha256_pin");
          } else if (!isHex64(cell.c_reference_samples_sha256)) {
            rejections.push(`sfc007:${cellId}:invalid_c_reference_samples_sha256`);
          } else if (cell.c_reference_samples_sha256.toLowerCase() !== liveCRefSha) {
            rejections.push(`sfc007:${cellId}:c_reference_samples_sha256_mismatch`);
          }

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
          const cRefPass = cMed.status === "pass" && cP95.status === "pass";
          if (cr.status === "pass" && !cRefPass) {
            rejections.push(`sfc007:${cellId}:c_ref_claimed_pass_contradicts_raw_bca_recompute`);
          }
          if (cMed.status !== "pass") reasons.push(`c_ref_median:${cMed.reason}`);
          if (cP95.status !== "pass") reasons.push(`c_ref_p95:${cP95.reason}`);
        }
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
      owed_evidence: [],
    };
  }

  checkL0LatticeFields(bundle, "bundle", rejections);

  // 0. Authoritative per-host ELF & source pins (NEVER trusted from bundle self-claims)
  const hostPinsReport = verifyAuthoritativeHostPins(bundle, options);
  rejections.push(...hostPinsReport.rejections);

  // 1. Mandatory live CFP-020 release & ablation ELF isolation checks
  const cfp020 = verifyCfp020Isolation(bundle, {
    ...options,
    hostPins: hostPinsReport.resolved_pins,
  });
  rejections.push(...cfp020.rejections);

  // 2. SFC-006 attribution & residual integrity
  const attributionInput = bundle.attribution ?? bundle;
  const sfc006 = verifyAttributionReceipt(attributionInput);
  rejections.push(...sfc006.rejections);

  const nonIndependentIds = [
    attributionInput?.attribution_receipt_id,
    bundle.latency?.latency_receipt_id,
    bundle.latency?.attribution_receipt_id,
  ].filter((v) => isNonEmptyString(v));

  // 3. SFC-036 invariant preservation bound to authoritative production ELF & independent receipts
  const invReports = {};
  const primaryArch = resolvePrimaryArch(bundle);
  if (
    bundle.production_invariants_by_arch &&
    typeof bundle.production_invariants_by_arch === "object"
  ) {
    for (const arch of REQUIRED_ARCHES) {
      const expectedSha =
        hostPinsReport.resolved_pins[arch]?.production_elf_sha256 ??
        getBundleArchArtifact(bundle, "production", arch)?.elf_sha256;
      const receiptPath =
        options.invariantReceiptPaths?.[arch] ??
        hostPinsReport.resolved_pins[arch]?.invariant_receipt_path ??
        null;
      const r = verifyProductionInvariants(
        bundle.production_invariants_by_arch[arch],
        expectedSha,
        `sfc036:${arch}`,
        {
          arch,
          hostPin: hostPinsReport.resolved_pins[arch] ?? null,
          invariantReceiptPath: receiptPath,
          nonIndependentIds,
        }
      );
      invReports[arch] = r;
      rejections.push(...r.rejections);
    }
  } else {
    const expectedSha =
      hostPinsReport.resolved_pins[primaryArch]?.production_elf_sha256 ??
      bundle.production_artifact?.elf_sha256;
    const receiptPath =
      options.invariantReceiptPaths?.[primaryArch] ??
      hostPinsReport.resolved_pins[primaryArch]?.invariant_receipt_path ??
      null;
    const r = verifyProductionInvariants(
      bundle.production_invariants,
      expectedSha,
      "sfc036",
      {
        arch: primaryArch,
        hostPin: hostPinsReport.resolved_pins[primaryArch] ?? null,
        invariantReceiptPath: receiptPath,
        nonIndependentIds,
      }
    );
    invReports[primaryArch] = r;
    rejections.push(...r.rejections);

    if (!options.attributionOnly) {
      const peerArch = primaryArch === "arm64" ? "x86_64" : "arm64";
      invReports[peerArch] = {
        passed: true,
        closure_admissible: false,
        rejections: [],
        owed: [`sfc036:${peerArch}:missing_peer_production_invariants_and_receipt`],
        independent_receipt_verified: false,
      };
    }
  }

  // 4. SFC-036 / CFP-004 all four native timing cells bound to authoritative pins & independent receipts
  //    (NEVER reads bundle.timing_expected_bindings!)
  let timingReport = { passed: true, closure_admissible: true, rejections: [], owed: [] };
  if (!options.attributionOnly) {
    timingReport = verifyTimingCells(bundle.timing_cells, hostPinsReport.resolved_pins, {
      timingReceiptPaths: options.timingReceiptPaths ?? {},
      nonIndependentIds,
    });
    rejections.push(...timingReport.rejections);
  }

  // 5. SFC-007 latency admission matrix (digest-pinned paired arrays + mandatory C-reference)
  let sfc007 = {
    passed: false,
    rejections: [],
    owed_cells: sfc006.owed_cells,
    owed_reasons: {},
  };
  if (bundle.latency) {
    sfc007 = verifyLatencyAdmission(bundle.latency, {
      expectedAttributionId: attributionInput?.attribution_receipt_id,
      expectedAttributionSha: attributionInput?.attribution_receipt_sha256,
    });
    rejections.push(...sfc007.rejections);
  } else if (!options.attributionOnly) {
    sfc007 = {
      passed: false,
      rejections: [],
      owed_cells: [...PREREGISTERED_SFC007_POLICY.required_cells],
      owed_reasons: { all: ["paired_confirmatory_latency_matrix_owed"] },
    };
  }

  const owedEvidence = Array.from(
    new Set([
      ...hostPinsReport.owed,
      ...cfp020.owed,
      ...Object.values(invReports).flatMap((r) => r.owed || []),
      ...(timingReport.owed || []),
    ])
  );

  const mergedOwedCells = Array.from(
    new Set([...(sfc006.owed_cells || []), ...(sfc007.owed_cells || [])])
  );

  let verdict = "admitted";
  if (rejections.length > 0) {
    verdict = "rejected";
  } else if (mergedOwedCells.length > 0 || owedEvidence.length > 0) {
    verdict = "owed";
  }

  return {
    schema: "silverfire.sfc.latency-gate-result.v1",
    verdict,
    evidence_ceiling: "L0",
    promotes_to_ct: false,
    rejections,
    owed_cells: mergedOwedCells,
    owed_evidence: owedEvidence,
    checks: {
      authoritative_host_pins: hostPinsReport,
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
  let hostPinsPath = null;
  let prodElfPath = null;
  let ablElfPath = null;
  const elfPathsByArch = { arm64: {}, x86_64: {} };
  const invariantReceiptPaths = {};
  const timingReceiptPaths = {};
  let attributionOnly = false;
  let allowOwedReport = false;

  for (let i = 0; i < args.length; i += 1) {
    const a = args[i];
    if (a === "--receipt" && args[i + 1]) receiptPath = path.resolve(args[++i]);
    else if (a === "--host-pins" && args[i + 1]) hostPinsPath = path.resolve(args[++i]);
    else if (a === "--prod-elf" && args[i + 1]) prodElfPath = path.resolve(args[++i]);
    else if (a === "--abl-elf" && args[i + 1]) ablElfPath = path.resolve(args[++i]);
    else if (a === "--arm64-prod-elf" && args[i + 1]) {
      elfPathsByArch.arm64.prodElfPath = path.resolve(args[++i]);
    } else if (a === "--arm64-abl-elf" && args[i + 1]) {
      elfPathsByArch.arm64.ablElfPath = path.resolve(args[++i]);
    } else if (a === "--x86-64-prod-elf" && args[i + 1]) {
      elfPathsByArch.x86_64.prodElfPath = path.resolve(args[++i]);
    } else if (a === "--x86-64-abl-elf" && args[i + 1]) {
      elfPathsByArch.x86_64.ablElfPath = path.resolve(args[++i]);
    } else if (a === "--invariant-receipt" && args[i + 1]) {
      const pair = args[++i];
      const eq = pair.indexOf("=");
      if (eq > 0) {
        invariantReceiptPaths[pair.slice(0, eq)] = path.resolve(pair.slice(eq + 1));
      }
    } else if (a === "--timing-receipt" && args[i + 1]) {
      const pair = args[++i];
      const eq = pair.indexOf("=");
      if (eq > 0) {
        timingReceiptPaths[pair.slice(0, eq)] = path.resolve(pair.slice(eq + 1));
      }
    } else if (a === "--attribution-only") attributionOnly = true;
    else if (a === "--allow-owed-report") allowOwedReport = true;
    else if (a === "-h" || a === "--help") {
      console.log(
        "Usage: node tools/bench/verify_sfc_latency_gate.mjs --receipt PATH " +
          "[--host-pins PATH] [--prod-elf PATH] [--abl-elf PATH] " +
          "[--arm64-prod-elf PATH] [--arm64-abl-elf PATH] " +
          "[--x86-64-prod-elf PATH] [--x86-64-abl-elf PATH] " +
          "[--invariant-receipt arm64=PATH] [--timing-receipt arm64_idle=PATH] " +
          "[--attribution-only] [--allow-owed-report]"
      );
      process.exit(0);
    }
  }

  if (!receiptPath) {
    console.error("Missing required --receipt PATH");
    process.exit(2);
  }

  const bundle = JSON.parse(fs.readFileSync(receiptPath, "utf8"));
  const hostPins = hostPinsPath ? JSON.parse(fs.readFileSync(hostPinsPath, "utf8")) : null;
  const result = verifySfcLatencyGate(bundle, {
    hostPins,
    prodElfPath,
    ablElfPath,
    elfPathsByArch,
    invariantReceiptPaths,
    timingReceiptPaths,
    attributionOnly,
  });
  console.log(JSON.stringify(result, null, 2));

  if (result.verdict === "admitted") process.exit(0);
  if (result.verdict === "owed") process.exit(allowOwedReport ? 0 : 2);
  process.exit(1);
}
