#!/usr/bin/env bash
# Silverfire v0.4.0 Unconditional Full-Wire P-256 Verification Gate on huginn (SFC-013)
#
# Enforces OWNER-DECISIONS.md #10 & openspec/changes/selune-v040-silverfire-closure:
#   - Unconditional execution on huginn (x86_64) even when p256_point_pub.s bytes match
#   - True independent pinned baseline comparator (default frozen release tag v0.3.2;
#     self-comparison where baseline_commit == candidate_commit fails closed)
#   - Matched full-wire boundary (`full_wire_moonbit_ffi_verify`: SEC1 compressed key
#     decompression + DER decode + MoonBit->C FFI dispatch -> x86-64 Jasmin verifier +
#     pinned Wycheproof v1 484/484 differential corpus)
#   - Explicit rejection of the preparsed C limbs boundary (`c_preparsed_limbs_only`, 25.76 us)
#   - Owner-approved 2% one-sided paired non-inferiority margin (ratio <= 1.02) on BOTH
#     median (historical baseline 29.0912 us) AND p95 (historical baseline 29.5201 us),
#     evaluated with 10,000-resample BCa one-sided 95% upper confidence bounds over >= 100
#     interleaved AB/BA pairs (degenerate intervals fail closed as OWED)
#   - Full pair-side comparator_provenance + digest-pinned raw_pairs retained in receipt
#     so --mode evaluate independently verifies provenance, digest, and BCa recomputation
#   - Clean read-only SSH smoke mode and ephemeral git-bundle SSH execution leaving
#     zero dirty state on huginn
#
# Zero Python: bash + node + jq + sha256sum + ssh + git.
set -euo pipefail

usage() {
    cat >&2 <<'EOF'
Usage:
  run_huginn_full_wire_p256.sh --mode <smoke|evaluate|neg-control|local|ssh> [options]

Modes:
  smoke        Read-only SSH check against the specified x86_64 host verifying toolchain, CPU flags,
               jasminc 2026.09.0 (OCaml 5.3.0), local baseline receipt pin, and distinct
               pinned baseline ref resolution (zero dirty state)
  evaluate     Evaluate a candidate measurement or emitted receipt JSON against SFC-013
               full-wire + comparator_provenance + raw_pairs digest + 2% BCa margin gate
  neg-control  Run local positive controls (incl. receipt round-trip) + 18 fail-closed
               negative controls (preparsed 25.76 us, median/p95 > 2% regressions,
               BCa UCB > 1.02, <100 pairs, degenerate interval, wrong arch, unchanged-asm
               skip, Wycheproof mismatch, self-comparison, missing/malformed provenance,
               missing/tampered raw_pairs/digest, reported BCa UCB mismatch)
  local        Build independent baseline (<frozen-ref>) and candidate (HEAD) binaries
               from clean git archives and run paired full-wire verification locally (x86_64)
  ssh          Transfer a git bundle containing BOTH <frozen-ref> and HEAD to the specified host,
               clone an ephemeral repo, build BOTH distinct commits independently, verify
               the receipt locally, and clean up the remote temp dir on EXIT (dirty_state=false)

Options:
  --host <ssh-host>            SSH target host (required for ssh/smoke, or set P256_SSH_HOST)
  --baseline-json <file>       Baseline receipt JSON (default: openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks-huginn.json)
  --candidate-json <file>      Candidate measurement or receipt JSON (required for --mode evaluate)
  --receipt-out <file>         Write structured SFC-013 JSON verdict/receipt to <file>
  --pairs <N>                  Interleaved pair count for local/ssh run (default: 100)
  --frozen-ref <git-ref>       Pinned independent baseline git ref (default: v0.3.2; must differ from HEAD)
  --candidate-ref <git-ref>    Optional candidate ref label recorded in comparator_provenance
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

MODE="local"
SSH_HOST="${P256_SSH_HOST:-}"
BASELINE_JSON="${REPO_ROOT}/openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks-huginn.json"
CANDIDATE_JSON=""
RECEIPT_OUT=""
PAIRS=100
FROZEN_REF="v0.3.2"
CANDIDATE_REF=""
ALLOW_UNPAIRED=0

ACTIVE_STAGE_DIR=""
ACTIVE_TEMP_FILE=""
ACTIVE_BUNDLE_FILE=""
ACTIVE_RECHECK_FILE=""
cleanup_all() {
    if [ -n "$ACTIVE_STAGE_DIR" ]; then
        rm -rf "${ACTIVE_STAGE_DIR:?}"
    fi
    if [ -n "$ACTIVE_TEMP_FILE" ]; then
        rm -f "${ACTIVE_TEMP_FILE:?}"
    fi
    if [ -n "$ACTIVE_BUNDLE_FILE" ]; then
        rm -f "${ACTIVE_BUNDLE_FILE:?}"
    fi
    if [ -n "$ACTIVE_RECHECK_FILE" ]; then
        rm -f "${ACTIVE_RECHECK_FILE:?}"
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
        --candidate-ref)
            [ $# -ge 2 ] || usage
            CANDIDATE_REF="$2"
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

if [[ "$MODE" == ssh || "$MODE" == smoke ]]; then
    if [[ ! "$SSH_HOST" =~ ^[A-Za-z0-9_][A-Za-z0-9_.@-]*$ ]]; then
        echo "FAIL [SSH_HOST_REQUIRED]: specify an SSH alias with --host or P256_SSH_HOST" >&2
        exit 2
    fi
fi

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

validate_ref_token() {
    local label="$1"
    local val="$2"
    if [ -z "$val" ] || ! [[ "$val" =~ ^[A-Za-z0-9._/@~^+-]+$ ]]; then
        echo "FAIL [INVALID_GIT_REF]: ${label} must match ^[A-Za-z0-9._/@~^+-]+$ (got '${val}')" >&2
        exit 2
    fi
}

CANDIDATE_REF_RESOLVED=""
CANDIDATE_COMMIT=""
CANDIDATE_TREE_SHA=""
BASELINE_COMMIT=""
BASELINE_TREE_SHA=""
FROZEN_FULL_REF=""

resolve_comparator_refs() {
    require_cmd git
    validate_ref_token "--frozen-ref" "$FROZEN_REF"

    if [ -n "$CANDIDATE_REF" ]; then
        validate_ref_token "--candidate-ref" "$CANDIDATE_REF"
        CANDIDATE_REF_RESOLVED="$CANDIDATE_REF"
    else
        CANDIDATE_REF_RESOLVED="$(git -C "$REPO_ROOT" symbolic-ref -q --short HEAD 2>/dev/null || echo "HEAD")"
        validate_ref_token "HEAD ref" "$CANDIDATE_REF_RESOLVED"
    fi

    if ! CANDIDATE_COMMIT="$(git -C "$REPO_ROOT" rev-parse --verify --quiet "HEAD^{commit}")"; then
        echo "FAIL [CANDIDATE_REF_UNRESOLVED]: cannot resolve HEAD^{commit} in ${REPO_ROOT}" >&2
        exit 1
    fi
    if ! CANDIDATE_TREE_SHA="$(git -C "$REPO_ROOT" rev-parse --verify --quiet "HEAD^{tree}")"; then
        echo "FAIL [CANDIDATE_REF_UNRESOLVED]: cannot resolve HEAD^{tree} in ${REPO_ROOT}" >&2
        exit 1
    fi
    if ! BASELINE_COMMIT="$(git -C "$REPO_ROOT" rev-parse --verify --quiet "${FROZEN_REF}^{commit}")"; then
        echo "FAIL [FROZEN_REF_UNRESOLVED]: cannot resolve baseline ref '${FROZEN_REF}^{commit}' in ${REPO_ROOT}" >&2
        exit 1
    fi
    if ! BASELINE_TREE_SHA="$(git -C "$REPO_ROOT" rev-parse --verify --quiet "${FROZEN_REF}^{tree}")"; then
        echo "FAIL [FROZEN_REF_UNRESOLVED]: cannot resolve baseline ref '${FROZEN_REF}^{tree}' in ${REPO_ROOT}" >&2
        exit 1
    fi

    if [ "$BASELINE_COMMIT" = "$CANDIDATE_COMMIT" ]; then
        echo "FAIL [SELF_COMPARISON_FORBIDDEN]: --frozen-ref '${FROZEN_REF}' resolves to candidate HEAD commit ${CANDIDATE_COMMIT}; distinct independent pinned baseline commit required" >&2
        exit 1
    fi

    if ! git -C "$REPO_ROOT" cat-file -e "${BASELINE_COMMIT}:examples/oracles/ecdsa/bench/mbt/native_runner/main.mbt" 2>/dev/null; then
        echo "FAIL [BASELINE_RUNNER_MISSING]: baseline commit ${BASELINE_COMMIT} (${FROZEN_REF}) lacks examples/oracles/ecdsa/bench/mbt/native_runner/main.mbt" >&2
        exit 1
    fi
    if ! git -C "$REPO_ROOT" cat-file -e "${CANDIDATE_COMMIT}:examples/oracles/ecdsa/bench/mbt/native_runner/main.mbt" 2>/dev/null; then
        echo "FAIL [CANDIDATE_RUNNER_MISSING]: candidate commit ${CANDIDATE_COMMIT} (${CANDIDATE_REF_RESOLVED}) lacks examples/oracles/ecdsa/bench/mbt/native_runner/main.mbt" >&2
        exit 1
    fi

    FROZEN_FULL_REF="$(git -C "$REPO_ROOT" rev-parse --symbolic-full-name "$FROZEN_REF" 2>/dev/null || true)"
    if [ -n "$FROZEN_FULL_REF" ]; then
        validate_ref_token "resolved full ref" "$FROZEN_FULL_REF"
    fi
}

evaluate_sfc013() {
    local cand_file="$1"
    local base_file="$2"
    local out_file="$3"
    local allow_unpaired="$4"

    verify_baseline_pin

    node - "$cand_file" "$base_file" "$out_file" "$allow_unpaired" "$EXPECTED_BASELINE_SHA256" "$REPO_ROOT" "$FROZEN_REF" <<'NODE_EOF'
"use strict";
const fs = require("fs");
const crypto = require("crypto");
const { execFileSync } = require("child_process");

const [candPath, basePath, outPath, allowUnpairedStr, baseSha, repoRoot, frozenRef] = process.argv.slice(2);
const allowUnpaired = allowUnpairedStr === "1";

function gitRevParse(spec) {
  try {
    return execFileSync("git", ["-C", repoRoot, "rev-parse", "--verify", "--quiet", spec], {
      encoding: "utf8",
      stdio: ["ignore", "pipe", "ignore"],
    }).trim();
  } catch {
    return null;
  }
}

function gitBlobSha256(commit, relPath) {
  try {
    const buf = execFileSync("git", ["-C", repoRoot, "show", `${commit}:${relPath}`], {
      maxBuffer: 16 * 1024 * 1024,
      stdio: ["ignore", "pipe", "ignore"],
    });
    return crypto.createHash("sha256").update(buf).digest("hex");
  } catch {
    return null;
  }
}

const MARGIN_RATIO = 1.02;
const MIN_PAIRS = 100;
const BOOTSTRAP_RESAMPLES = 10000;
const MEDIAN_BCA_SEED = 0x5FC01301;
const P95_BCA_SEED = 0x5FC01302;
const EXPECTED_SELF_CHECK = 1305428567;
const EXPECTED_P256_CHECKSUM = 60;
const EXPECTED_WP_VALID = 174;
const EXPECTED_WP_ALL = 484;
const Z_95_ONE_SIDED = 1.6448536269514722;
const STAT_TOL = 1e-9;
const SUMMARY_TOL = 1e-6;

const HEX40_RE = /^[0-9a-f]{40}$/;
const HEX64_RE = /^[0-9a-f]{64}$/;

function loadJson(p, label) {
  try {
    return JSON.parse(fs.readFileSync(p, "utf8"));
  } catch (err) {
    console.error(`FAIL [${label}_JSON_INVALID]: ${err.message}`);
    process.exit(1);
  }
}

function isNonEmptyStr(v) {
  return typeof v === "string" && v.trim().length > 0;
}

function isHex40(v) {
  return typeof v === "string" && HEX40_RE.test(v);
}

function isHex64(v) {
  return typeof v === "string" && HEX64_RE.test(v);
}

function isPosInt(v) {
  return typeof v === "number" && Number.isSafeInteger(v) && v > 0;
}

function approxEqual(a, b, tol) {
  return (
    typeof a === "number" &&
    typeof b === "number" &&
    Number.isFinite(a) &&
    Number.isFinite(b) &&
    Math.abs(a - b) <= tol
  );
}

function canonicalizePair(p) {
  return {
    pair_index: p.pair_index,
    order: p.order,
    baseline_median_us: p.baseline_median_us,
    candidate_median_us: p.candidate_median_us,
    baseline_p95_us: p.baseline_p95_us,
    candidate_p95_us: p.candidate_p95_us,
  };
}

function computeRawPairsSha256(pairs) {
  const canonical = JSON.stringify(pairs.map(canonicalizePair));
  return crypto.createHash("sha256").update(canonical, "utf8").digest("hex");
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

// Paired ratio statistic: median(candidate) / median(baseline)
function pairedRatioStat(baseVals, candVals) {
  const mb = median(baseVals);
  const mc = median(candVals);
  if (!(mb > 0) || !(mc > 0)) return NaN;
  return mc / mb;
}

// One-sided 95% BCa upper confidence bound for paired ratio statistic
function pairedBcaUpper95(baseVals, candVals, seed) {
  const n = baseVals.length;
  const thetaHat = pairedRatioStat(baseVals, candVals);
  if (!Number.isFinite(thetaHat)) {
    return { degenerate: true, reason: "non_finite_point_estimate", theta_hat: null, bca_ucb95: null, resamples: BOOTSTRAP_RESAMPLES };
  }

  // Check per-pair ratio variance for degeneracy
  const pairRatios = new Array(n);
  let minR = Infinity, maxR = -Infinity;
  for (let i = 0; i < n; i++) {
    const r = candVals[i] / baseVals[i];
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
  const sampleB = new Array(n);
  const sampleC = new Array(n);
  let lessCount = 0;
  let equalCount = 0;
  let bMin = Infinity, bMax = -Infinity;

  for (let b = 0; b < BOOTSTRAP_RESAMPLES; b++) {
    for (let i = 0; i < n; i++) {
      const idx = Math.floor(rng() * n);
      sampleB[i] = baseVals[idx];
      sampleC[i] = candVals[idx];
    }
    const stat = pairedRatioStat(sampleB, sampleC);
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
    const jb = [];
    const jc = [];
    for (let j = 0; j < n; j++) {
      if (j === i) continue;
      jb.push(baseVals[j]);
      jc.push(candVals[j]);
    }
    jack[i] = pairedRatioStat(jb, jc);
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

// Support both raw measurement payloads and emitted SFC-013 receipts for idempotent re-verification
const p256 = (cand.p256_verify && typeof cand.p256_verify === "object")
  ? cand.p256_verify
  : ((cand.candidate && typeof cand.candidate === "object") ? cand.candidate : {});
const selfCheck = cand.self_check_checksum ?? cand?.candidate?.self_check_checksum;
const wpValid = cand?.corpora?.wycheproof_p256_valid || cand?.candidate?.wycheproof_p256_valid || {};
const wpAll = cand?.corpora?.wycheproof_p256_all || cand?.candidate?.wycheproof_p256_all || {};

// 1. Unconditional execution guard (never skipped when asm unchanged)
if (cand.assembly_unchanged_skip === true || cand.unconditional_execution === false) {
  fail("UNCONDITIONAL_CHECK_SKIPPED", "SFC-013 must run unconditionally on x86_64 even when assembly bytes match");
}

// 2. Host architecture guard
if (cand.host_arch !== "x86_64") {
  fail("WRONG_HOST_ARCH", `expected host_arch='x86_64', got '${cand.host_arch}'`);
}

// 3. Exact wire boundary guard (reject preparsed C limbs 25.76 us even if asm matches)
if (cand.measurement_boundary === "c_preparsed_limbs_only") {
  fail(
    "BOUNDARY_MISMATCH_PREPARSED",
    `preparsed C-limbs boundary ('c_preparsed_limbs_only', median=${p256.median_us} us) is forbidden for SFC-013; full_wire_moonbit_ffi_verify required even when assembly_bytes_match=${cand.assembly_bytes_match}`
  );
} else if (cand.measurement_boundary !== "full_wire_moonbit_ffi_verify") {
  fail(
    "BOUNDARY_MISMATCH_PREPARSED",
    `expected measurement_boundary='full_wire_moonbit_ffi_verify', got '${cand.measurement_boundary}'`
  );
}

// Exact all-pass calibration XOR reachability for bench_op_json("p256_verify", warmup=20, init=40, batches=25):
// Calibration runs up to 10 steps multiplying iters by scale in [2..8] (clamped at 500000); 25 (odd) batches
// cancel the final calibration iters, leaving acc = 20 ^ a_0 ^ ... ^ a_{m-1} (60 for 2-step calibration,
// 60 ^ a_1 for 3-step calibration when fast CPUs cross the 6 ms target on step 2, etc.).
function isValidAllPassP256CalChecksum(checksum, itersPerBatch) {
  if (!Number.isSafeInteger(checksum) || checksum <= 0) return false;
  if (itersPerBatch === undefined || itersPerBatch === null) {
    return checksum === EXPECTED_P256_CHECKSUM;
  }
  if (!Number.isSafeInteger(itersPerBatch) || itersPerBatch < 40 || itersPerBatch > 500000) {
    return false;
  }
  const seen = new Set();
  const stack = [[40, 20, 1]];
  while (stack.length > 0) {
    const [cur, accBeforeFinal, step] = stack.pop();
    if (cur === itersPerBatch && accBeforeFinal === checksum) return true;
    if (step >= 10 || cur >= itersPerBatch) continue;
    const nextAcc = accBeforeFinal ^ cur;
    for (let s = 2; s <= 8; s++) {
      const nxt = Math.min(500000, cur * s);
      if (nxt <= cur || nxt > itersPerBatch) continue;
      const key = `${nxt}:${nextAcc}:${step + 1}`;
      if (!seen.has(key)) {
        seen.add(key);
        stack.push([nxt, nextAcc, step + 1]);
      }
    }
  }
  return false;
}

// 4. Differential & DCE checksum verification
if (selfCheck !== EXPECTED_SELF_CHECK) {
  fail("DIFFERENTIAL_CORPUS_MISMATCH", `self_check_checksum=${selfCheck}, expected ${EXPECTED_SELF_CHECK}`);
}
if (p256.status !== "ok" || !isValidAllPassP256CalChecksum(p256.checksum, p256.iters_per_batch)) {
  fail("DIFFERENTIAL_CORPUS_MISMATCH", `p256_verify status=${p256.status}, checksum=${p256.checksum}, iters=${p256.iters_per_batch ?? "n/a"} (expected ok / reachable all-pass calibration XOR)`);
}
if (wpValid.vectors !== EXPECTED_WP_VALID || wpValid.strict_matched !== EXPECTED_WP_VALID) {
  fail("DIFFERENTIAL_CORPUS_MISMATCH", `wycheproof_p256_valid strict_matched=${wpValid.strict_matched}/${wpValid.vectors} (expected ${EXPECTED_WP_VALID}/${EXPECTED_WP_VALID})`);
}
if (wpAll.vectors !== EXPECTED_WP_ALL || wpAll.strict_matched !== EXPECTED_WP_ALL) {
  fail("DIFFERENTIAL_CORPUS_MISMATCH", `wycheproof_p256_all strict_matched=${wpAll.strict_matched}/${wpAll.vectors} (expected ${EXPECTED_WP_ALL}/${EXPECTED_WP_ALL})`);
}

// 5. Comparator provenance & independent baseline verification
const rawProv = cand.comparator_provenance;
let normalizedProv = null;
if (!rawProv || typeof rawProv !== "object" || Array.isArray(rawProv)) {
  if (!allowUnpaired) {
    fail("COMPARATOR_PROVENANCE_INVALID", "comparator_provenance object is missing");
  }
} else {
  const missingOrBad = [];
  if (!isNonEmptyStr(rawProv.baseline_ref)) missingOrBad.push("baseline_ref");
  if (!isHex40(rawProv.baseline_commit)) missingOrBad.push("baseline_commit");
  if (!isHex40(rawProv.baseline_tree_sha)) missingOrBad.push("baseline_tree_sha");
  if (!isHex64(rawProv.baseline_exe_sha256)) missingOrBad.push("baseline_exe_sha256");
  if (!isPosInt(rawProv.baseline_exe_bytes)) missingOrBad.push("baseline_exe_bytes");
  if (!isNonEmptyStr(rawProv.candidate_ref)) missingOrBad.push("candidate_ref");
  if (!isHex40(rawProv.candidate_commit)) missingOrBad.push("candidate_commit");
  if (!isHex40(rawProv.candidate_tree_sha)) missingOrBad.push("candidate_tree_sha");
  if (!isHex64(rawProv.candidate_exe_sha256)) missingOrBad.push("candidate_exe_sha256");
  if (!isPosInt(rawProv.candidate_exe_bytes)) missingOrBad.push("candidate_exe_bytes");
  if (typeof rawProv.distinct_commits !== "boolean") missingOrBad.push("distinct_commits");
  if (typeof rawProv.baseline_vs_candidate_asm_sha256_equal !== "boolean") {
    missingOrBad.push("baseline_vs_candidate_asm_sha256_equal");
  }

  if (missingOrBad.length > 0) {
    fail("COMPARATOR_PROVENANCE_INVALID", `missing or malformed comparator_provenance field(s): ${missingOrBad.join(", ")}`);
  }

  const commitsValid = isHex40(rawProv.baseline_commit) && isHex40(rawProv.candidate_commit);
  const actualDistinct = commitsValid ? (rawProv.baseline_commit !== rawProv.candidate_commit) : false;
  if (commitsValid && !actualDistinct) {
    fail(
      "SELF_COMPARISON_FORBIDDEN",
      `baseline_commit (${rawProv.baseline_commit}) equals candidate_commit (${rawProv.candidate_commit}); independent pinned baseline commit required`
    );
  } else if (commitsValid && rawProv.distinct_commits === false) {
    fail("SELF_COMPARISON_FORBIDDEN", "comparator_provenance.distinct_commits is false");
  }

  if (
    cand.assembly_bytes_match !== undefined &&
    typeof rawProv.baseline_vs_candidate_asm_sha256_equal === "boolean" &&
    Boolean(cand.assembly_bytes_match) !== rawProv.baseline_vs_candidate_asm_sha256_equal
  ) {
    fail(
      "COMPARATOR_PROVENANCE_INVALID",
      `assembly_bytes_match (${Boolean(cand.assembly_bytes_match)}) disagrees with comparator_provenance.baseline_vs_candidate_asm_sha256_equal (${rawProv.baseline_vs_candidate_asm_sha256_equal})`
    );
  }

  // Bind provenance commits, trees, and assembly digests against trusted local Git history
  // so standalone `--mode evaluate` replay cannot accept spoofed trees or unregistered baselines.
  const registeredBaselineCommit = gitRevParse(`${frozenRef}^{commit}`);
  if (!registeredBaselineCommit || !isHex40(registeredBaselineCommit)) {
    fail(
      "UNREGISTERED_BASELINE_COMMIT",
      `cannot resolve registered baseline ref '${frozenRef}^{commit}' in repository '${repoRoot}'`
    );
  } else if (commitsValid && rawProv.baseline_commit !== registeredBaselineCommit) {
    fail(
      "UNREGISTERED_BASELINE_COMMIT",
      `baseline_commit (${rawProv.baseline_commit}) does not match registered comparator '${frozenRef}' (${registeredBaselineCommit})`
    );
  }

  if (commitsValid) {
    const actualBaseTree = gitRevParse(`${rawProv.baseline_commit}^{tree}`);
    if (!actualBaseTree || actualBaseTree !== rawProv.baseline_tree_sha) {
      fail(
        "COMPARATOR_TREE_MISMATCH",
        `baseline_tree_sha (${rawProv.baseline_tree_sha}) does not match git ${rawProv.baseline_commit}^{tree} (${actualBaseTree ?? "unresolved"})`
      );
    }
    const actualCandTree = gitRevParse(`${rawProv.candidate_commit}^{tree}`);
    if (!actualCandTree || actualCandTree !== rawProv.candidate_tree_sha) {
      fail(
        "COMPARATOR_TREE_MISMATCH",
        `candidate_tree_sha (${rawProv.candidate_tree_sha}) does not match git ${rawProv.candidate_commit}^{tree} (${actualCandTree ?? "unresolved"})`
      );
    }
    if (
      isHex64(rawProv.baseline_exe_sha256) &&
      isHex64(rawProv.candidate_exe_sha256) &&
      rawProv.baseline_exe_sha256 === rawProv.candidate_exe_sha256
    ) {
      fail(
        "COMPARATOR_PROVENANCE_INVALID",
        `baseline_exe_sha256 equals candidate_exe_sha256 (${rawProv.baseline_exe_sha256}) across distinct commits`
      );
    }
    const asmRel = "libs/crypto_jasmin/gen/x86_64/p256_point_pub.s";
    const actualBaseAsmSha = gitBlobSha256(rawProv.baseline_commit, asmRel);
    const actualCandAsmSha = gitBlobSha256(rawProv.candidate_commit, asmRel);
    if (isHex64(rawProv.baseline_asm_sha256) && actualBaseAsmSha && rawProv.baseline_asm_sha256 !== actualBaseAsmSha) {
      fail(
        "COMPARATOR_ASM_DIGEST_MISMATCH",
        `baseline_asm_sha256 (${rawProv.baseline_asm_sha256}) does not match git ${rawProv.baseline_commit}:${asmRel} (${actualBaseAsmSha})`
      );
    }
    if (isHex64(rawProv.candidate_asm_sha256) && actualCandAsmSha && rawProv.candidate_asm_sha256 !== actualCandAsmSha) {
      fail(
        "COMPARATOR_ASM_DIGEST_MISMATCH",
        `candidate_asm_sha256 (${rawProv.candidate_asm_sha256}) does not match git ${rawProv.candidate_commit}:${asmRel} (${actualCandAsmSha})`
      );
    }
    if (
      actualBaseAsmSha &&
      actualCandAsmSha &&
      typeof rawProv.baseline_vs_candidate_asm_sha256_equal === "boolean" &&
      (actualBaseAsmSha === actualCandAsmSha) !== rawProv.baseline_vs_candidate_asm_sha256_equal
    ) {
      fail(
        "COMPARATOR_ASM_DIGEST_MISMATCH",
        `baseline_vs_candidate_asm_sha256_equal (${rawProv.baseline_vs_candidate_asm_sha256_equal}) disagrees with git blob comparison (${actualBaseAsmSha === actualCandAsmSha})`
      );
    }
  }

  normalizedProv = {
    baseline_ref: rawProv.baseline_ref ?? null,
    baseline_commit: rawProv.baseline_commit ?? null,
    baseline_tree_sha: rawProv.baseline_tree_sha ?? null,
    baseline_exe_sha256: rawProv.baseline_exe_sha256 ?? null,
    baseline_exe_bytes: rawProv.baseline_exe_bytes ?? null,
    candidate_ref: rawProv.candidate_ref ?? null,
    candidate_commit: rawProv.candidate_commit ?? null,
    candidate_tree_sha: rawProv.candidate_tree_sha ?? null,
    candidate_exe_sha256: rawProv.candidate_exe_sha256 ?? null,
    candidate_exe_bytes: rawProv.candidate_exe_bytes ?? null,
    distinct_commits: actualDistinct,
    baseline_vs_candidate_asm_sha256_equal:
      typeof rawProv.baseline_vs_candidate_asm_sha256_equal === "boolean"
        ? rawProv.baseline_vs_candidate_asm_sha256_equal
        : Boolean(cand.assembly_bytes_match),
  };
  if (isHex64(rawProv.baseline_asm_sha256)) {
    normalizedProv.baseline_asm_sha256 = rawProv.baseline_asm_sha256;
  }
  if (isHex64(rawProv.candidate_asm_sha256)) {
    normalizedProv.candidate_asm_sha256 = rawProv.candidate_asm_sha256;
  }
}

// 6. Point ratio check vs frozen historical full-wire baseline (29.0912 us median / 29.5201 us p95)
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

// 7. Digest-pinned raw paired samples + independent BCa 95% one-sided recomputation
const rawPairs = Array.isArray(cand.raw_pairs) ? cand.raw_pairs : null;
let canonicalPairs = null;
let computedRawPairsSha256 = null;

let pairedStats = {
  statistical_mode: "paired_bca_95_one_sided",
  bca_method: "deterministic_paired_bca_95_one_sided_mulberry32_v1",
  median_seed: MEDIAN_BCA_SEED,
  p95_seed: P95_BCA_SEED,
  retained_pairs: rawPairs ? rawPairs.length : 0,
  min_pairs_required: MIN_PAIRS,
  bootstrap_resamples: BOOTSTRAP_RESAMPLES,
  margin_ratio: MARGIN_RATIO,
  raw_pairs_sha256: null,
  median: null,
  p95: null,
  sfc013_full_paired_admitted: false,
};

function verifyReportedMetric(label, rep, live) {
  if (!rep || typeof rep !== "object") {
    fail("REPORTED_BCA_MISMATCH", `reported paired_analysis.${label} missing`);
    return;
  }
  if (Boolean(rep.degenerate) !== Boolean(live.degenerate)) {
    fail("REPORTED_BCA_MISMATCH", `reported paired_analysis.${label}.degenerate=${rep.degenerate} disagrees with live recomputation (${live.degenerate})`);
    return;
  }
  if (rep.resamples !== undefined && rep.resamples !== live.resamples) {
    fail("REPORTED_BCA_MISMATCH", `reported paired_analysis.${label}.resamples=${rep.resamples} != ${live.resamples}`);
  }
  if (!live.degenerate) {
    if (!approxEqual(rep.theta_hat, live.theta_hat, STAT_TOL)) {
      fail("REPORTED_BCA_MISMATCH", `reported paired_analysis.${label}.theta_hat=${rep.theta_hat} disagrees with recomputed ${live.theta_hat}`);
    }
    if (!approxEqual(rep.bca_ucb95, live.bca_ucb95, STAT_TOL)) {
      fail("REPORTED_BCA_MISMATCH", `reported paired_analysis.${label}.bca_ucb95=${rep.bca_ucb95} disagrees with recomputed ${live.bca_ucb95}`);
    }
    if (rep.z0 !== undefined && !approxEqual(rep.z0, live.z0, STAT_TOL)) {
      fail("REPORTED_BCA_MISMATCH", `reported paired_analysis.${label}.z0=${rep.z0} disagrees with recomputed ${live.z0}`);
    }
    if (rep.a_hat !== undefined && !approxEqual(rep.a_hat, live.a_hat, STAT_TOL)) {
      fail("REPORTED_BCA_MISMATCH", `reported paired_analysis.${label}.a_hat=${rep.a_hat} disagrees with recomputed ${live.a_hat}`);
    }
    if (rep.adjusted_quantile !== undefined && !approxEqual(rep.adjusted_quantile, live.adjusted_quantile, STAT_TOL)) {
      fail("REPORTED_BCA_MISMATCH", `reported paired_analysis.${label}.adjusted_quantile=${rep.adjusted_quantile} disagrees with recomputed ${live.adjusted_quantile}`);
    }
  }
}

if (!rawPairs) {
  if (allowUnpaired) {
    pairedStats.statistical_mode = "point_check_only_not_paired_bca";
    pairedStats.sfc013_full_paired_admitted = false;
  } else {
    fail("RAW_PAIRS_MISSING", `raw_pairs array missing; >= ${MIN_PAIRS} digest-pinned interleaved AB/BA pairs required for SFC-013 admission`);
  }
} else {
  const bMed = [];
  const cMed = [];
  const bP95 = [];
  const cP95 = [];
  let badPairMsg = null;

  for (let i = 0; i < rawPairs.length; i++) {
    const p = rawPairs[i];
    if (!p || typeof p !== "object" || Array.isArray(p)) {
      badPairMsg = `raw_pairs[${i}] is not an object`;
      break;
    }
    if (!Number.isSafeInteger(p.pair_index) || p.pair_index !== i) {
      badPairMsg = `raw_pairs[${i}].pair_index=${p.pair_index} (expected ${i})`;
      break;
    }
    if (p.order !== "AB" && p.order !== "BA") {
      badPairMsg = `raw_pairs[${i}].order='${p.order}' (expected 'AB' or 'BA')`;
      break;
    }
    const bm = p.baseline_median_us;
    const cm = p.candidate_median_us;
    const bp = p.baseline_p95_us;
    const cp = p.candidate_p95_us;
    if (
      typeof bm !== "number" || typeof cm !== "number" ||
      typeof bp !== "number" || typeof cp !== "number" ||
      !(bm > 0 && cm > 0 && bp > 0 && cp > 0 && Number.isFinite(bm) && Number.isFinite(cm) && Number.isFinite(bp) && Number.isFinite(cp))
    ) {
      badPairMsg = `raw_pairs[${i}] contains non-positive or non-finite timing values`;
      break;
    }
    bMed.push(bm);
    cMed.push(cm);
    bP95.push(bp);
    cP95.push(cp);
  }

  if (badPairMsg) {
    fail("INVALID_PAIRED_SAMPLE", badPairMsg);
  } else {
    canonicalPairs = rawPairs.map(canonicalizePair);
    computedRawPairsSha256 = computeRawPairsSha256(canonicalPairs);
    pairedStats.raw_pairs_sha256 = computedRawPairsSha256;

    if (!isHex64(cand.raw_pairs_sha256)) {
      fail("RAW_PAIRS_DIGEST_MISMATCH", `raw_pairs_sha256 missing or malformed (got '${cand.raw_pairs_sha256}')`);
    } else if (cand.raw_pairs_sha256 !== computedRawPairsSha256) {
      fail(
        "RAW_PAIRS_DIGEST_MISMATCH",
        `raw_pairs_sha256 mismatch: reported=${cand.raw_pairs_sha256} recomputed=${computedRawPairsSha256}`
      );
    }

    if (
      cand.paired_analysis &&
      typeof cand.paired_analysis === "object" &&
      cand.paired_analysis.raw_pairs_sha256 !== undefined &&
      cand.paired_analysis.raw_pairs_sha256 !== computedRawPairsSha256
    ) {
      fail(
        "RAW_PAIRS_DIGEST_MISMATCH",
        `paired_analysis.raw_pairs_sha256 mismatch: reported=${cand.paired_analysis.raw_pairs_sha256} recomputed=${computedRawPairsSha256}`
      );
    }

    if (rawPairs.length < MIN_PAIRS) {
      fail("INSUFFICIENT_PAIRED_SAMPLES", `retained_pairs=${rawPairs.length} < required floor ${MIN_PAIRS}`);
    } else {
      const liveCandMed = median(cMed);
      const liveCandP95 = median(cP95);
      if (Number.isFinite(candMedian) && !approxEqual(candMedian, liveCandMed, SUMMARY_TOL)) {
        fail(
          "REPORTED_SUMMARY_MISMATCH",
          `reported candidate median_us=${candMedian} disagrees with median(raw_pairs.candidate_median_us)=${liveCandMed}`
        );
      }
      if (Number.isFinite(candP95) && !approxEqual(candP95, liveCandP95, SUMMARY_TOL)) {
        fail(
          "REPORTED_SUMMARY_MISMATCH",
          `reported candidate p95_us=${candP95} disagrees with median(raw_pairs.candidate_p95_us)=${liveCandP95}`
        );
      }

      const medBca = pairedBcaUpper95(bMed, cMed, MEDIAN_BCA_SEED);
      const p95Bca = pairedBcaUpper95(bP95, cP95, P95_BCA_SEED);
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

      const repPA = cand.paired_analysis;
      if (repPA && typeof repPA === "object") {
        if (repPA.retained_pairs !== undefined && repPA.retained_pairs !== rawPairs.length) {
          fail("REPORTED_BCA_MISMATCH", `reported paired_analysis.retained_pairs=${repPA.retained_pairs} != ${rawPairs.length}`);
        }
        if (repPA.bootstrap_resamples !== undefined && repPA.bootstrap_resamples !== BOOTSTRAP_RESAMPLES) {
          fail("REPORTED_BCA_MISMATCH", `reported paired_analysis.bootstrap_resamples=${repPA.bootstrap_resamples} != ${BOOTSTRAP_RESAMPLES}`);
        }
        verifyReportedMetric("median", repPA.median, medBca);
        verifyReportedMetric("p95", repPA.p95, p95Bca);
      } else if (cand.schema === "silverfire.jasmin.sfc013.full_wire_p256.v040" || cand.admitted === true) {
        fail("REPORTED_BCA_MISMATCH", "emitted SFC-013 receipt is missing paired_analysis statistics");
      }
    }
  }
}

const passed = failures.length === 0;
const isDegenerateOnly =
  failures.length > 0 &&
  failures.every((f) => f.startsWith("DEGENERATE_BOOTSTRAP_INTERVAL:"));
const admitted = passed && pairedStats.statistical_mode === "paired_bca_95_one_sided";
const admissionStatus = passed
  ? (admitted ? "admitted" : "point_check_pass_paired_owed")
  : (isDegenerateOnly ? "owed" : "rejected");

pairedStats.sfc013_full_paired_admitted = admitted;

const asmMatchOut = normalizedProv
  ? normalizedProv.baseline_vs_candidate_asm_sha256_equal
  : Boolean(cand.assembly_bytes_match);

const report = {
  schema: "silverfire.jasmin.sfc013.full_wire_p256.v040",
  requirement: "SFC-013",
  owner_decision: "OWNER-DECISIONS.md #10",
  evidence_ceiling: "L0",
  promotes_to_ct: false,
  verdict: passed ? "PASS" : "FAIL",
  admitted,
  admission_status: admissionStatus,
  measured_at_utc: new Date().toISOString(),
  host_arch: cand.host_arch || null,
  observed_host: cand.observed_host || null,
  observed_cpu: cand.observed_cpu || null,
  reference_host_match: Boolean(cand.observed_host && cand.observed_host === base.hardware?.host),
  measurement_boundary: cand.measurement_boundary || null,
  assembly_bytes_match: asmMatchOut,
  unconditional_execution: cand.unconditional_execution !== false && cand.assembly_unchanged_skip !== true,
  comparator_provenance: normalizedProv,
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
    status: p256.status ?? null,
    checksum: p256.checksum ?? null,
    median_us: Number.isFinite(candMedian) ? candMedian : null,
    p95_us: Number.isFinite(candP95) ? candP95 : null,
    median_ratio_vs_baseline: medianRatioRef,
    p95_ratio_vs_baseline: p95RatioRef,
    self_check_checksum: selfCheck ?? null,
    wycheproof_p256_valid: wpValid,
    wycheproof_p256_all: wpAll,
  },
  paired_analysis: pairedStats,
  raw_pairs_sha256: computedRawPairsSha256,
  raw_pairs: canonicalPairs,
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
  console.error(`FAIL [SFC-013 full-wire P-256] admitted=${admitted} status=${admissionStatus} failures=${failures.length}`);
  process.exit(1);
}
NODE_EOF
}

run_smoke_remote() {
    require_cmd ssh
    verify_baseline_pin
    resolve_comparator_refs

    local base_med base_p95
    base_med="$(jq -r '.engines.silverfire_native.ops.p256_verify.median_us' "$BASELINE_JSON")"
    base_p95="$(jq -r '.engines.silverfire_native.ops.p256_verify.p95_us' "$BASELINE_JSON")"

    local remote_json
    remote_json="$(ssh -o BatchMode=yes -o ConnectTimeout=10 "$SSH_HOST" '
        set -euo pipefail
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
        git_ver="$(git --version 2>&1 | head -n 1 || true)"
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
            --arg git_version "$git_ver" \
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
                git_version: \$git_version,
                read_only_smoke: true,
                dirty_state_created: false
            }"
    ')"

    local r_arch r_adx r_bmi2 r_jc_sha r_jc_ver r_jc_ocaml r_moon r_node r_clang r_git
    r_arch="$(jq -r '.arch' <<< "$remote_json")"
    r_adx="$(jq -r '.cpu_adx' <<< "$remote_json")"
    r_bmi2="$(jq -r '.cpu_bmi2' <<< "$remote_json")"
    r_jc_sha="$(jq -r '.jasminc_sha256' <<< "$remote_json")"
    r_jc_ver="$(jq -r '.jasminc_version' <<< "$remote_json")"
    r_jc_ocaml="$(jq -r '.jasminc_ocaml_version' <<< "$remote_json")"
    r_moon="$(jq -r '.moon_version' <<< "$remote_json")"
    r_node="$(jq -r '.node_version' <<< "$remote_json")"
    r_clang="$(jq -r '.clang_version' <<< "$remote_json")"
    r_git="$(jq -r '.git_version' <<< "$remote_json")"

    local ok=1
    [ "$r_arch" = "x86_64" ] || { echo "FAIL [HUGINN_SMOKE_ARCH]: got=${r_arch} want=x86_64" >&2; ok=0; }
    [ "$r_adx" = "true" ] && [ "$r_bmi2" = "true" ] || { echo "FAIL [HUGINN_SMOKE_CPU_FLAGS]: adx=${r_adx} bmi2=${r_bmi2}" >&2; ok=0; }
    [ "$r_jc_sha" = "$EXPECTED_HUGINN_JASMINC_SHA256" ] || { echo "FAIL [HUGINN_SMOKE_JASMINC_SHA]: got=${r_jc_sha} want=${EXPECTED_HUGINN_JASMINC_SHA256}" >&2; ok=0; }
    [[ "$r_jc_ver" == *"Jasmin Compiler 2026.09.0"* ]] || { echo "FAIL [HUGINN_SMOKE_JASMINC_VER]: got=${r_jc_ver}" >&2; ok=0; }
    [ "$r_jc_ocaml" = "5.3.0" ] || { echo "FAIL [HUGINN_SMOKE_OCAML_VER]: got=${r_jc_ocaml} want=5.3.0" >&2; ok=0; }
    [ -n "$r_moon" ] && [ -n "$r_node" ] && [ -n "$r_clang" ] && [ -n "$r_git" ] || { echo "FAIL [HUGINN_SMOKE_TOOLS]: missing moon/node/clang/git" >&2; ok=0; }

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
            --arg baseline_ref "$FROZEN_REF" \
            --arg baseline_commit "$BASELINE_COMMIT" \
            --arg baseline_tree_sha "$BASELINE_TREE_SHA" \
            --arg candidate_ref "$CANDIDATE_REF_RESOLVED" \
            --arg candidate_commit "$CANDIDATE_COMMIT" \
            --arg candidate_tree_sha "$CANDIDATE_TREE_SHA" \
            --argjson remote "$remote_json" \
            '{
                schema: $schema,
                requirement: $requirement,
                verdict: $verdict,
                measured_at_utc: $measured_at_utc,
                comparator_refs: {
                    baseline_ref: $baseline_ref,
                    baseline_commit: $baseline_commit,
                    baseline_tree_sha: $baseline_tree_sha,
                    candidate_ref: $candidate_ref,
                    candidate_commit: $candidate_commit,
                    candidate_tree_sha: $candidate_tree_sha,
                    distinct_commits: ($baseline_commit != $candidate_commit)
                },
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
    echo "PASS [SFC-013 remote read-only smoke] arch=${r_arch} adx/bmi2=true jasminc=2026.09.0 (OCaml ${r_jc_ocaml}, sha256=${r_jc_sha:0:12}...) baseline=${base_med}us/${base_p95}us comparator=${FROZEN_REF}(${BASELINE_COMMIT:0:12})..${CANDIDATE_REF_RESOLVED}(${CANDIDATE_COMMIT:0:12}) dirty_state=false"
}

run_local_full_wire() {
    local cur_arch
    cur_arch="$(uname -m)"
    if [ "$cur_arch" != "x86_64" ]; then
        echo "FAIL [WRONG_HOST_ARCH]: --mode local requires x86_64, got '${cur_arch}'" >&2
        exit 1
    fi
    verify_baseline_pin
    require_cmd moon
    resolve_comparator_refs

    if ! [[ "$PAIRS" =~ ^[0-9]+$ ]] || [ "$PAIRS" -lt 1 ]; then
        echo "FAIL [INVALID_PAIRS]: --pairs must be a positive integer (got '${PAIRS}')" >&2
        exit 2
    fi

    local stage
    stage="$(mktemp -d "${TMPDIR:-/tmp}/selune-sfc013-local.XXXXXX")"
    ACTIVE_STAGE_DIR="$stage"

    local cand_src="${stage}/cand_src"
    local cand_build="${stage}/cand_build"
    local frozen_src="${stage}/frozen_src"
    local frozen_build="${stage}/frozen_build"
    mkdir -p "$cand_src" "$cand_build" "$frozen_src" "$frozen_build"

    echo "[SFC-013 1/3] Building candidate (${CANDIDATE_REF_RESOLVED} @ ${CANDIDATE_COMMIT:0:12}) native_runner (full_wire_moonbit_ffi_verify)..." >&2
    git -C "$REPO_ROOT" archive "$CANDIDATE_COMMIT" | tar -x -C "$cand_src"
    (
        cd "${cand_src}/examples/oracles/ecdsa/bench/mbt"
        moon build --release --target native --deny-warn --target-dir "$cand_build" native_runner >&2
    )
    local cand_exe="${cand_build}/native/release/build/hoskinson/ecdsa_bench/native_runner/native_runner.exe"
    test -x "$cand_exe" || { echo "FAIL: missing built candidate native_runner.exe" >&2; exit 1; }
    local cand_exe_sha cand_exe_bytes
    cand_exe_sha="$(sha256sum "$cand_exe" | awk '{print $1}')"
    cand_exe_bytes="$(wc -c < "$cand_exe" | tr -d ' ')"

    echo "[SFC-013 2/3] Building independent pinned baseline (${FROZEN_REF} @ ${BASELINE_COMMIT:0:12}) native_runner..." >&2
    git -C "$REPO_ROOT" archive "$BASELINE_COMMIT" | tar -x -C "$frozen_src"
    (
        cd "${frozen_src}/examples/oracles/ecdsa/bench/mbt"
        moon build --release --target native --deny-warn --target-dir "$frozen_build" native_runner >&2
    )
    local frozen_exe="${frozen_build}/native/release/build/hoskinson/ecdsa_bench/native_runner/native_runner.exe"
    test -x "$frozen_exe" || { echo "FAIL: missing built frozen baseline native_runner.exe" >&2; exit 1; }
    local frozen_exe_sha frozen_exe_bytes
    frozen_exe_sha="$(sha256sum "$frozen_exe" | awk '{print $1}')"
    frozen_exe_bytes="$(wc -c < "$frozen_exe" | tr -d ' ')"

    local base_asm_path="${frozen_src}/libs/crypto_jasmin/gen/x86_64/p256_point_pub.s"
    local cand_asm_path="${cand_src}/libs/crypto_jasmin/gen/x86_64/p256_point_pub.s"
    local base_asm_sha="" cand_asm_sha="" asm_match="false"
    if [ -f "$base_asm_path" ]; then
        base_asm_sha="$(sha256sum "$base_asm_path" | awk '{print $1}')"
    fi
    if [ -f "$cand_asm_path" ]; then
        cand_asm_sha="$(sha256sum "$cand_asm_path" | awk '{print $1}')"
    fi
    if [ -n "$base_asm_sha" ] && [ "$base_asm_sha" = "$cand_asm_sha" ]; then
        asm_match="true"
    fi

    echo "[SFC-013 3/3] Running ${PAIRS} randomized interleaved AB/BA full-wire P-256 pairs (unconditional, asm_match=${asm_match})..." >&2
    local cand_json="${stage}/candidate_paired.json"
    node - \
        "$cand_exe" \
        "$frozen_exe" \
        "$PAIRS" \
        "$asm_match" \
        "$cand_json" \
        "$FROZEN_REF" \
        "$BASELINE_COMMIT" \
        "$BASELINE_TREE_SHA" \
        "$frozen_exe_sha" \
        "$frozen_exe_bytes" \
        "$CANDIDATE_REF_RESOLVED" \
        "$CANDIDATE_COMMIT" \
        "$CANDIDATE_TREE_SHA" \
        "$cand_exe_sha" \
        "$cand_exe_bytes" \
        "$base_asm_sha" \
        "$cand_asm_sha" <<'PAIR_EOF'
"use strict";
const fs = require("fs");
const crypto = require("crypto");
const { execFileSync } = require("child_process");

const [
  candExe,
  frozenExe,
  pairsStr,
  asmMatchStr,
  outJson,
  baselineRef,
  baselineCommit,
  baselineTreeSha,
  baselineExeSha,
  baselineExeBytesStr,
  candidateRef,
  candidateCommit,
  candidateTreeSha,
  candidateExeSha,
  candidateExeBytesStr,
  baseAsmSha,
  candAsmSha,
] = process.argv.slice(2);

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

const rawPairs = [];
let lastCand = null;
const candMeds = [];
const candP95s = [];

function isValidAllPassP256CalChecksum(checksum, itersPerBatch) {
  if (!Number.isSafeInteger(checksum) || checksum <= 0) return false;
  if (!Number.isSafeInteger(itersPerBatch) || itersPerBatch < 40 || itersPerBatch > 500000) return false;
  const seen = new Set();
  const stack = [[40, 20, 1]];
  while (stack.length > 0) {
    const [cur, accBeforeFinal, step] = stack.pop();
    if (cur === itersPerBatch && accBeforeFinal === checksum) return true;
    if (step >= 10 || cur >= itersPerBatch) continue;
    const nextAcc = accBeforeFinal ^ cur;
    for (let s = 2; s <= 8; s++) {
      const nxt = Math.min(500000, cur * s);
      if (nxt <= cur || nxt > itersPerBatch) continue;
      const key = `${nxt}:${nextAcc}:${step + 1}`;
      if (!seen.has(key)) {
        seen.add(key);
        stack.push([nxt, nextAcc, step + 1]);
      }
    }
  }
  return false;
}

function validateRunnerOut(out, label, pairIdx) {
  const p = out?.ops?.p256_verify;
  const wpV = out?.corpora?.wycheproof_p256_valid;
  const wpA = out?.corpora?.wycheproof_p256_all;
  if (
    out.self_check_checksum !== 1305428567 ||
    p?.status !== "ok" ||
    !isValidAllPassP256CalChecksum(p?.checksum, p?.iters_per_batch) ||
    wpV?.strict_matched !== 174 ||
    wpA?.strict_matched !== 484
  ) {
    throw new Error(
      `${label} pair ${pairIdx} failed self-check/differential validation (self_check=${out.self_check_checksum}, status=${p?.status}, checksum=${p?.checksum}, iters=${p?.iters_per_batch}, wpV=${wpV?.strict_matched}, wpA=${wpA?.strict_matched})`
    );
  }
}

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
  validateRunnerOut(fOut, "baseline", i);
  validateRunnerOut(cOut, "candidate", i);
  const bm = Number(fOut.ops.p256_verify.median_us);
  const bp = Number(fOut.ops.p256_verify.p95_us);
  const cm = Number(cOut.ops.p256_verify.median_us);
  const cp = Number(cOut.ops.p256_verify.p95_us);
  candMeds.push(cm);
  candP95s.push(cp);
  rawPairs.push({
    pair_index: i,
    order,
    baseline_median_us: bm,
    candidate_median_us: cm,
    baseline_p95_us: bp,
    candidate_p95_us: cp,
  });
}

function median(arr) {
  const s = arr.slice().sort((a, b) => a - b);
  const m = s.length >> 1;
  return s.length % 2 === 1 ? s[m] : 0.5 * (s[m - 1] + s[m]);
}

const rawPairsSha256 = crypto
  .createHash("sha256")
  .update(JSON.stringify(rawPairs), "utf8")
  .digest("hex");

const comparatorProvenance = {
  baseline_ref: baselineRef,
  baseline_commit: baselineCommit,
  baseline_tree_sha: baselineTreeSha,
  baseline_exe_sha256: baselineExeSha,
  baseline_exe_bytes: Number(baselineExeBytesStr),
  candidate_ref: candidateRef,
  candidate_commit: candidateCommit,
  candidate_tree_sha: candidateTreeSha,
  candidate_exe_sha256: candidateExeSha,
  candidate_exe_bytes: Number(candidateExeBytesStr),
  distinct_commits: baselineCommit !== candidateCommit,
  baseline_vs_candidate_asm_sha256_equal: asmMatch,
};
if (baseAsmSha) comparatorProvenance.baseline_asm_sha256 = baseAsmSha;
if (candAsmSha) comparatorProvenance.candidate_asm_sha256 = candAsmSha;

const payload = {
  observed_host: require("node:os").hostname(),
  observed_cpu: require("node:os").cpus()[0]?.model ?? null,
  host_arch: "x86_64",
  measurement_boundary: "full_wire_moonbit_ffi_verify",
  unconditional_execution: true,
  assembly_unchanged_skip: false,
  assembly_bytes_match: asmMatch,
  comparator_provenance: comparatorProvenance,
  self_check_checksum: lastCand.self_check_checksum,
  p256_verify: {
    ...lastCand.ops.p256_verify,
    median_us: median(candMeds),
    p95_us: median(candP95s),
  },
  corpora: lastCand.corpora,
  raw_pairs_sha256: rawPairsSha256,
  raw_pairs: rawPairs,
};

fs.writeFileSync(outJson, JSON.stringify(payload, null, 2) + "\n");
PAIR_EOF

    evaluate_sfc013 "$cand_json" "$BASELINE_JSON" "$RECEIPT_OUT" "$ALLOW_UNPAIRED"
}

run_ssh_full_wire() {
    require_cmd ssh
    verify_baseline_pin
    resolve_comparator_refs

    if ! [[ "$PAIRS" =~ ^[0-9]+$ ]] || [ "$PAIRS" -lt 1 ]; then
        echo "FAIL [INVALID_PAIRS]: --pairs must be a positive integer (got '${PAIRS}')" >&2
        exit 2
    fi

    local bundle_refs=("HEAD")
    if [ -n "$FROZEN_FULL_REF" ] && [ "$FROZEN_FULL_REF" != "HEAD" ]; then
        bundle_refs+=("$FROZEN_FULL_REF")
    elif ! git -C "$REPO_ROOT" merge-base --is-ancestor "$BASELINE_COMMIT" HEAD 2>/dev/null; then
        echo "FAIL [FROZEN_REF_UNBUNDLEABLE]: baseline ref '${FROZEN_REF}' (${BASELINE_COMMIT}) is neither a named ref nor an ancestor of HEAD; pass a tag or branch ref" >&2
        exit 1
    fi

    local run_id
    run_id="sfc013-$(date -u +%Y%m%dT%H%M%SZ)-$$"
    local remote_stage="selune-${run_id}"
    local remote_out bundle_file recheck_out
    remote_out="$(mktemp "${TMPDIR:-/tmp}/selune-sfc013-remote.XXXXXX.json")"
    bundle_file="$(mktemp "${TMPDIR:-/tmp}/selune-sfc013-bundle.XXXXXX.bundle")"
    recheck_out="$(mktemp "${TMPDIR:-/tmp}/selune-sfc013-recheck.XXXXXX.json")"
    ACTIVE_TEMP_FILE="$remote_out"
    ACTIVE_BUNDLE_FILE="$bundle_file"
    ACTIVE_RECHECK_FILE="$recheck_out"

    echo "[SFC-013 ssh] Bundling distinct commits baseline=${FROZEN_REF}(${BASELINE_COMMIT:0:12}) + candidate=${CANDIDATE_REF_RESOLVED}(${CANDIDATE_COMMIT:0:12})..." >&2
    GIT_NO_LAZY_FETCH=1 git -C "$REPO_ROOT" bundle create -q "$bundle_file" "${bundle_refs[@]}"

    # Stream real git bundle containing BOTH commits to an isolated ephemeral dir on huginn; clean up on EXIT
    ssh -o BatchMode=yes -o ConnectTimeout=15 "$SSH_HOST" \
        "bash -c '
            set -euo pipefail
            stage=\"\$(mktemp -d \"\${TMPDIR:-/tmp}/\$1.XXXXXXXX\")\"
            pairs=\"\$2\"
            frozen_ref=\"\$3\"
            cand_ref=\"\$4\"
            want_base=\"\$5\"
            want_cand=\"\$6\"
            frozen_full_ref=\"\$7\"
            cleanup_remote() { rm -rf \"\${stage:?}\"; }
            trap cleanup_remote EXIT
            cat > \"\$stage/repo.bundle\"
            export GIT_NO_LAZY_FETCH=1
            git -c advice.detachedHead=false clone -q \"\$stage/repo.bundle\" \"\$stage/repo\"
            if [ -n \"\$frozen_full_ref\" ] && [ \"\$frozen_full_ref\" != \"HEAD\" ]; then
                git -C \"\$stage/repo\" fetch -q \"\$stage/repo.bundle\" \"+\${frozen_full_ref}:\${frozen_full_ref}\"
            fi
            rm -f \"\${stage:?}/repo.bundle\"
            remote_cand=\"\$(git -C \"\$stage/repo\" rev-parse --verify \"HEAD^{commit}\")\"
            remote_base=\"\$(git -C \"\$stage/repo\" rev-parse --verify \"\${frozen_ref}^{commit}\")\"
            [ \"\$remote_cand\" = \"\$want_cand\" ] || { echo \"FAIL [REMOTE_CANDIDATE_COMMIT_MISMATCH]: got=\${remote_cand} want=\${want_cand}\" >&2; exit 1; }
            [ \"\$remote_base\" = \"\$want_base\" ] || { echo \"FAIL [REMOTE_BASELINE_COMMIT_MISMATCH]: got=\${remote_base} want=\${want_base}\" >&2; exit 1; }
            [ \"\$remote_base\" != \"\$remote_cand\" ] || { echo \"FAIL [SELF_COMPARISON_FORBIDDEN]: remote baseline equals candidate (\${remote_cand})\" >&2; exit 1; }
            bash \"\$stage/repo/tools/jasmin/run_huginn_full_wire_p256.sh\" \
                --mode local \
                --pairs \"\$pairs\" \
                --frozen-ref \"\$frozen_ref\" \
                --candidate-ref \"\$cand_ref\" \
                --receipt-out \"\$stage/sfc013-receipt.json\" >&2
            cat \"\$stage/sfc013-receipt.json\"
        ' _ '${remote_stage}' '${PAIRS}' '${FROZEN_REF}' '${CANDIDATE_REF_RESOLVED}' '${BASELINE_COMMIT}' '${CANDIDATE_COMMIT}' '${FROZEN_FULL_REF}'" \
        < "$bundle_file" > "$remote_out"

    rm -f "${bundle_file:?}"
    ACTIVE_BUNDLE_FILE=""

    # Independently re-verify the remote receipt locally (provenance, raw_pairs digest, BCa recomputation)
    evaluate_sfc013 "$remote_out" "$BASELINE_JSON" "$recheck_out" "$ALLOW_UNPAIRED" >/dev/null

    local got_base got_cand verdict admitted_flag
    got_base="$(jq -r '.comparator_provenance.baseline_commit // ""' "$remote_out")"
    got_cand="$(jq -r '.comparator_provenance.candidate_commit // ""' "$remote_out")"
    verdict="$(jq -r '.verdict // "FAIL"' "$remote_out")"
    admitted_flag="$(jq -r '.admitted // false' "$remote_out")"
    if [ "$got_base" != "$BASELINE_COMMIT" ] || [ "$got_cand" != "$CANDIDATE_COMMIT" ]; then
        echo "FAIL [REMOTE_RECEIPT_COMMIT_MISMATCH]: got=${got_base}..${got_cand} want=${BASELINE_COMMIT}..${CANDIDATE_COMMIT}" >&2
        exit 1
    fi
    if [ "$verdict" != "PASS" ] || [ "$admitted_flag" != "true" ]; then
        echo "FAIL [SFC-013 remote run]: verdict=${verdict} admitted=${admitted_flag}" >&2
        exit 1
    fi

    if [ -n "$RECEIPT_OUT" ]; then
        mkdir -p "$(dirname "$RECEIPT_OUT")"
        cp "$remote_out" "$RECEIPT_OUT"
    fi
    echo "PASS [SFC-013 remote full-wire run] pairs=${PAIRS} baseline=${FROZEN_REF}(${BASELINE_COMMIT:0:12}) candidate=${CANDIDATE_REF_RESOLVED}(${CANDIDATE_COMMIT:0:12}) dirty_state=false"
}

run_neg_controls() {
    verify_baseline_pin

    local stage
    stage="$(mktemp -d "${TMPDIR:-/tmp}/selune-sfc013-neg.XXXXXX")"
    ACTIVE_STAGE_DIR="$stage"

    # Generate 1 passing paired fixture + 16 distinct pre-receipt negative controls (zero Python)
    node - "$stage" <<'FIX_EOF'
"use strict";
const fs = require("fs");
const path = require("path");
const crypto = require("crypto");

const dir = process.argv[2];

function median(arr) {
  const s = arr.slice().sort((a, b) => a - b);
  const m = s.length >> 1;
  return s.length % 2 === 1 ? s[m] : 0.5 * (s[m - 1] + s[m]);
}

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
      baseline_median_us: baseM,
      candidate_median_us: baseM * (scaleMed + jitter),
      baseline_p95_us: baseP,
      candidate_p95_us: baseP * (scaleP95 + jitter),
    });
  }
  return out;
}

function sha256Pairs(pairs) {
  return crypto.createHash("sha256").update(JSON.stringify(pairs), "utf8").digest("hex");
}

function goodProvenance(overrides = {}) {
  return {
    baseline_ref: "v0.3.2",
    baseline_commit: "63d723664c4a32f5f8cb33bbe24c701116adf796",
    baseline_tree_sha: "b48c0aa067eeff99f502d4da52e5b9efd0afade7",
    baseline_exe_sha256: "1111111111111111111111111111111111111111111111111111111111111111",
    baseline_exe_bytes: 2260576,
    candidate_ref: "v0.4.0-candidate",
    candidate_commit: "e50f46804b75c1c771df4cdac26b517acd87081d",
    candidate_tree_sha: "69773f5d84200416301347f98abddd8d7e796bdd",
    candidate_exe_sha256: "2222222222222222222222222222222222222222222222222222222222222222",
    candidate_exe_bytes: 2274112,
    distinct_commits: true,
    baseline_vs_candidate_asm_sha256_equal: true,
    ...overrides,
  };
}

function baseGood(overrides = {}) {
  const pairs = Object.prototype.hasOwnProperty.call(overrides, "raw_pairs")
    ? overrides.raw_pairs
    : makePairs(100, 1.002, 1.003, 0.004, false);
  const autoMed = Array.isArray(pairs) && pairs.length > 0 ? median(pairs.map((p) => p.candidate_median_us)) : 29.15;
  const autoP95 = Array.isArray(pairs) && pairs.length > 0 ? median(pairs.map((p) => p.candidate_p95_us)) : 29.60;
  const digest = Array.isArray(pairs) ? sha256Pairs(pairs) : null;
  const obj = {
    host_arch: "x86_64",
    measurement_boundary: "full_wire_moonbit_ffi_verify",
    unconditional_execution: true,
    assembly_unchanged_skip: false,
    assembly_bytes_match: true,
    comparator_provenance: goodProvenance(),
    self_check_checksum: 1305428567,
    p256_verify: {
      status: "ok",
      batches: 25,
      iters_per_batch: 240,
      median_us: autoMed,
      p95_us: autoP95,
      checksum: 60,
    },
    corpora: {
      wycheproof_p256_valid: { status: "ok", vectors: 174, strict_matched: 174 },
      wycheproof_p256_all: { status: "ok", vectors: 484, strict_matched: 484 },
    },
    raw_pairs_sha256: digest,
    raw_pairs: pairs,
    ...overrides,
  };
  return obj;
}

function writeFix(name, obj) {
  fs.writeFileSync(path.join(dir, `${name}.json`), JSON.stringify(obj, null, 2) + "\n");
}

// Positive control: matched full-wire + distinct v0.3.2 vs candidate provenance + 100 digest-pinned pairs
writeFix("pc_passing_full_wire", baseGood());

// NC-1: Preparsed C limbs (25.76 us) substituted even when assembly bytes match
writeFix("nc1_preparsed_25_76", baseGood({
  measurement_boundary: "c_preparsed_limbs_only",
  assembly_bytes_match: true,
  raw_pairs: makePairs(100, 0.885, 0.878, 0.004, false),
}));

// NC-2: Full-wire median regression > 2% with matching asm
writeFix("nc2_median_regression", baseGood({
  assembly_bytes_match: true,
  raw_pairs: makePairs(100, 1.026, 1.014, 0.004, false),
}));

// NC-3: Full-wire p95 regression > 2% while median passes
writeFix("nc3_p95_regression", baseGood({
  assembly_bytes_match: true,
  raw_pairs: makePairs(100, 1.001, 1.026, 0.004, false),
}));

// NC-4: Point ratio passes (<= 1.02) but high variance pushes 95% BCa UCB > 1.02
writeFix("nc4_bca_ucb_exceeds_margin", baseGood({
  raw_pairs: makePairs(100, 1.018, 1.018, 0.30, false),
}));

// NC-5: Under-sampled pairs (< 100 floor)
writeFix("nc5_undersampled_pairs", baseGood({
  raw_pairs: makePairs(50, 1.001, 1.001, 0.004, false),
}));

// NC-6: Degenerate zero-variance pairs -> handled as OWED (fail-closed)
writeFix("nc6_degenerate_interval", baseGood({
  raw_pairs: makePairs(100, 1.000, 1.000, 0.0, true),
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

// NC-10: Self-comparison (baseline_commit == candidate_commit, even if distinct_commits is forged true)
writeFix("nc10_self_comparison_same_commit", baseGood({
  comparator_provenance: goodProvenance({
    baseline_ref: "HEAD",
    baseline_commit: "e50f46804b75c1c771df4cdac26b517acd87081d",
    candidate_commit: "e50f46804b75c1c771df4cdac26b517acd87081d",
    distinct_commits: true,
  }),
}));

// NC-11: Missing comparator_provenance
const nc11 = baseGood();
delete nc11.comparator_provenance;
writeFix("nc11_missing_comparator_provenance", nc11);

// NC-12: Missing baseline_exe_sha256 in comparator_provenance
const nc12Prov = goodProvenance();
delete nc12Prov.baseline_exe_sha256;
writeFix("nc12_missing_baseline_exe_sha256", baseGood({
  comparator_provenance: nc12Prov,
}));

// NC-13: Missing candidate_exe_sha256 in comparator_provenance
const nc13Prov = goodProvenance();
delete nc13Prov.candidate_exe_sha256;
writeFix("nc13_missing_candidate_exe_sha256", baseGood({
  comparator_provenance: nc13Prov,
}));

// NC-14: Missing raw_pairs array
const nc14 = baseGood();
delete nc14.raw_pairs;
writeFix("nc14_missing_raw_pairs", nc14);

// NC-15: Tampered raw_pairs with stale raw_pairs_sha256 digest
const nc15 = baseGood();
nc15.raw_pairs[0].candidate_median_us += 0.001;
writeFix("nc15_tampered_raw_pairs_digest", nc15);

// NC-16: Missing raw_pairs_sha256 digest
const nc16 = baseGood();
delete nc16.raw_pairs_sha256;
writeFix("nc16_missing_raw_pairs_sha256", nc16);

// PC-3: Valid 3-step calibration XOR checksum (40 -> 200 -> 400 => 20 ^ 40 ^ 200 = 244)
const pc3 = baseGood();
pc3.p256_verify.iters_per_batch = 400;
pc3.p256_verify.checksum = 244;
writeFix("pc3_three_step_cal_xor", pc3);

// NC-19 (R2-3): Mismatched candidate_tree_sha (set to baseline_tree_sha) MUST fail standalone --mode evaluate!
writeFix("nc19_mismatched_candidate_tree", baseGood({
  comparator_provenance: goodProvenance({
    candidate_tree_sha: "b48c0aa067eeff99f502d4da52e5b9efd0afade7",
  }),
}));

// NC-20 (R2-3): Unregistered baseline commit (valid git commit != v0.3.2) MUST fail standalone --mode evaluate!
writeFix("nc20_unregistered_baseline_commit", baseGood({
  comparator_provenance: goodProvenance({
    baseline_ref: "e50f468",
    baseline_commit: "e50f46804b75c1c771df4cdac26b517acd87081d",
    baseline_tree_sha: "69773f5d84200416301347f98abddd8d7e796bdd",
    candidate_commit: "097e17d08d6384f2210c8627cfa5e700134e1db4",
    candidate_tree_sha: "6d1138c7d472dae5bb1c4c7440f06bfc8f073c4b",
  }),
}));

// NC-21 (calibration negative control): unreachable failed verification checksum (59 for iters=240) MUST fail!
const nc21 = baseGood();
nc21.p256_verify.iters_per_batch = 240;
nc21.p256_verify.checksum = 59;
writeFix("nc21_failed_calibration_checksum", nc21);
FIX_EOF

    # Verify positive control PC-1 PASSES and emits complete provenance + raw_pairs + digest
    local pc_out="${stage}/pc_verdict.json"
    if ! evaluate_sfc013 "${stage}/pc_passing_full_wire.json" "$BASELINE_JSON" "$pc_out" 0 >/dev/null 2>&1; then
        echo "FAIL [SFC-013 positive control]: expected passing full-wire paired fixture to PASS" >&2
        cat "$pc_out" >&2 || true
        exit 1
    fi
    jq -e '
        .verdict == "PASS" and
        .admitted == true and
        .admission_status == "admitted" and
        .paired_analysis.sfc013_full_paired_admitted == true and
        .comparator_provenance.distinct_commits == true and
        (.comparator_provenance.baseline_commit != .comparator_provenance.candidate_commit) and
        (.raw_pairs | length == 100) and
        (.raw_pairs_sha256 | test("^[0-9a-f]{64}$")) and
        (.paired_analysis.raw_pairs_sha256 == .raw_pairs_sha256)
    ' "$pc_out" >/dev/null || {
        echo "FAIL [SFC-013 positive control]: unexpected receipt fields in ${pc_out}" >&2
        cat "$pc_out" >&2
        exit 1
    }
    echo "PASS [SFC-013 positive control 1/3] matched full-wire distinct-commit 100-pair BCa 2% margin admitted"

    # Verify positive control PC-2: idempotent re-evaluation of the emitted receipt PASSES
    local pc_recheck="${stage}/pc_recheck.json"
    if ! evaluate_sfc013 "$pc_out" "$BASELINE_JSON" "$pc_recheck" 0 >/dev/null 2>&1; then
        echo "FAIL [SFC-013 positive control round-trip]: re-evaluating emitted receipt failed!" >&2
        cat "$pc_recheck" >&2 || true
        exit 1
    fi
    jq -e '
        .verdict == "PASS" and
        .admitted == true and
        .admission_status == "admitted" and
        .paired_analysis.sfc013_full_paired_admitted == true
    ' "$pc_recheck" >/dev/null || {
        echo "FAIL [SFC-013 positive control round-trip]: unexpected re-evaluated receipt fields" >&2
        cat "$pc_recheck" >&2
        exit 1
    }
    echo "PASS [SFC-013 positive control 2/3] emitted receipt independently re-verified via --mode evaluate"

    # Verify positive control PC-3: valid 3-step turbo calibration XOR checksum (iters=400, checksum=244) PASSES
    local pc3_out="${stage}/pc3_verdict.json"
    if ! evaluate_sfc013 "${stage}/pc3_three_step_cal_xor.json" "$BASELINE_JSON" "$pc3_out" 0 >/dev/null 2>&1; then
        echo "FAIL [SFC-013 positive control 3/3]: expected valid 3-step calibration XOR fixture to PASS" >&2
        cat "$pc3_out" >&2 || true
        exit 1
    fi
    echo "PASS [SFC-013 positive control 3/3] valid 3-step turbo calibration XOR (iters=400, checksum=244) admitted"

    # Derive NC-17 and NC-18 from the valid emitted receipt: tamper reported median/p95 BCa UCB
    jq '.paired_analysis.median.bca_ucb95 = (.paired_analysis.median.bca_ucb95 + 0.002)' "$pc_out" > "${stage}/nc17_reported_median_bca_mismatch.json"
    jq '.paired_analysis.p95.bca_ucb95 = (.paired_analysis.p95.bca_ucb95 - 0.002)' "$pc_out" > "${stage}/nc18_reported_p95_bca_mismatch.json"

    # Verify all 21 negative controls REJECT with the exact expected failure code and admitted == false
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
        "nc10_self_comparison_same_commit:SELF_COMPARISON_FORBIDDEN:rejected"
        "nc11_missing_comparator_provenance:COMPARATOR_PROVENANCE_INVALID:rejected"
        "nc12_missing_baseline_exe_sha256:COMPARATOR_PROVENANCE_INVALID:rejected"
        "nc13_missing_candidate_exe_sha256:COMPARATOR_PROVENANCE_INVALID:rejected"
        "nc14_missing_raw_pairs:RAW_PAIRS_MISSING:rejected"
        "nc15_tampered_raw_pairs_digest:RAW_PAIRS_DIGEST_MISMATCH:rejected"
        "nc16_missing_raw_pairs_sha256:RAW_PAIRS_DIGEST_MISMATCH:rejected"
        "nc17_reported_median_bca_mismatch:REPORTED_BCA_MISMATCH:rejected"
        "nc18_reported_p95_bca_mismatch:REPORTED_BCA_MISMATCH:rejected"
        "nc19_mismatched_candidate_tree:COMPARATOR_TREE_MISMATCH:rejected"
        "nc20_unregistered_baseline_commit:UNREGISTERED_BASELINE_COMMIT:rejected"
        "nc21_failed_calibration_checksum:DIFFERENTIAL_CORPUS_MISMATCH:rejected"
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
            .admitted == false and
            .admission_status == $st and
            .paired_analysis.sfc013_full_paired_admitted == false and
            (.failures | any(startswith($c + ":")))
        ' "$out_json" >/dev/null; then
            echo "FAIL [SFC-013 neg-control ${name}]: expected code=${want_code} status=${want_status} admitted=false, got:" >&2
            jq '{verdict, admitted, admission_status, failures}' "$out_json" >&2
            exit 1
        fi
        echo "PASS [SFC-013 neg-control rejected] ${name} (${want_code}, admitted=false, status=${want_status})"
    done

    echo "PASS [SFC-013 controls summary] 3/3 positive controls admitted + 21/21 negative controls rejected"
}

case "$MODE" in
    smoke)
        run_smoke_remote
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
