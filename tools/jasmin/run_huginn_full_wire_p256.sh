#!/usr/bin/env bash
# Silverfire v0.4.0 Unconditional Full-Wire P-256 Verification Gate on huginn (SFC-013)
#
# Enforces OWNER-DECISIONS.md #10 & openspec/changes/selune-v040-silverfire-closure:
#   - Unconditional execution on huginn (x86_64) even when p256_point_pub.s bytes match
#   - Matched full-wire boundary (`full_wire_moonbit_ffi_verify`: SEC1 compressed key
#     decompression + DER decode + MoonBit->C FFI dispatch -> x86-64 Jasmin verifier +
#     pinned Wycheproof v1 484/484 differential corpus)
#   - Explicit rejection of the preparsed C limbs boundary (`c_preparsed_limbs_only`, 25.76 us)
#   - Owner-approved 2% one-sided paired non-inferiority margin (ratio <= 1.02) on BOTH
#     median (historical baseline 29.0912 us) AND p95 (historical baseline 29.5201 us),
#     evaluated with 10,000-resample BCa one-sided 95% upper confidence bounds over >= 100
#     interleaved pairs (degenerate intervals fail closed as OWED)
#   - Clean read-only SSH smoke mode leaving zero dirty state on huginn
#
# Zero Python: bash + node + jq + sha256sum + ssh.
set -euo pipefail

usage() {
    cat >&2 <<'EOF'
Usage:
  run_huginn_full_wire_p256.sh --mode <smoke|evaluate|neg-control|local|ssh> [options]

Modes:
  smoke        Read-only SSH check against huginn (x86_64) verifying toolchain, CPU flags,
               jasminc 2026.09.0 (OCaml 5.3.0), and local baseline receipt pin (zero dirty state)
  evaluate     Evaluate a candidate JSON result against SFC-013 full-wire + 2% BCa margin gate
  neg-control  Run local positive + 9 fail-closed negative controls (preparsed 25.76 us, median/p95
               > 2% regressions, BCa UCB > 1.02, <100 pairs, degenerate interval, wrong arch,
               unchanged-asm skip, Wycheproof mismatch)
  local        Run full-wire P-256 verification locally (requires x86_64 host)
  ssh          Run full-wire P-256 verification remotely on huginn in an ephemeral temp dir
               (cleaned up on EXIT; leaves zero dirty state on huginn)

Options:
  --host <ssh-host>            SSH target host (default: huginn)
  --baseline-json <file>       Baseline receipt JSON (default: openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks-huginn.json)
  --candidate-json <file>      Candidate measurement JSON (required for --mode evaluate)
  --receipt-out <file>         Write structured SFC-013 JSON verdict/receipt to <file>
  --pairs <N>                  Interleaved pair count for local/ssh run (default: 100)
  --frozen-ref <git-ref>       Optional git ref for frozen baseline binary in local/ssh paired run (default: HEAD)
  --allow-unpaired-point-check Allow single-run point check in --mode evaluate (marks paired BCa as NOT admitted)
  --help                       Show this help
EOF
    exit 2
}

require_cmd() {
    command -v "$1" >/dev/null 2>&1 || {
        echo "FAIL [MISSING_TOOL]: required command '$1' not found" >&2
        exit 1
    }
}

require_cmd jq
require_cmd node
require_cmd sha256sum
require_cmd awk

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

EXPECTED_BASELINE_SHA256="c1b61acf3453c1b3026904ab0eed553cf511f3a31f0ba971966f56465322a442"
EXPECTED_HUGINN_JASMINC_SHA256="4f4fadf709e2c6dbdd40cac149406cce6b2e5c6e6bb9f8eccd0b16f9db5c92b4"

MODE="smoke"
SSH_HOST="huginn"
BASELINE_JSON="${REPO_ROOT}/openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks-huginn.json"
CANDIDATE_JSON=""
RECEIPT_OUT=""
PAIRS=100
FROZEN_REF="HEAD"
ALLOW_UNPAIRED=0

ACTIVE_STAGE_DIR=""
ACTIVE_TEMP_FILE=""
cleanup_all() {
    if [ -n "$ACTIVE_STAGE_DIR" ]; then
        rm -rf "${ACTIVE_STAGE_DIR:?}"
    fi
    if [ -n "$ACTIVE_TEMP_FILE" ]; then
        rm -f "${ACTIVE_TEMP_FILE:?}"
    fi
}
trap cleanup_all EXIT

while [ $# -gt 0 ]; do
    case "$1" in
        --mode)
            [ $# -ge 2 ] || usage
            MODE="$2"
            shift 2
            ;;
        --host)
            [ $# -ge 2 ] || usage
            SSH_HOST="$2"
            shift 2
            ;;
        --baseline-json)
            [ $# -ge 2 ] || usage
            BASELINE_JSON="$2"
            shift 2
            ;;
        --candidate-json)
            [ $# -ge 2 ] || usage
            CANDIDATE_JSON="$2"
            shift 2
            ;;
        --receipt-out)
            [ $# -ge 2 ] || usage
            RECEIPT_OUT="$2"
            shift 2
            ;;
        --pairs)
            [ $# -ge 2 ] || usage
            PAIRS="$2"
            shift 2
            ;;
        --frozen-ref)
            [ $# -ge 2 ] || usage
            FROZEN_REF="$2"
            shift 2
            ;;
        --allow-unpaired-point-check)
            ALLOW_UNPAIRED=1
            shift
            ;;
        --help|-h)
            usage
            ;;
        *)
            echo "FAIL: unknown argument '$1'" >&2
            usage
            ;;
    esac
done

verify_baseline_pin() {
    if [ ! -s "$BASELINE_JSON" ]; then
        echo "FAIL [BASELINE_RECEIPT_MISSING]: ${BASELINE_JSON}" >&2
        exit 1
    fi
    local got_sha
    got_sha="$(sha256sum "$BASELINE_JSON" | awk '{print $1}')"
    if [ "$got_sha" != "$EXPECTED_BASELINE_SHA256" ]; then
        echo "FAIL [BASELINE_RECEIPT_SHA256_MISMATCH]: got=${got_sha} want=${EXPECTED_BASELINE_SHA256}" >&2
        exit 1
    fi
}

evaluate_sfc013() {
    local cand_file="$1"
    local base_file="$2"
    local out_file="$3"
    local allow_unpaired="$4"

    verify_baseline_pin

    node - "$cand_file" "$base_file" "$out_file" "$allow_unpaired" "$EXPECTED_BASELINE_SHA256" <<'NODE_EOF'
"use strict";
const fs = require("fs");

const [candPath, basePath, outPath, allowUnpairedStr, baseSha] = process.argv.slice(2);
const allowUnpaired = allowUnpairedStr === "1";

const MARGIN_RATIO = 1.02;
const MIN_PAIRS = 100;
const BOOTSTRAP_RESAMPLES = 10000;
const EXPECTED_SELF_CHECK = 1305428567;
const EXPECTED_P256_CHECKSUM = 60;
const EXPECTED_WP_VALID = 174;
const EXPECTED_WP_ALL = 484;
const Z_95_ONE_SIDED = 1.6448536269514722;

function loadJson(p, label) {
  try {
    return JSON.parse(fs.readFileSync(p, "utf8"));
  } catch (err) {
    console.error(`FAIL [${label}_JSON_INVALID]: ${err.message}`);
    process.exit(1);
  }
}

function median(arr) {
  const s = arr.slice().sort((a, b) => a - b);
  const n = s.length;
  if (n === 0) return NaN;
  const mid = n >> 1;
  return n % 2 === 1 ? s[mid] : 0.5 * (s[mid - 1] + s[mid]);
}

function mean(arr) {
  let s = 0;
  for (let i = 0; i < arr.length; i++) s += arr[i];
  return s / arr.length;
}

// Acklam's rational approximation to standard normal inverse CDF (Phi^-1)
function normInv(p) {
  if (!(p > 0 && p < 1)) return NaN;
  const a = [
    -3.969683028665376e+01,  2.209460984245205e+02,
    -2.759285104469687e+02,  1.383577518672690e+02,
    -3.066479806614716e+01,  2.506628277459239e+00,
  ];
  const b = [
    -5.447609879822406e+01,  1.615858368580409e+02,
    -1.556989798598866e+02,  6.680131188771972e+01,
    -1.328068155288572e+01,
  ];
  const c = [
    -7.784894002430293e-03, -3.223964580411365e-01,
    -2.400758277161838e+00, -2.549732539343734e+00,
     4.374664141464968e+00,  2.938163982698783e+00,
  ];
  const d = [
     7.784695709041462e-03,  3.224671290700398e-01,
     2.445134137142996e+00,  3.754408661907416e+00,
  ];
  const plow = 0.02425;
  const phigh = 1 - plow;
  let q, r;
  if (p < plow) {
    q = Math.sqrt(-2 * Math.log(p));
    return (((((c[0]*q+c[1])*q+c[2])*q+c[3])*q+c[4])*q+c[5]) /
           ((((d[0]*q+d[1])*q+d[2])*q+d[3])*q+1);
  }
  if (phigh < p) {
    q = Math.sqrt(-2 * Math.log(1 - p));
    return -(((((c[0]*q+c[1])*q+c[2])*q+c[3])*q+c[4])*q+c[5]) /
            ((((d[0]*q+d[1])*q+d[2])*q+d[3])*q+1);
  }
  q = p - 0.5;
  r = q * q;
  return (((((a[0]*r+a[1])*r+a[2])*r+a[3])*r+a[4])*r+a[5])*q /
         (((((b[0]*r+b[1])*r+b[2])*r+b[3])*r+b[4])*r+1);
}

// Abramowitz & Stegun 7.1.26 standard normal CDF
function normCdf(x) {
  const sign = x < 0 ? -1 : 1;
  const ax = Math.abs(x) / Math.SQRT2;
  const t = 1.0 / (1.0 + 0.3275911 * ax);
  const y = 1.0 - (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t - 0.284496736) * t + 0.254829592) * t * Math.exp(-ax * ax);
  return 0.5 * (1.0 + sign * y);
}

// Deterministic Mulberry32 PRNG for reproducible BCa bootstrap resampling
function makePrng(seed) {
  let a = seed >>> 0;
  return function next() {
    a |= 0;
    a = (a + 0x6D2B79F5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

// Paired ratio statistic: median(candidate) / median(frozen)
function pairedRatioStat(frozenVals, candVals) {
  const mf = median(frozenVals);
  const mc = median(candVals);
  if (!(mf > 0) || !(mc > 0)) return NaN;
  return mc / mf;
}

// One-sided 95% BCa upper confidence bound for paired ratio statistic
function pairedBcaUpper95(frozenVals, candVals, seed) {
  const n = frozenVals.length;
  const thetaHat = pairedRatioStat(frozenVals, candVals);
  if (!Number.isFinite(thetaHat)) {
    return { degenerate: true, reason: "non_finite_point_estimate", theta_hat: null, bca_ucb95: null };
  }

  // Check per-pair ratio variance for degeneracy
  const pairRatios = new Array(n);
  let minR = Infinity, maxR = -Infinity;
  for (let i = 0; i < n; i++) {
    const r = candVals[i] / frozenVals[i];
    pairRatios[i] = r;
    if (r < minR) minR = r;
    if (r > maxR) maxR = r;
  }
  if (!Number.isFinite(minR) || !Number.isFinite(maxR) || (maxR - minR) <= 1e-12) {
    return {
      degenerate: true,
      reason: "zero_variance_paired_ratios",
      theta_hat: thetaHat,
      bca_ucb95: null,
      resamples: BOOTSTRAP_RESAMPLES,
    };
  }

  const rng = makePrng(seed);
  const boot = new Float64Array(BOOTSTRAP_RESAMPLES);
  const sampleF = new Array(n);
  const sampleC = new Array(n);
  let lessCount = 0;
  let equalCount = 0;
  let bMin = Infinity, bMax = -Infinity;

  for (let b = 0; b < BOOTSTRAP_RESAMPLES; b++) {
    for (let i = 0; i < n; i++) {
      const idx = Math.floor(rng() * n);
      sampleF[i] = frozenVals[idx];
      sampleC[i] = candVals[idx];
    }
    const stat = pairedRatioStat(sampleF, sampleC);
    boot[b] = stat;
    if (stat < thetaHat) lessCount++;
    else if (stat === thetaHat) equalCount++;
    if (stat < bMin) bMin = stat;
    if (stat > bMax) bMax = stat;
  }

  if (!Number.isFinite(bMin) || !Number.isFinite(bMax) || (bMax - bMin) <= 1e-12) {
    return {
      degenerate: true,
      reason: "degenerate_bootstrap_distribution",
      theta_hat: thetaHat,
      bca_ucb95: null,
      resamples: BOOTSTRAP_RESAMPLES,
    };
  }

  const prop = (lessCount + 0.5 * equalCount) / BOOTSTRAP_RESAMPLES;
  if (!(prop > 0 && prop < 1)) {
    return {
      degenerate: true,
      reason: "degenerate_bias_correction_proportion",
      theta_hat: thetaHat,
      bca_ucb95: null,
      resamples: BOOTSTRAP_RESAMPLES,
    };
  }
  const z0 = normInv(prop);

  // Jackknife leave-one-out acceleration a_hat
  const jack = new Array(n);
  for (let i = 0; i < n; i++) {
    const jf = [];
    const jc = [];
    for (let j = 0; j < n; j++) {
      if (j === i) continue;
      jf.push(frozenVals[j]);
      jc.push(candVals[j]);
    }
    jack[i] = pairedRatioStat(jf, jc);
  }
  const jackMean = mean(jack);
  let num = 0;
  let den = 0;
  for (let i = 0; i < n; i++) {
    const diff = jackMean - jack[i];
    num += diff * diff * diff;
    den += diff * diff;
  }
  let aHat = 0;
  if (den > 1e-24) {
    aHat = num / (6 * Math.pow(den, 1.5));
  } else {
    // Median jackknife can have 0 spread when ties cluster; fall back to paired-ratio mean jackknife
    // ONLY if non-degenerate, else flag degenerate interval as owed per design.md.
    const ratioJack = new Array(n);
    const totalR = pairRatios.reduce((acc, v) => acc + v, 0);
    for (let i = 0; i < n; i++) ratioJack[i] = (totalR - pairRatios[i]) / (n - 1);
    const rjMean = mean(ratioJack);
    let rNum = 0, rDen = 0;
    for (let i = 0; i < n; i++) {
      const d = rjMean - ratioJack[i];
      rNum += d * d * d;
      rDen += d * d;
    }
    if (rDen <= 1e-24) {
      return {
        degenerate: true,
        reason: "degenerate_jackknife_acceleration",
        theta_hat: thetaHat,
        bca_ucb95: null,
        resamples: BOOTSTRAP_RESAMPLES,
      };
    }
    aHat = rNum / (6 * Math.pow(rDen, 1.5));
  }

  const denomAdj = 1 - aHat * (z0 + Z_95_ONE_SIDED);
  if (!(denomAdj > 0)) {
    return {
      degenerate: true,
      reason: "degenerate_bca_adjustment_denominator",
      theta_hat: thetaHat,
      bca_ucb95: null,
      resamples: BOOTSTRAP_RESAMPLES,
    };
  }
  const adjQuantile = normCdf(z0 + (z0 + Z_95_ONE_SIDED) / denomAdj);
  if (!Number.isFinite(adjQuantile) || adjQuantile <= 0 || adjQuantile >= 1) {
    return {
      degenerate: true,
      reason: "degenerate_bca_quantile",
      theta_hat: thetaHat,
      bca_ucb95: null,
      resamples: BOOTSTRAP_RESAMPLES,
    };
  }

  const sortedBoot = Array.from(boot).sort((a, b) => a - b);
  const idx = Math.min(BOOTSTRAP_RESAMPLES - 1, Math.max(0, Math.ceil(adjQuantile * BOOTSTRAP_RESAMPLES) - 1));
  return {
    degenerate: false,
    reason: null,
    theta_hat: thetaHat,
    z0,
    a_hat: aHat,
    adjusted_quantile: adjQuantile,
    bca_ucb95: sortedBoot[idx],
    resamples: BOOTSTRAP_RESAMPLES,
  };
}

const base = loadJson(basePath, "BASELINE");
const cand = loadJson(candPath, "CANDIDATE");

const baseP256 = base?.engines?.silverfire_native?.ops?.p256_verify;
if (!baseP256 || !(baseP256.median_us > 0) || !(baseP256.p95_us > 0)) {
  console.error("FAIL [BASELINE_SCHEMA_INVALID]: missing engines.silverfire_native.ops.p256_verify in baseline receipt");
  process.exit(1);
}

const baseMedian = Number(baseP256.median_us);
const baseP95 = Number(baseP256.p95_us);
const maxMedian = baseMedian * MARGIN_RATIO;
const maxP95 = baseP95 * MARGIN_RATIO;

const failures = [];
function fail(code, msg) {
  failures.push(`${code}: ${msg}`);
  console.error(`FAIL [${code}]: ${msg}`);
}

// 1. Unconditional execution guard (never skipped when asm unchanged)
if (cand.assembly_unchanged_skip === true || cand.unconditional_execution === false) {
  fail("UNCONDITIONAL_CHECK_SKIPPED", "SFC-013 must run unconditionally on huginn even when assembly bytes match");
}

// 2. Host architecture guard
if (cand.host_arch !== "x86_64") {
  fail("WRONG_HOST_ARCH", `expected host_arch='x86_64' (huginn), got '${cand.host_arch}'`);
}

// 3. Exact wire boundary guard (reject preparsed C limbs 25.76 us even if asm matches)
if (cand.measurement_boundary === "c_preparsed_limbs_only") {
  fail(
    "BOUNDARY_MISMATCH_PREPARSED",
    `preparsed C-limbs boundary ('c_preparsed_limbs_only', median=${cand?.p256_verify?.median_us} us) is forbidden for SFC-013; full_wire_moonbit_ffi_verify required even when assembly_bytes_match=${cand.assembly_bytes_match}`
  );
} else if (cand.measurement_boundary !== "full_wire_moonbit_ffi_verify") {
  fail(
    "BOUNDARY_MISMATCH_PREPARSED",
    `expected measurement_boundary='full_wire_moonbit_ffi_verify', got '${cand.measurement_boundary}'`
  );
}

// 4. Differential & DCE checksum verification
if (cand.self_check_checksum !== EXPECTED_SELF_CHECK) {
  fail("DIFFERENTIAL_CORPUS_MISMATCH", `self_check_checksum=${cand.self_check_checksum}, expected ${EXPECTED_SELF_CHECK}`);
}
const p256 = cand.p256_verify || {};
if (p256.status !== "ok" || p256.checksum !== EXPECTED_P256_CHECKSUM) {
  fail("DIFFERENTIAL_CORPUS_MISMATCH", `p256_verify status=${p256.status}, checksum=${p256.checksum} (expected ok / ${EXPECTED_P256_CHECKSUM})`);
}
const wpValid = cand?.corpora?.wycheproof_p256_valid || {};
const wpAll = cand?.corpora?.wycheproof_p256_all || {};
if (wpValid.vectors !== EXPECTED_WP_VALID || wpValid.strict_matched !== EXPECTED_WP_VALID) {
  fail("DIFFERENTIAL_CORPUS_MISMATCH", `wycheproof_p256_valid strict_matched=${wpValid.strict_matched}/${wpValid.vectors} (expected ${EXPECTED_WP_VALID}/${EXPECTED_WP_VALID})`);
}
if (wpAll.vectors !== EXPECTED_WP_ALL || wpAll.strict_matched !== EXPECTED_WP_ALL) {
  fail("DIFFERENTIAL_CORPUS_MISMATCH", `wycheproof_p256_all strict_matched=${wpAll.strict_matched}/${wpAll.vectors} (expected ${EXPECTED_WP_ALL}/${EXPECTED_WP_ALL})`);
}

// 5. Point ratio check vs frozen historical full-wire baseline (29.0912 us median / 29.5201 us p95)
const candMedian = Number(p256.median_us);
const candP95 = Number(p256.p95_us);
let medianRatioRef = null;
let p95RatioRef = null;

if (!(candMedian > 0) || !Number.isFinite(candMedian)) {
  fail("MEDIAN_REGRESSION_EXCEEDS_MARGIN", `invalid candidate p256_verify.median_us=${p256.median_us}`);
} else {
  medianRatioRef = candMedian / baseMedian;
  if (medianRatioRef > MARGIN_RATIO) {
    fail(
      "MEDIAN_REGRESSION_EXCEEDS_MARGIN",
      `full-wire median_us=${candMedian.toFixed(4)} exceeds 2% margin (${maxMedian.toFixed(4)} us; ratio=${medianRatioRef.toFixed(5)} > ${MARGIN_RATIO})`
    );
  }
}

if (!(candP95 > 0) || !Number.isFinite(candP95)) {
  fail("P95_REGRESSION_EXCEEDS_MARGIN", `invalid candidate p256_verify.p95_us=${p256.p95_us}`);
} else {
  p95RatioRef = candP95 / baseP95;
  if (p95RatioRef > MARGIN_RATIO) {
    fail(
      "P95_REGRESSION_EXCEEDS_MARGIN",
      `full-wire p95_us=${candP95.toFixed(4)} exceeds 2% margin (${maxP95.toFixed(4)} us; ratio=${p95RatioRef.toFixed(5)} > ${MARGIN_RATIO})`
    );
  }
}

// 6. Paired interleaved BCa 95% one-sided non-inferiority analysis (OWNER-DECISIONS.md #10)
const pairs = Array.isArray(cand.paired_samples) ? cand.paired_samples : null;
let pairedStats = {
  statistical_mode: "paired_bca_95_one_sided",
  retained_pairs: pairs ? pairs.length : 0,
  min_pairs_required: MIN_PAIRS,
  bootstrap_resamples: BOOTSTRAP_RESAMPLES,
  margin_ratio: MARGIN_RATIO,
  median: null,
  p95: null,
  sfc013_full_paired_admitted: false,
};

if (!pairs) {
  if (allowUnpaired) {
    pairedStats.statistical_mode = "point_check_only_not_paired_bca";
    pairedStats.sfc013_full_paired_admitted = false;
  } else {
    fail("INSUFFICIENT_PAIRED_SAMPLES", `paired_samples array missing; >= ${MIN_PAIRS} interleaved pairs required for SFC-013 paired BCa admission`);
  }
} else if (pairs.length < MIN_PAIRS) {
  fail("INSUFFICIENT_PAIRED_SAMPLES", `retained_pairs=${pairs.length} < required floor ${MIN_PAIRS}`);
} else {
  const fMed = [];
  const cMed = [];
  const fP95 = [];
  const cP95 = [];
  let badPair = false;
  for (let i = 0; i < pairs.length; i++) {
    const p = pairs[i] || {};
    const fm = Number(p.frozen_median_us);
    const cm = Number(p.candidate_median_us);
    const fp = Number(p.frozen_p95_us);
    const cp = Number(p.candidate_p95_us);
    if (!(fm > 0 && cm > 0 && fp > 0 && cp > 0 && Number.isFinite(fm) && Number.isFinite(cm) && Number.isFinite(fp) && Number.isFinite(cp))) {
      badPair = true;
      break;
    }
    fMed.push(fm);
    cMed.push(cm);
    fP95.push(fp);
    cP95.push(cp);
  }
  if (badPair) {
    fail("INVALID_PAIRED_SAMPLE", "paired_samples contains non-positive or non-finite timing values");
  } else {
    const medBca = pairedBcaUpper95(fMed, cMed, 0x5FC01301);
    const p95Bca = pairedBcaUpper95(fP95, cP95, 0x5FC01302);
    pairedStats.median = medBca;
    pairedStats.p95 = p95Bca;

    if (medBca.degenerate) {
      fail("DEGENERATE_BOOTSTRAP_INTERVAL", `median BCa interval is degenerate (${medBca.reason}); handled as OWED`);
    } else {
      if (medBca.theta_hat > MARGIN_RATIO) {
        fail("MEDIAN_REGRESSION_EXCEEDS_MARGIN", `paired median ratio=${medBca.theta_hat.toFixed(5)} > ${MARGIN_RATIO}`);
      }
      if (medBca.bca_ucb95 > MARGIN_RATIO) {
        fail("BCA_MEDIAN_EXCEEDS_MARGIN", `paired median one-sided 95% BCa upper bound=${medBca.bca_ucb95.toFixed(5)} > ${MARGIN_RATIO}`);
      }
    }

    if (p95Bca.degenerate) {
      fail("DEGENERATE_BOOTSTRAP_INTERVAL", `p95 BCa interval is degenerate (${p95Bca.reason}); handled as OWED`);
    } else {
      if (p95Bca.theta_hat > MARGIN_RATIO) {
        fail("P95_REGRESSION_EXCEEDS_MARGIN", `paired p95 ratio=${p95Bca.theta_hat.toFixed(5)} > ${MARGIN_RATIO}`);
      }
      if (p95Bca.bca_ucb95 > MARGIN_RATIO) {
        fail("BCA_P95_EXCEEDS_MARGIN", `paired p95 one-sided 95% BCa upper bound=${p95Bca.bca_ucb95.toFixed(5)} > ${MARGIN_RATIO}`);
      }
    }
  }
}

const passed = failures.length === 0;
const isDegenerateOnly =
  failures.length > 0 &&
  failures.every((f) => f.startsWith("DEGENERATE_BOOTSTRAP_INTERVAL:"));
const admissionStatus = passed
  ? (pairedStats.statistical_mode === "paired_bca_95_one_sided" ? "admitted" : "point_check_pass_paired_owed")
  : (isDegenerateOnly ? "owed" : "rejected");

pairedStats.sfc013_full_paired_admitted = passed && pairedStats.statistical_mode === "paired_bca_95_one_sided";

const report = {
  schema: "silverfire.jasmin.sfc013.full_wire_p256.v040",
  requirement: "SFC-013",
  owner_decision: "OWNER-DECISIONS.md #10",
  evidence_ceiling: "L0",
  promotes_to_ct: false,
  verdict: passed ? "PASS" : "FAIL",
  admission_status: admissionStatus,
  measured_at_utc: new Date().toISOString(),
  host_arch: cand.host_arch || null,
  measurement_boundary: cand.measurement_boundary || null,
  assembly_bytes_match: Boolean(cand.assembly_bytes_match),
  unconditional_execution: cand.unconditional_execution !== false && cand.assembly_unchanged_skip !== true,
  baseline: {
    receipt: "openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks-huginn.json",
    receipt_sha256: baseSha,
    boundary: "full_wire_moonbit_ffi_verify",
    median_us: baseMedian,
    p95_us: baseP95,
    margin_ratio: MARGIN_RATIO,
    max_allowed_median_us: maxMedian,
    max_allowed_p95_us: maxP95,
    forbidden_preparsed_boundary: "c_preparsed_limbs_only",
    forbidden_preparsed_reference_us: 25.76,
  },
  candidate: {
    median_us: Number.isFinite(candMedian) ? candMedian : null,
    p95_us: Number.isFinite(candP95) ? candP95 : null,
    median_ratio_vs_baseline: medianRatioRef,
    p95_ratio_vs_baseline: p95RatioRef,
    self_check_checksum: cand.self_check_checksum ?? null,
    wycheproof_p256_valid: wpValid,
    wycheproof_p256_all: wpAll,
  },
  paired_analysis: pairedStats,
  failures,
};

if (outPath) {
  fs.writeFileSync(outPath, JSON.stringify(report, null, 2) + "\n");
}

if (passed) {
  const bcaMsg = pairedStats.median && pairedStats.p95
    ? ` bca95_ucb(med=${pairedStats.median.bca_ucb95.toFixed(4)}, p95=${pairedStats.p95.bca_ucb95.toFixed(4)} <= ${MARGIN_RATIO})`
    : " (point check only; paired BCa still owed)";
  console.log(
    `PASS [SFC-013 full-wire P-256] median=${candMedian.toFixed(4)}us (ratio=${medianRatioRef.toFixed(4)}) p95=${candP95.toFixed(4)}us (ratio=${p95RatioRef.toFixed(4)})${bcaMsg}`
  );
  process.exit(0);
} else {
  console.error(`FAIL [SFC-013 full-wire P-256] status=${admissionStatus} failures=${failures.length}`);
  process.exit(1);
}
NODE_EOF
}

run_smoke_huginn() {
    require_cmd ssh
    verify_baseline_pin

    local base_med base_p95
    base_med="$(jq -r '.engines.silverfire_native.ops.p256_verify.median_us' "$BASELINE_JSON")"
    base_p95="$(jq -r '.engines.silverfire_native.ops.p256_verify.p95_us' "$BASELINE_JSON")"

    local remote_json
    remote_json="$(ssh -o BatchMode=yes -o ConnectTimeout=10 "$SSH_HOST" '
        set -euo pipefail
        export PATH="$HOME/.local/bin:$HOME/.local/opt/jasmin-2026.09.0/bin:$HOME/.moon/bin:$HOME/.local/share/mise/shims:$PATH"
        arch="$(uname -m)"
        kernel="$(uname -r)"
        has_adx="$(grep -m1 -oE "\badx\b" /proc/cpuinfo || true)"
        has_bmi2="$(grep -m1 -oE "\bbmi2\b" /proc/cpuinfo || true)"
        jc_path="$(command -v jasminc || true)"
        jc_real=""
        jc_sha=""
        jc_ver=""
        jc_ocaml=""
        if [ -n "$jc_path" ] && [ -x "$jc_path" ]; then
            jc_real="$(readlink -f "$jc_path")"
            jc_sha="$(sha256sum "$jc_real" | awk "{print \$1}")"
            jc_ver="$("$jc_real" -version 2>&1 | head -n 1 || true)"
            jc_ocaml="$(strings "$jc_real" 2>/dev/null | awk "
                prev2 == \"Stdlib.at_exit\" && \$0 == \"Stdlib.Sys.Break\" && prev1 ~ /^[0-9]+\.[0-9]+\.[0-9]+/ {
                    print prev1; found=1; exit
                }
                { prev2 = prev1; prev1 = \$0 }
                END { if (!found) exit 1 }
            " || true)"
        fi
        moon_ver="$(moon version 2>&1 | head -n 1 || true)"
        node_ver="$(node --version 2>&1 | head -n 1 || true)"
        clang_ver="$(clang --version 2>&1 | head -n 1 || true)"
        openssl_ver="$(openssl version 2>&1 | head -n 1 || true)"
        jq -n \
            --arg host "$(hostname)" \
            --arg arch "$arch" \
            --arg kernel "$kernel" \
            --argjson has_adx "$([ "$has_adx" = "adx" ] && echo true || echo false)" \
            --argjson has_bmi2 "$([ "$has_bmi2" = "bmi2" ] && echo true || echo false)" \
            --arg jasminc_real "$jc_real" \
            --arg jasminc_sha256 "$jc_sha" \
            --arg jasminc_version "$jc_ver" \
            --arg jasminc_ocaml_version "$jc_ocaml" \
            --arg moon_version "$moon_ver" \
            --arg node_version "$node_ver" \
            --arg clang_version "$clang_ver" \
            --arg openssl_version "$openssl_ver" \
            "{
                host: \$host,
                arch: \$arch,
                kernel: \$kernel,
                cpu_adx: \$has_adx,
                cpu_bmi2: \$has_bmi2,
                jasminc_real: \$jasminc_real,
                jasminc_sha256: \$jasminc_sha256,
                jasminc_version: \$jasminc_version,
                jasminc_ocaml_version: \$jasminc_ocaml_version,
                moon_version: \$moon_version,
                node_version: \$node_version,
                clang_version: \$clang_version,
                openssl_version: \$openssl_version,
                read_only_smoke: true,
                dirty_state_created: false
            }"
    ')"

    local r_arch r_adx r_bmi2 r_jc_sha r_jc_ver r_jc_ocaml r_moon r_node r_clang
    r_arch="$(jq -r '.arch' <<< "$remote_json")"
    r_adx="$(jq -r '.cpu_adx' <<< "$remote_json")"
    r_bmi2="$(jq -r '.cpu_bmi2' <<< "$remote_json")"
    r_jc_sha="$(jq -r '.jasminc_sha256' <<< "$remote_json")"
    r_jc_ver="$(jq -r '.jasminc_version' <<< "$remote_json")"
    r_jc_ocaml="$(jq -r '.jasminc_ocaml_version' <<< "$remote_json")"
    r_moon="$(jq -r '.moon_version' <<< "$remote_json")"
    r_node="$(jq -r '.node_version' <<< "$remote_json")"
    r_clang="$(jq -r '.clang_version' <<< "$remote_json")"

    local ok=1
    [ "$r_arch" = "x86_64" ] || { echo "FAIL [HUGINN_SMOKE_ARCH]: got=${r_arch} want=x86_64" >&2; ok=0; }
    [ "$r_adx" = "true" ] && [ "$r_bmi2" = "true" ] || { echo "FAIL [HUGINN_SMOKE_CPU_FLAGS]: adx=${r_adx} bmi2=${r_bmi2}" >&2; ok=0; }
    [ "$r_jc_sha" = "$EXPECTED_HUGINN_JASMINC_SHA256" ] || { echo "FAIL [HUGINN_SMOKE_JASMINC_SHA]: got=${r_jc_sha} want=${EXPECTED_HUGINN_JASMINC_SHA256}" >&2; ok=0; }
    [[ "$r_jc_ver" == *"Jasmin Compiler 2026.09.0"* ]] || { echo "FAIL [HUGINN_SMOKE_JASMINC_VER]: got=${r_jc_ver}" >&2; ok=0; }
    [ "$r_jc_ocaml" = "5.3.0" ] || { echo "FAIL [HUGINN_SMOKE_OCAML_VER]: got=${r_jc_ocaml} want=5.3.0" >&2; ok=0; }
    [ -n "$r_moon" ] && [ -n "$r_node" ] && [ -n "$r_clang" ] || { echo "FAIL [HUGINN_SMOKE_TOOLS]: missing moon/node/clang" >&2; ok=0; }

    if [ -n "$RECEIPT_OUT" ]; then
        mkdir -p "$(dirname "$RECEIPT_OUT")"
        jq -n \
            --arg schema "silverfire.jasmin.sfc013.huginn_smoke.v040" \
            --arg requirement "SFC-013" \
            --arg measured_at_utc "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
            --arg verdict "$([ "$ok" -eq 1 ] && echo PASS || echo FAIL)" \
            --arg baseline_receipt_sha256 "$EXPECTED_BASELINE_SHA256" \
            --argjson baseline_median_us "$base_med" \
            --argjson baseline_p95_us "$base_p95" \
            --argjson remote "$remote_json" \
            '{
                schema: $schema,
                requirement: $requirement,
                verdict: $verdict,
                measured_at_utc: $measured_at_utc,
                baseline_pin: {
                    receipt: "openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks-huginn.json",
                    sha256: $baseline_receipt_sha256,
                    boundary: "full_wire_moonbit_ffi_verify",
                    median_us: $baseline_median_us,
                    p95_us: $baseline_p95_us,
                    non_inferiority_margin_ratio: 1.02
                },
                remote: $remote
            }' > "$RECEIPT_OUT"
    fi

    if [ "$ok" -ne 1 ]; then
        exit 1
    fi
    echo "PASS [SFC-013 huginn read-only smoke] arch=${r_arch} adx/bmi2=true jasminc=2026.09.0 (OCaml ${r_jc_ocaml}, sha256=${r_jc_sha:0:12}...) baseline=${base_med}us/${base_p95}us dirty_state=false"
}

run_local_full_wire() {
    local cur_arch
    cur_arch="$(uname -m)"
    if [ "$cur_arch" != "x86_64" ]; then
        echo "FAIL [WRONG_HOST_ARCH]: --mode local requires x86_64 (huginn), got '${cur_arch}'" >&2
        exit 1
    fi
    verify_baseline_pin
    require_cmd moon
    require_cmd git

    if ! [[ "$PAIRS" =~ ^[0-9]+$ ]] || [ "$PAIRS" -lt 1 ]; then
        echo "FAIL [INVALID_PAIRS]: --pairs must be a positive integer (got '${PAIRS}')" >&2
        exit 2
    fi

    local stage
    stage="$(mktemp -d "${TMPDIR:-/tmp}/selune-sfc013-local.XXXXXX")"
    ACTIVE_STAGE_DIR="$stage"

    local cand_dir="${stage}/cand_build"
    local frozen_dir="${stage}/frozen_src"
    local frozen_build="${stage}/frozen_build"
    mkdir -p "$cand_dir" "$frozen_dir" "$frozen_build"

    echo "[SFC-013 1/3] Building candidate MoonBit native_runner (full_wire_moonbit_ffi_verify)..." >&2
    (
        cd "${REPO_ROOT}/examples/oracles/ecdsa/bench/mbt"
        moon build --release --target native --deny-warn --target-dir "$cand_dir" native_runner >&2
    )
    local cand_exe="${cand_dir}/native/release/build/hoskinson/ecdsa_bench/native_runner/native_runner.exe"
    test -x "$cand_exe" || { echo "FAIL: missing built candidate native_runner.exe" >&2; exit 1; }

    echo "[SFC-013 2/3] Building frozen baseline (${FROZEN_REF}) native_runner for interleaved pairing..." >&2
    git -C "$REPO_ROOT" archive "$FROZEN_REF" | tar -x -C "$frozen_dir"
    (
        cd "${frozen_dir}/examples/oracles/ecdsa/bench/mbt"
        moon build --release --target native --deny-warn --target-dir "$frozen_build" native_runner >&2
    )
    local frozen_exe="${frozen_build}/native/release/build/hoskinson/ecdsa_bench/native_runner/native_runner.exe"
    test -x "$frozen_exe" || { echo "FAIL: missing built frozen native_runner.exe" >&2; exit 1; }

    local asm_match="false"
    if cmp -s "${REPO_ROOT}/libs/crypto_jasmin/gen/x86_64/p256_point_pub.s" "${frozen_dir}/libs/crypto_jasmin/gen/x86_64/p256_point_pub.s" 2>/dev/null; then
        asm_match="true"
    fi

    echo "[SFC-013 3/3] Running ${PAIRS} randomized interleaved AB/BA full-wire P-256 pairs (unconditional, asm_match=${asm_match})..." >&2
    local cand_json="${stage}/candidate_paired.json"
    node - "$cand_exe" "$frozen_exe" "$PAIRS" "$asm_match" "$cand_json" <<'PAIR_EOF'
"use strict";
const fs = require("fs");
const { execFileSync } = require("child_process");

const [candExe, frozenExe, pairsStr, asmMatchStr, outJson] = process.argv.slice(2);
const nPairs = Number(pairsStr);
const asmMatch = asmMatchStr === "true";

function runOnce(exe) {
  const raw = execFileSync(exe, [], { encoding: "utf8", maxBuffer: 16 * 1024 * 1024 });
  return JSON.parse(raw);
}

// Deterministic randomized AB/BA order per pair
let seed = 0x5FC01399;
function nextBit() {
  seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
  return (seed >>> 31) & 1;
}

const pairedSamples = [];
let lastCand = null;
const candMeds = [];
const candP95s = [];

for (let i = 0; i < nPairs; i++) {
  const order = nextBit() === 0 ? "AB" : "BA";
  let fOut, cOut;
  if (order === "AB") {
    fOut = runOnce(frozenExe);
    cOut = runOnce(candExe);
  } else {
    cOut = runOnce(candExe);
    fOut = runOnce(frozenExe);
  }
  lastCand = cOut;
  const fm = Number(fOut.ops.p256_verify.median_us);
  const fp = Number(fOut.ops.p256_verify.p95_us);
  const cm = Number(cOut.ops.p256_verify.median_us);
  const cp = Number(cOut.ops.p256_verify.p95_us);
  candMeds.push(cm);
  candP95s.push(cp);
  pairedSamples.push({
    pair_index: i,
    order,
    frozen_median_us: fm,
    candidate_median_us: cm,
    frozen_p95_us: fp,
    candidate_p95_us: cp,
  });
}

function median(arr) {
  const s = arr.slice().sort((a, b) => a - b);
  const m = s.length >> 1;
  return s.length % 2 === 1 ? s[m] : 0.5 * (s[m - 1] + s[m]);
}

const payload = {
  host_arch: "x86_64",
  measurement_boundary: "full_wire_moonbit_ffi_verify",
  unconditional_execution: true,
  assembly_unchanged_skip: false,
  assembly_bytes_match: asmMatch,
  self_check_checksum: lastCand.self_check_checksum,
  p256_verify: {
    ...lastCand.ops.p256_verify,
    median_us: median(candMeds),
    p95_us: median(candP95s),
  },
  corpora: lastCand.corpora,
  paired_samples: pairedSamples,
};

fs.writeFileSync(outJson, JSON.stringify(payload, null, 2) + "\n");
PAIR_EOF

    evaluate_sfc013 "$cand_json" "$BASELINE_JSON" "$RECEIPT_OUT" "$ALLOW_UNPAIRED"
}

run_ssh_full_wire() {
    require_cmd ssh
    require_cmd git
    verify_baseline_pin

    local run_id
    run_id="sfc013-$(date -u +%Y%m%dT%H%M%SZ)-$$"
    local remote_stage="/tmp/selune-${run_id}"
    local remote_out
    remote_out="$(mktemp)"
    ACTIVE_TEMP_FILE="$remote_out"

    # Stream a clean git archive to an isolated ephemeral dir on huginn and clean up on EXIT
    git -C "$REPO_ROOT" archive HEAD | ssh -o BatchMode=yes -o ConnectTimeout=15 "$SSH_HOST" "
        set -euo pipefail
        stage='${remote_stage}'
        cleanup_remote() { rm -rf \"\${stage:?}\"; }
        trap cleanup_remote EXIT
        mkdir -p \"\$stage\"
        tar -x -C \"\$stage\"
        export PATH=\"\$HOME/.local/bin:\$HOME/.local/opt/jasmin-2026.09.0/bin:\$HOME/.moon/bin:\$HOME/.local/share/mise/shims:\$PATH\"
        git -C \"\$stage\" init -q
        git -C \"\$stage\" config user.name 'SFC013 Ephemeral'
        git -C \"\$stage\" config user.email 'ephemeral@local'
        git -C \"\$stage\" add -A
        git -C \"\$stage\" commit -q -m 'ephemeral stage'
        bash \"\$stage/tools/jasmin/run_huginn_full_wire_p256.sh\" --mode local --pairs '${PAIRS}' --frozen-ref HEAD --receipt-out \"\$stage/sfc013-receipt.json\" >&2
        cat \"\$stage/sfc013-receipt.json\"
    " > "$remote_out"

    if [ -n "$RECEIPT_OUT" ]; then
        mkdir -p "$(dirname "$RECEIPT_OUT")"
        cp "$remote_out" "$RECEIPT_OUT"
    fi
    local verdict
    verdict="$(jq -r '.verdict // "FAIL"' "$remote_out")"
    if [ "$verdict" != "PASS" ]; then
        echo "FAIL [SFC-013 remote huginn run]: verdict=${verdict}" >&2
        exit 1
    fi
    echo "PASS [SFC-013 remote huginn full-wire run] pairs=${PAIRS} dirty_state=false"
}

run_neg_controls() {
    verify_baseline_pin

    local stage
    stage="$(mktemp -d "${TMPDIR:-/tmp}/selune-sfc013-neg.XXXXXX")"
    ACTIVE_STAGE_DIR="$stage"

    # Generate 1 passing paired fixture + 9 distinct negative-control fixtures (zero Python)
    node - "$stage" <<'FIX_EOF'
"use strict";
const fs = require("fs");
const path = require("path");

const dir = process.argv[2];

function makePairs(n, scaleMed, scaleP95, noiseAmp, degenerate = false) {
  const out = [];
  let s = 0x12345678;
  function rand() {
    s = (Math.imul(s, 1664525) + 1013904223) >>> 0;
    return (s >>> 0) / 4294967296 - 0.5; // [-0.5, 0.5)
  }
  for (let i = 0; i < n; i++) {
    const jitter = degenerate ? 0 : rand() * noiseAmp;
    const baseM = 29.0912 + (degenerate ? 0 : rand() * 0.12);
    const baseP = 29.5201 + (degenerate ? 0 : rand() * 0.14);
    out.push({
      pair_index: i,
      order: i % 2 === 0 ? "AB" : "BA",
      frozen_median_us: baseM,
      candidate_median_us: baseM * (scaleMed + jitter),
      frozen_p95_us: baseP,
      candidate_p95_us: baseP * (scaleP95 + jitter),
    });
  }
  return out;
}

function baseGood(overrides = {}) {
  return {
    host_arch: "x86_64",
    measurement_boundary: "full_wire_moonbit_ffi_verify",
    unconditional_execution: true,
    assembly_unchanged_skip: false,
    assembly_bytes_match: true,
    self_check_checksum: 1305428567,
    p256_verify: {
      status: "ok",
      batches: 25,
      iters_per_batch: 240,
      median_us: 29.15,
      p95_us: 29.60,
      checksum: 60,
    },
    corpora: {
      wycheproof_p256_valid: { status: "ok", vectors: 174, strict_matched: 174 },
      wycheproof_p256_all: { status: "ok", vectors: 484, strict_matched: 484 },
    },
    paired_samples: makePairs(100, 1.002, 1.003, 0.004, false),
    ...overrides,
  };
}

function writeFix(name, obj) {
  fs.writeFileSync(path.join(dir, `${name}.json`), JSON.stringify(obj, null, 2) + "\n");
}

// Positive control: matched full-wire + 100 pairs well within 2% BCa margin
writeFix("pc_passing_full_wire", baseGood());

// NC-1: Preparsed C limbs (25.76 us) substituted even when assembly bytes match
writeFix("nc1_preparsed_25_76", baseGood({
  measurement_boundary: "c_preparsed_limbs_only",
  assembly_bytes_match: true,
  p256_verify: { status: "ok", batches: 25, iters_per_batch: 240, median_us: 25.76, p95_us: 25.92, checksum: 60 },
  paired_samples: makePairs(100, 0.885, 0.878, 0.004, false),
}));

// NC-2: Full-wire median regression > 2% (29.85 us = +2.61%) with matching asm
writeFix("nc2_median_regression", baseGood({
  assembly_bytes_match: true,
  p256_verify: { status: "ok", batches: 25, iters_per_batch: 240, median_us: 29.85, p95_us: 29.95, checksum: 60 },
  paired_samples: makePairs(100, 1.026, 1.014, 0.004, false),
}));

// NC-3: Full-wire p95 regression > 2% (30.30 us = +2.64%) while median passes
writeFix("nc3_p95_regression", baseGood({
  assembly_bytes_match: true,
  p256_verify: { status: "ok", batches: 25, iters_per_batch: 240, median_us: 29.12, p95_us: 30.30, checksum: 60 },
  paired_samples: makePairs(100, 1.001, 1.026, 0.004, false),
}));

// NC-4: Point ratio passes (<= 1.02) but high variance pushes 95% BCa UCB > 1.02
writeFix("nc4_bca_ucb_exceeds_margin", baseGood({
  p256_verify: { status: "ok", batches: 25, iters_per_batch: 240, median_us: 29.50, p95_us: 29.90, checksum: 60 },
  paired_samples: makePairs(100, 1.018, 1.018, 0.30, false),
}));

// NC-5: Under-sampled pairs (< 100 floor)
writeFix("nc5_undersampled_pairs", baseGood({
  paired_samples: makePairs(50, 1.001, 1.001, 0.004, false),
}));

// NC-6: Degenerate zero-variance pairs -> handled as OWED (fail-closed)
writeFix("nc6_degenerate_interval", baseGood({
  paired_samples: makePairs(100, 1.000, 1.000, 0.0, true),
}));

// NC-7: Wrong host arch (aarch64 instead of x86_64 huginn)
writeFix("nc7_wrong_host_arch", baseGood({
  host_arch: "aarch64",
}));

// NC-8: Skipped because assembly bytes unchanged
writeFix("nc8_skipped_unchanged_asm", baseGood({
  assembly_unchanged_skip: true,
  unconditional_execution: false,
}));

// NC-9: Differential Wycheproof corpus mismatch (483/484)
writeFix("nc9_wycheproof_mismatch", baseGood({
  corpora: {
    wycheproof_p256_valid: { status: "ok", vectors: 174, strict_matched: 174 },
    wycheproof_p256_all: { status: "ok", vectors: 484, strict_matched: 483 },
  },
}));
FIX_EOF

    # Verify positive control PASSES
    local pc_out="${stage}/pc_verdict.json"
    if ! evaluate_sfc013 "${stage}/pc_passing_full_wire.json" "$BASELINE_JSON" "$pc_out" 0 >/dev/null 2>&1; then
        echo "FAIL [SFC-013 positive control]: expected passing full-wire paired fixture to PASS" >&2
        exit 1
    fi
    jq -e '.verdict == "PASS" and .admission_status == "admitted" and .paired_analysis.sfc013_full_paired_admitted == true' "$pc_out" >/dev/null || {
        echo "FAIL [SFC-013 positive control]: unexpected receipt fields in ${pc_out}" >&2
        exit 1
    }
    echo "PASS [SFC-013 positive control] matched full-wire 100-pair BCa 2% margin admitted"

    # Verify all 9 negative controls REJECT with the exact expected failure code
    local cases=(
        "nc1_preparsed_25_76:BOUNDARY_MISMATCH_PREPARSED:rejected"
        "nc2_median_regression:MEDIAN_REGRESSION_EXCEEDS_MARGIN:rejected"
        "nc3_p95_regression:P95_REGRESSION_EXCEEDS_MARGIN:rejected"
        "nc4_bca_ucb_exceeds_margin:BCA_MEDIAN_EXCEEDS_MARGIN:rejected"
        "nc5_undersampled_pairs:INSUFFICIENT_PAIRED_SAMPLES:rejected"
        "nc6_degenerate_interval:DEGENERATE_BOOTSTRAP_INTERVAL:owed"
        "nc7_wrong_host_arch:WRONG_HOST_ARCH:rejected"
        "nc8_skipped_unchanged_asm:UNCONDITIONAL_CHECK_SKIPPED:rejected"
        "nc9_wycheproof_mismatch:DIFFERENTIAL_CORPUS_MISMATCH:rejected"
    )

    local entry name want_code want_status out_json
    for entry in "${cases[@]}"; do
        name="${entry%%:*}"
        local rest="${entry#*:}"
        want_code="${rest%%:*}"
        want_status="${rest#*:}"
        out_json="${stage}/${name}_verdict.json"
        if evaluate_sfc013 "${stage}/${name}.json" "$BASELINE_JSON" "$out_json" 0 >/dev/null 2>&1; then
            echo "FAIL [SFC-013 neg-control ${name}]: expected rejection (${want_code}) but evaluator passed!" >&2
            exit 1
        fi
        if ! jq -e --arg c "$want_code" --arg st "$want_status" '
            .verdict == "FAIL" and
            .admission_status == $st and
            (.failures | any(startswith($c + ":")))
        ' "$out_json" >/dev/null; then
            echo "FAIL [SFC-013 neg-control ${name}]: expected code=${want_code} status=${want_status}, got:" >&2
            cat "$out_json" >&2
            exit 1
        fi
        echo "PASS [SFC-013 neg-control rejected] ${name} (${want_code}, status=${want_status})"
    done

    echo "PASS [SFC-013 controls summary] 1/1 positive control admitted + 9/9 negative controls rejected"
}

case "$MODE" in
    smoke)
        run_smoke_huginn
        ;;
    evaluate)
        [ -n "$CANDIDATE_JSON" ] || { echo "FAIL: --candidate-json is required for --mode evaluate" >&2; usage; }
        evaluate_sfc013 "$CANDIDATE_JSON" "$BASELINE_JSON" "$RECEIPT_OUT" "$ALLOW_UNPAIRED"
        ;;
    neg-control)
        run_neg_controls
        ;;
    local)
        run_local_full_wire
        ;;
    ssh)
        run_ssh_full_wire
        ;;
    *)
        echo "FAIL: unknown mode '${MODE}'" >&2
        usage
        ;;
esac
