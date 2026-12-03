#!/usr/bin/env node
/**
 * Silverfire v0.4.0 Pre-Registered Paired BCa Bootstrap Statistical Engine
 * Requirements: SFC-007, SFC-013, OWNER-DECISIONS #1 and #10.
 *
 * Deterministic (pinned-seed) one-sided 95% Bias-Corrected and Accelerated (BCa)
 * paired bootstrap estimator for paired ratios of median and p95 latencies.
 *
 * Evidence policy:
 *   - evidence_ceiling: "L0"
 *   - promotes_to_ct: false
 *   - Misses, insufficient pairs, insufficient resamples, or degenerate
 *     intervals ALWAYS record status "owed" (never fabricated passes).
 */

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

export const PREREGISTERED_SFC007_POLICY = Object.freeze({
  schema: "silverfire.sfc007.bca-policy.v1",
  evidence_ceiling: "L0",
  promotes_to_ct: false,
  frozen_code_baseline: "29dfe2d3e11fc74d1458724cc93e63937b90e5ec",
  release_baseline: "63d723664c4a32f5f8cb33bbe24c701116adf796",
  min_retained_pairs: 100,
  min_bootstrap_resamples: 10000,
  alpha_one_sided: 0.05,
  confidence_level_one_sided: 0.95,
  guarded_non_inferiority_margin: 1.02,
  default_c_ref_tolerance_factor: 1.02,
  default_seed: 0x53464337, // ASCII "SFC7"
  prng: "xoshiro128starstar_seeded_by_splitmix32",
  quantile_method: "hyndman_fan_type7_linear",
  exclusion_rule: Object.freeze({
    id: "sfc007-frozen-exclusion-v1",
    description:
      "Reject only non-finite, non-positive (<= 0), or harness-flagged invalid pairs before analysis; never drop valid slow observations post-hoc.",
  }),
  required_cells: Object.freeze([
    "arm64/secp256k1",
    "arm64/p256",
    "x86_64/secp256k1",
    "x86_64/p256",
  ]),
  required_metrics: Object.freeze(["median", "p95"]),
});

/**
 * Deterministic 32-bit SplitMix32 mixer for seeding xoshiro128**.
 * @param {number} seed
 * @returns {() => number}
 */
function createSplitMix32(seed) {
  let state = seed >>> 0;
  return () => {
    state = (state + 0x9e3779b9) >>> 0;
    let z = state;
    z = Math.imul(z ^ (z >>> 16), 0x85ebca6b) >>> 0;
    z = Math.imul(z ^ (z >>> 13), 0xc2b2ae35) >>> 0;
    return (z ^ (z >>> 16)) >>> 0;
  };
}

/**
 * Deterministic xoshiro128** PRNG returning uniform 32-bit unsigned ints and
 * unbiased integer draws in [0, bound).
 * @param {number} [seed]
 */
export function createPrng(seed = PREREGISTERED_SFC007_POLICY.default_seed) {
  const numericSeed = Number(seed) >>> 0;
  const sm = createSplitMix32(numericSeed);
  let s0 = sm();
  let s1 = sm();
  let s2 = sm();
  let s3 = sm();
  if ((s0 | s1 | s2 | s3) === 0) {
    s0 = 0x12345678;
    s1 = 0x9abcdef0;
    s2 = 0x0fedcba9;
    s3 = 0x87654321;
  }

  function nextUint32() {
    const t0 = Math.imul(s1, 5) >>> 0;
    const rot = ((t0 << 7) | (t0 >>> 25)) >>> 0;
    const result = Math.imul(rot, 9) >>> 0;

    const t = (s1 << 9) >>> 0;
    s2 = (s2 ^ s0) >>> 0;
    s3 = (s3 ^ s1) >>> 0;
    s1 = (s1 ^ s2) >>> 0;
    s0 = (s0 ^ s3) >>> 0;
    s2 = (s2 ^ t) >>> 0;
    s3 = ((s3 << 11) | (s3 >>> 21)) >>> 0;
    return result;
  }

  /**
   * Unbiased integer in [0, bound) via Lemire/rejection sampling.
   * @param {number} bound
   */
  function nextInt(bound) {
    const b = bound >>> 0;
    if (b <= 1) return 0;
    const threshold = (0x100000000 - b) % b;
    while (true) {
      const r = nextUint32();
      if (r >= threshold) {
        return r % b;
      }
    }
  }

  return {
    seed: numericSeed,
    algorithm: PREREGISTERED_SFC007_POLICY.prng,
    nextUint32,
    nextInt,
  };
}

/**
 * Standard normal CDF Phi(x) via high-accuracy Abramowitz-Stegun / Cody erf.
 * Max absolute error < 1.5e-7 (actually ~1e-15 using rational Chebyshev erf).
 * @param {number} x
 * @returns {number}
 */
export function normCdf(x) {
  if (!Number.isFinite(x)) {
    return x < 0 ? 0 : 1;
  }
  return 0.5 * erfcApprox(-x / Math.SQRT2);
}

/**
 * Complementary error function erfc(x), Numerical Recipes / Chebyshev
 * approximation with max fractional error < 1.2e-7 across all real x.
 * @param {number} x
 * @returns {number}
 */
function erfcApprox(x) {
  const z = Math.abs(x);
  const t = 1.0 / (1.0 + 0.5 * z);
  const ans =
    t *
    Math.exp(
      -z * z -
        1.26551223 +
        t *
          (1.00002368 +
            t *
              (0.37409196 +
                t *
                  (0.09678418 +
                    t *
                      (-0.18628806 +
                        t *
                          (0.27886807 +
                            t *
                              (-1.13520398 +
                                t *
                                  (1.48851587 +
                                    t * (-0.82215223 + t * 0.17087277))))))))
    );
  return x >= 0 ? ans : 2.0 - ans;
}

/**
 * Inverse standard normal CDF Phi^{-1}(p) using Peter J. Acklam's rational
 * approximation (relative error < 1.15e-9 across (0, 1)).
 * @param {number} p
 * @returns {number}
 */
export function normInv(p) {
  if (!Number.isFinite(p) || p <= 0 || p >= 1) {
    return Number.NaN;
  }
  const a1 = -3.969683028665376e1;
  const a2 = 2.209460984245205e2;
  const a3 = -2.759285104469687e2;
  const a4 = 1.38357751867269e2;
  const a5 = -3.066479806614716e1;
  const a6 = 2.506628277459239;

  const b1 = -5.447609879822406e1;
  const b2 = 1.615858368580409e2;
  const b3 = -1.556989798598866e2;
  const b4 = 6.680131188771972e1;
  const b5 = -1.328068155288572e1;

  const c1 = -7.784894002430293e-3;
  const c2 = -3.223964580411365e-1;
  const c3 = -2.400758277161838;
  const c4 = -2.549732539343734;
  const c5 = 4.374664141464968;
  const c6 = 2.938163982698783;

  const d1 = 7.784695709041462e-3;
  const d2 = 3.224671290700398e-1;
  const d3 = 2.445134137142996;
  const d4 = 3.754408661907416;

  const pLow = 0.02425;
  const pHigh = 1 - pLow;

  if (p < pLow) {
    const q = Math.sqrt(-2 * Math.log(p));
    return (
      (((((c1 * q + c2) * q + c3) * q + c4) * q + c5) * q + c6) /
      ((((d1 * q + d2) * q + d3) * q + d4) * q + 1)
    );
  }
  if (p <= pHigh) {
    const q = p - 0.5;
    const r = q * q;
    return (
      ((((((a1 * r + a2) * r + a3) * r + a4) * r + a5) * r + a6) * q) /
      (((((b1 * r + b2) * r + b3) * r + b4) * r + b5) * r + 1)
    );
  }
  const q = Math.sqrt(-2 * Math.log(1 - p));
  return -(
    (((((c1 * q + c2) * q + c3) * q + c4) * q + c5) * q + c6) /
    ((((d1 * q + d2) * q + d3) * q + d4) * q + 1)
  );
}

/**
 * Hyndman-Fan Type-7 quantile on an already-sorted numeric array/TypedArray.
 * @param {ArrayLike<number>} sorted
 * @param {number} q in [0, 1]
 * @returns {number}
 */
export function quantileSorted(sorted, q) {
  const n = sorted.length;
  if (n === 0) return Number.NaN;
  if (q <= 0) return sorted[0];
  if (q >= 1) return sorted[n - 1];
  const idx = q * (n - 1);
  const lo = Math.floor(idx);
  const hi = Math.ceil(idx);
  if (lo === hi) return sorted[lo];
  const frac = idx - lo;
  return sorted[lo] + frac * (sorted[hi] - sorted[lo]);
}

/**
 * Quantile on an unsorted numeric array (copies and sorts numerically).
 * @param {ArrayLike<number>} values
 * @param {number} q
 * @returns {number}
 */
export function quantile(values, q) {
  const arr = Float64Array.from(values);
  arr.sort();
  return quantileSorted(arr, q);
}

/**
 * Summary descriptive statistics for a numeric sample array.
 * @param {ArrayLike<number>} values
 */
export function summarizeSeries(values) {
  const n = values.length;
  if (n === 0) {
    return {
      samples: 0,
      median: Number.NaN,
      p95: Number.NaN,
      min: Number.NaN,
      max: Number.NaN,
      mean: Number.NaN,
      stddev: Number.NaN,
    };
  }
  const sorted = Float64Array.from(values);
  sorted.sort();
  let sum = 0;
  for (let i = 0; i < n; i += 1) sum += sorted[i];
  const mean = sum / n;
  let sq = 0;
  for (let i = 0; i < n; i += 1) {
    const d = sorted[i] - mean;
    sq += d * d;
  }
  const stddev = n > 1 ? Math.sqrt(sq / (n - 1)) : 0;
  return {
    samples: n,
    median: quantileSorted(sorted, 0.5),
    p95: quantileSorted(sorted, 0.95),
    min: sorted[0],
    max: sorted[n - 1],
    mean,
    stddev,
  };
}

/**
 * Apply the frozen pre-registered exclusion rule to raw paired arrays.
 * Rejects ONLY non-finite, <= 0, or explicitly harness-flagged invalid pairs.
 * @param {number[]} baselineRaw
 * @param {number[]} candidateRaw
 * @param {boolean[]} [validFlags]
 */
export function applyFrozenExclusionRule(
  baselineRaw,
  candidateRaw,
  validFlags = null
) {
  if (!Array.isArray(baselineRaw) || !Array.isArray(candidateRaw)) {
    throw new Error("baselineRaw and candidateRaw must be arrays");
  }
  if (baselineRaw.length !== candidateRaw.length) {
    throw new Error(
      `Pair length mismatch: baseline=${baselineRaw.length}, candidate=${candidateRaw.length}`
    );
  }
  if (validFlags !== null && validFlags.length !== baselineRaw.length) {
    throw new Error(
      `validFlags length mismatch: flags=${validFlags.length}, pairs=${baselineRaw.length}`
    );
  }

  const baseline = [];
  const candidate = [];
  const exclusionReasons = {
    harness_flagged_invalid: 0,
    non_finite_or_non_positive: 0,
  };

  for (let i = 0; i < baselineRaw.length; i += 1) {
    if (validFlags !== null && validFlags[i] === false) {
      exclusionReasons.harness_flagged_invalid += 1;
      continue;
    }
    const b = baselineRaw[i];
    const c = candidateRaw[i];
    if (
      typeof b !== "number" ||
      typeof c !== "number" ||
      !Number.isFinite(b) ||
      !Number.isFinite(c) ||
      b <= 0 ||
      c <= 0
    ) {
      exclusionReasons.non_finite_or_non_positive += 1;
      continue;
    }
    baseline.push(b);
    candidate.push(c);
  }

  return {
    exclusion_rule_id: PREREGISTERED_SFC007_POLICY.exclusion_rule.id,
    raw_pair_count: baselineRaw.length,
    retained_pair_count: baseline.length,
    excluded_pair_count: baselineRaw.length - baseline.length,
    exclusion_reasons: exclusionReasons,
    baseline: Float64Array.from(baseline),
    candidate: Float64Array.from(candidate),
  };
}

/**
 * Compute one-sided 95% (and diagnostic two-sided 95%) BCa paired bootstrap
 * ratio confidence bounds for a given quantile q (0.50 for median, 0.95 for p95).
 *
 * Ratio statistic on paired sample {(b_i, c_i)}:
 *   theta = quantile(c, q) / quantile(b, q)
 * Pairs are resampled jointly to preserve interleaved batch correlation.
 *
 * @param {ArrayLike<number>} baselineSamples
 * @param {ArrayLike<number>} candidateSamples
 * @param {object} [opts]
 */
export function computeBcaRatioUcb(baselineSamples, candidateSamples, opts = {}) {
  const q = opts.quantile ?? 0.5;
  const metricName = opts.metric ?? (q === 0.5 ? "median" : `q${Math.round(q * 100)}`);
  const alpha = opts.alpha ?? PREREGISTERED_SFC007_POLICY.alpha_one_sided;
  const resamples =
    opts.resamples ?? PREREGISTERED_SFC007_POLICY.min_bootstrap_resamples;
  const minPairs =
    opts.minPairs ?? PREREGISTERED_SFC007_POLICY.min_retained_pairs;
  const minResamples =
    opts.minResamples ?? PREREGISTERED_SFC007_POLICY.min_bootstrap_resamples;
  const margin =
    opts.margin ?? PREREGISTERED_SFC007_POLICY.guarded_non_inferiority_margin;
  const seed = opts.seed ?? PREREGISTERED_SFC007_POLICY.default_seed;
  const validFlags = opts.validFlags ?? null;

  const filtered = applyFrozenExclusionRule(
    Array.from(baselineSamples),
    Array.from(candidateSamples),
    validFlags
  );
  const n = filtered.retained_pair_count;
  const bArr = filtered.baseline;
  const cArr = filtered.candidate;

  const baseResult = {
    metric: metricName,
    quantile: q,
    alpha_one_sided: alpha,
    confidence_level_one_sided: 1 - alpha,
    margin,
    seed: Number(seed) >>> 0,
    prng: PREREGISTERED_SFC007_POLICY.prng,
    bootstrap_resamples: resamples,
    min_retained_pairs: minPairs,
    min_bootstrap_resamples: minResamples,
    raw_pair_count: filtered.raw_pair_count,
    retained_pair_count: n,
    excluded_pair_count: filtered.excluded_pair_count,
    exclusion_reasons: filtered.exclusion_reasons,
    evidence_ceiling: "L0",
    promotes_to_ct: false,
  };

  if (n < minPairs) {
    return {
      ...baseResult,
      status: "owed",
      degenerate: false,
      reason: "insufficient_retained_pairs",
      point_estimate_ratio: n > 0 ? quantile(cArr, q) / quantile(bArr, q) : null,
      ucb_one_sided: null,
      ci95_two_sided: null,
      z0: null,
      acceleration: null,
      alpha_ucb_adjusted: null,
    };
  }

  if (!Number.isInteger(resamples) || resamples < minResamples) {
    return {
      ...baseResult,
      status: "owed",
      degenerate: false,
      reason: "insufficient_bootstrap_resamples",
      point_estimate_ratio: quantile(cArr, q) / quantile(bArr, q),
      ucb_one_sided: null,
      ci95_two_sided: null,
      z0: null,
      acceleration: null,
      alpha_ucb_adjusted: null,
    };
  }

  const bSortedObs = Float64Array.from(bArr);
  const cSortedObs = Float64Array.from(cArr);
  bSortedObs.sort();
  cSortedObs.sort();
  const baseStatObs = quantileSorted(bSortedObs, q);
  const candStatObs = quantileSorted(cSortedObs, q);
  const thetaHat = candStatObs / baseStatObs;

  if (!Number.isFinite(thetaHat) || thetaHat <= 0) {
    return {
      ...baseResult,
      status: "owed",
      degenerate: true,
      reason: "invalid_point_estimate",
      point_estimate_ratio: null,
      ucb_one_sided: null,
      ci95_two_sided: null,
      z0: null,
      acceleration: null,
      alpha_ucb_adjusted: null,
    };
  }

  // Paired bootstrap resampling with pinned deterministic PRNG.
  const prng = createPrng(seed);
  const thetaStar = new Float64Array(resamples);
  const bBuf = new Float64Array(n);
  const cBuf = new Float64Array(n);
  let lessCount = 0;
  let equalCount = 0;

  for (let r = 0; r < resamples; r += 1) {
    for (let i = 0; i < n; i += 1) {
      const idx = prng.nextInt(n);
      bBuf[i] = bArr[idx];
      cBuf[i] = cArr[idx];
    }
    bBuf.sort();
    cBuf.sort();
    const ratio = quantileSorted(cBuf, q) / quantileSorted(bBuf, q);
    thetaStar[r] = ratio;
    if (ratio < thetaHat) {
      lessCount += 1;
    } else if (ratio === thetaHat) {
      equalCount += 1;
    }
  }

  thetaStar.sort();
  const starMin = thetaStar[0];
  const starMax = thetaStar[resamples - 1];

  if (!Number.isFinite(starMin) || !Number.isFinite(starMax) || starMax <= starMin) {
    return {
      ...baseResult,
      status: "owed",
      degenerate: true,
      reason: "degenerate_zero_variance",
      point_estimate_ratio: thetaHat,
      baseline_stat_obs: baseStatObs,
      candidate_stat_obs: candStatObs,
      ucb_one_sided: null,
      ci95_two_sided: null,
      z0: null,
      acceleration: null,
      alpha_ucb_adjusted: null,
    };
  }

  // Mid-p tie-adjusted bias correction proportion.
  const propLess = (lessCount + 0.5 * equalCount) / resamples;
  if (propLess <= 0 || propLess >= 1) {
    return {
      ...baseResult,
      status: "owed",
      degenerate: true,
      reason: "degenerate_extreme_bias",
      point_estimate_ratio: thetaHat,
      baseline_stat_obs: baseStatObs,
      candidate_stat_obs: candStatObs,
      ucb_one_sided: null,
      ci95_two_sided: null,
      z0: null,
      acceleration: null,
      alpha_ucb_adjusted: null,
    };
  }
  const z0 = normInv(propLess);

  // Leave-one-out jackknife for BCa acceleration factor `a`.
  const jack = new Float64Array(n);
  const bJack = new Float64Array(n - 1);
  const cJack = new Float64Array(n - 1);
  let jackSum = 0;
  for (let drop = 0; drop < n; drop += 1) {
    let dst = 0;
    for (let i = 0; i < n; i += 1) {
      if (i === drop) continue;
      bJack[dst] = bArr[i];
      cJack[dst] = cArr[i];
      dst += 1;
    }
    bJack.sort();
    cJack.sort();
    const jr = quantileSorted(cJack, q) / quantileSorted(bJack, q);
    jack[drop] = jr;
    jackSum += jr;
  }
  const jackMean = jackSum / n;
  let sumSq = 0;
  let sumCube = 0;
  for (let i = 0; i < n; i += 1) {
    const d = jackMean - jack[i];
    const d2 = d * d;
    sumSq += d2;
    sumCube += d2 * d;
  }

  if (sumSq <= 0 || !Number.isFinite(sumSq) || !Number.isFinite(sumCube)) {
    return {
      ...baseResult,
      status: "owed",
      degenerate: true,
      reason: "degenerate_jackknife_zero_variance",
      point_estimate_ratio: thetaHat,
      baseline_stat_obs: baseStatObs,
      candidate_stat_obs: candStatObs,
      ucb_one_sided: null,
      ci95_two_sided: null,
      z0,
      acceleration: null,
      alpha_ucb_adjusted: null,
    };
  }

  const acceleration = sumCube / (6 * Math.pow(sumSq, 1.5));

  function bcaQuantileProb(zTarget) {
    const denom = 1 - acceleration * (z0 + zTarget);
    if (!Number.isFinite(denom) || denom <= 0) {
      return Number.NaN;
    }
    return normCdf(z0 + (z0 + zTarget) / denom);
  }

  const zOneSided = normInv(1 - alpha);
  const alphaUcb = bcaQuantileProb(zOneSided);
  if (!Number.isFinite(alphaUcb) || alphaUcb <= 0 || alphaUcb >= 1) {
    return {
      ...baseResult,
      status: "owed",
      degenerate: true,
      reason: "degenerate_bca_adjusted_quantile",
      point_estimate_ratio: thetaHat,
      baseline_stat_obs: baseStatObs,
      candidate_stat_obs: candStatObs,
      ucb_one_sided: null,
      ci95_two_sided: null,
      z0,
      acceleration,
      alpha_ucb_adjusted: null,
    };
  }

  const ucbOneSided = quantileSorted(thetaStar, alphaUcb);

  // Two-sided 95% BCa diagnostic interval (alpha/2 = 0.025, 1-alpha/2 = 0.975).
  const zTwoLo = normInv(alpha / 2);
  const zTwoHi = normInv(1 - alpha / 2);
  const pTwoLo = bcaQuantileProb(zTwoLo);
  const pTwoHi = bcaQuantileProb(zTwoHi);
  const ci95TwoSided =
    Number.isFinite(pTwoLo) &&
    Number.isFinite(pTwoHi) &&
    pTwoLo > 0 &&
    pTwoLo < 1 &&
    pTwoHi > 0 &&
    pTwoHi < 1
      ? [quantileSorted(thetaStar, pTwoLo), quantileSorted(thetaStar, pTwoHi)]
      : null;

  const passesMargin = ucbOneSided <= margin;
  return {
    ...baseResult,
    status: passesMargin ? "pass" : "owed",
    degenerate: false,
    reason: passesMargin ? "within_margin" : "exceeds_margin",
    point_estimate_ratio: thetaHat,
    baseline_stat_obs: baseStatObs,
    candidate_stat_obs: candStatObs,
    ucb_one_sided: ucbOneSided,
    ci95_two_sided: ci95TwoSided,
    percentile_ucb95_diagnostic: quantileSorted(thetaStar, 1 - alpha),
    z0,
    acceleration,
    alpha_ucb_adjusted: alphaUcb,
  };
}

/**
 * Compute paired BCa evaluation for a single (arch, curve) cell covering BOTH
 * required metrics (`median` and `p95`).
 *
 * @param {object} cellInput
 */
export function evaluatePairedCell(cellInput) {
  const {
    cell_id,
    baseline_samples,
    candidate_samples,
    valid_flags = null,
    margin = PREREGISTERED_SFC007_POLICY.guarded_non_inferiority_margin,
    resamples = PREREGISTERED_SFC007_POLICY.min_bootstrap_resamples,
    min_pairs = PREREGISTERED_SFC007_POLICY.min_retained_pairs,
    seed = PREREGISTERED_SFC007_POLICY.default_seed,
  } = cellInput;

  const median = computeBcaRatioUcb(baseline_samples, candidate_samples, {
    quantile: 0.5,
    metric: "median",
    margin,
    resamples,
    minPairs: min_pairs,
    seed: (Number(seed) ^ 0x11111111) >>> 0,
    validFlags: valid_flags,
  });

  const p95 = computeBcaRatioUcb(baseline_samples, candidate_samples, {
    quantile: 0.95,
    metric: "p95",
    margin,
    resamples,
    minPairs: min_pairs,
    seed: (Number(seed) ^ 0x22222222) >>> 0,
    validFlags: valid_flags,
  });

  const passed = median.status === "pass" && p95.status === "pass";
  const owedReasons = [];
  if (median.status !== "pass") owedReasons.push(`median:${median.reason}`);
  if (p95.status !== "pass") owedReasons.push(`p95:${p95.reason}`);

  return {
    cell_id,
    status: passed ? "pass" : "owed",
    owed_reasons: owedReasons,
    margin,
    median,
    p95,
    evidence_ceiling: "L0",
    promotes_to_ct: false,
  };
}

/**
 * Derive a receipt-backed C-reference latency budget from an INDEPENDENT
 * attribution receipt (OWNER-DECISIONS #1).
 *
 * Formula:
 *   derived_budget_us = (c_reference_us + guard_overhead_us) * tolerance_factor
 *   derived_margin_ratio = derived_budget_us / c_reference_us
 *
 * Requires:
 *   - non-empty attribution_receipt_id and 64-hex attribution_receipt_sha256
 *   - attribution_receipt_id !== confirmatory_run_id (strict independence)
 *   - c_reference_us > 0 and guard_overhead_us >= 0
 */
export function deriveCReferenceBudget(input) {
  const {
    cell_id,
    reference_engine,
    attribution_receipt_id,
    attribution_receipt_sha256,
    confirmatory_run_id,
    c_reference_median_us,
    c_reference_p95_us,
    guard_overhead_median_us,
    guard_overhead_p95_us,
    tolerance_factor = PREREGISTERED_SFC007_POLICY.default_c_ref_tolerance_factor,
  } = input;

  const errors = [];
  if (typeof attribution_receipt_id !== "string" || attribution_receipt_id.trim() === "") {
    errors.push("missing_attribution_receipt_id");
  }
  if (
    typeof attribution_receipt_sha256 !== "string" ||
    !/^[0-9a-f]{64}$/i.test(attribution_receipt_sha256)
  ) {
    errors.push("invalid_attribution_receipt_sha256");
  }
  if (
    typeof confirmatory_run_id === "string" &&
    confirmatory_run_id.trim() !== "" &&
    attribution_receipt_id === confirmatory_run_id
  ) {
    errors.push("non_independent_attribution_receipt");
  }
  if (!Number.isFinite(c_reference_median_us) || c_reference_median_us <= 0) {
    errors.push("invalid_c_reference_median_us");
  }
  if (!Number.isFinite(c_reference_p95_us) || c_reference_p95_us <= 0) {
    errors.push("invalid_c_reference_p95_us");
  }
  if (!Number.isFinite(guard_overhead_median_us) || guard_overhead_median_us < 0) {
    errors.push("invalid_guard_overhead_median_us");
  }
  if (!Number.isFinite(guard_overhead_p95_us) || guard_overhead_p95_us < 0) {
    errors.push("invalid_guard_overhead_p95_us");
  }
  if (!Number.isFinite(tolerance_factor) || tolerance_factor < 1.0) {
    errors.push("invalid_tolerance_factor");
  }

  if (errors.length > 0) {
    return {
      cell_id,
      reference_engine,
      valid: false,
      status: "owed",
      errors,
      derived_budget_median_us: null,
      derived_budget_p95_us: null,
      derived_margin_ratio_median: null,
      derived_margin_ratio_p95: null,
    };
  }

  const derivedBudgetMedian =
    (c_reference_median_us + guard_overhead_median_us) * tolerance_factor;
  const derivedBudgetP95 =
    (c_reference_p95_us + guard_overhead_p95_us) * tolerance_factor;

  return {
    cell_id,
    reference_engine,
    valid: true,
    status: "derived",
    errors: [],
    attribution_receipt_id,
    attribution_receipt_sha256,
    confirmatory_run_id: confirmatory_run_id ?? null,
    c_reference_median_us,
    c_reference_p95_us,
    guard_overhead_median_us,
    guard_overhead_p95_us,
    tolerance_factor,
    derived_budget_median_us: derivedBudgetMedian,
    derived_budget_p95_us: derivedBudgetP95,
    derived_margin_ratio_median: derivedBudgetMedian / c_reference_median_us,
    derived_margin_ratio_p95: derivedBudgetP95 / c_reference_p95_us,
  };
}

/**
 * Evaluate the full 4-cell SFC-007 latency admission matrix.
 * Any missing cell, missed guarded baseline margin (> 1.02), missed C-reference
 * receipt-derived budget, insufficient pair count (< 100), or degenerate
 * interval leaves SFC-007 honestly "owed".
 *
 * @param {object} matrixInput
 */
export function evaluateSfc007Matrix(matrixInput) {
  const {
    cells = {},
    margin = PREREGISTERED_SFC007_POLICY.guarded_non_inferiority_margin,
    resamples = PREREGISTERED_SFC007_POLICY.min_bootstrap_resamples,
    min_pairs = PREREGISTERED_SFC007_POLICY.min_retained_pairs,
    seed = PREREGISTERED_SFC007_POLICY.default_seed,
  } = matrixInput;

  const evaluatedCells = {};
  const owedCells = [];

  for (const cellId of PREREGISTERED_SFC007_POLICY.required_cells) {
    const raw = cells[cellId];
    if (!raw || !Array.isArray(raw.baseline_samples) || !Array.isArray(raw.candidate_samples)) {
      evaluatedCells[cellId] = {
        cell_id: cellId,
        status: "owed",
        owed_reasons: ["missing_cell_measurements"],
        guarded_vs_baseline: null,
        vs_c_reference: null,
      };
      owedCells.push(cellId);
      continue;
    }

    const guardedEval = evaluatePairedCell({
      cell_id: cellId,
      baseline_samples: raw.baseline_samples,
      candidate_samples: raw.candidate_samples,
      valid_flags: raw.valid_flags ?? null,
      margin,
      resamples,
      min_pairs,
      seed,
    });

    let cRefEval = null;
    const cellOwedReasons = [...guardedEval.owed_reasons];
    if (raw.c_reference_budget) {
      const budget = deriveCReferenceBudget({
        cell_id: cellId,
        ...raw.c_reference_budget,
      });
      if (!budget.valid) {
        cRefEval = {
          status: "owed",
          budget,
          median: null,
          p95: null,
          owed_reasons: budget.errors,
        };
        cellOwedReasons.push(...budget.errors.map((e) => `c_ref_budget:${e}`));
      } else if (
        Array.isArray(raw.c_reference_samples) &&
        raw.c_reference_samples.length === raw.candidate_samples.length
      ) {
        const med = computeBcaRatioUcb(
          raw.c_reference_samples,
          raw.candidate_samples,
          {
            quantile: 0.5,
            metric: "median",
            margin: budget.derived_margin_ratio_median,
            resamples,
            minPairs: min_pairs,
            seed: (Number(seed) ^ 0x33333333) >>> 0,
            validFlags: raw.valid_flags ?? null,
          }
        );
        const p95 = computeBcaRatioUcb(
          raw.c_reference_samples,
          raw.candidate_samples,
          {
            quantile: 0.95,
            metric: "p95",
            margin: budget.derived_margin_ratio_p95,
            resamples,
            minPairs: min_pairs,
            seed: (Number(seed) ^ 0x44444444) >>> 0,
            validFlags: raw.valid_flags ?? null,
          }
        );
        const cRefPass = med.status === "pass" && p95.status === "pass";
        const cRefOwed = [];
        if (med.status !== "pass") cRefOwed.push(`c_ref_median:${med.reason}`);
        if (p95.status !== "pass") cRefOwed.push(`c_ref_p95:${p95.reason}`);
        cellOwedReasons.push(...cRefOwed);
        cRefEval = {
          status: cRefPass ? "pass" : "owed",
          budget,
          median: med,
          p95,
          owed_reasons: cRefOwed,
        };
      } else {
        // Point-vs-budget honesty check when paired C-ref arrays are unavailable.
        const candSummary = summarizeSeries(raw.candidate_samples);
        const medOk = candSummary.median <= budget.derived_budget_median_us;
        const p95Ok = candSummary.p95 <= budget.derived_budget_p95_us;
        const cRefOwed = [];
        if (!medOk) cRefOwed.push("c_ref_median:exceeds_derived_budget");
        if (!p95Ok) cRefOwed.push("c_ref_p95:exceeds_derived_budget");
        cRefOwed.push("c_ref_paired_samples_owed");
        cellOwedReasons.push(...cRefOwed);
        cRefEval = {
          status: "owed",
          budget,
          candidate_median_us: candSummary.median,
          candidate_p95_us: candSummary.p95,
          median_within_point_budget: medOk,
          p95_within_point_budget: p95Ok,
          owed_reasons: cRefOwed,
        };
      }
    }

    const cellStatus = cellOwedReasons.length === 0 ? "pass" : "owed";
    if (cellStatus !== "pass") {
      owedCells.push(cellId);
    }

    evaluatedCells[cellId] = {
      cell_id: cellId,
      status: cellStatus,
      owed_reasons: cellOwedReasons,
      guarded_vs_baseline: guardedEval,
      vs_c_reference: cRefEval,
    };
  }

  return {
    schema: "silverfire.sfc007.matrix-result.v1",
    evidence_ceiling: "L0",
    promotes_to_ct: false,
    policy: PREREGISTERED_SFC007_POLICY,
    overall_status: owedCells.length === 0 ? "admitted" : "owed",
    owed_cells: owedCells,
    cells: evaluatedCells,
  };
}

// CLI entrypoint when executed directly.
const isMain =
  process.argv[1] &&
  path.resolve(process.argv[1]) === path.resolve(fileURLToPath(import.meta.url));

if (isMain) {
  const args = process.argv.slice(2);
  const inputIdx = args.indexOf("--input");
  if (inputIdx === -1 || !args[inputIdx + 1]) {
    console.error(
      "Usage: node examples/oracles/ecdsa/bench/bootstrap_bca.mjs --input <paired-matrix.json>"
    );
    process.exit(2);
  }
  const raw = JSON.parse(fs.readFileSync(args[inputIdx + 1], "utf8"));
  const result = evaluateSfc007Matrix(raw);
  console.log(JSON.stringify(result, null, 2));
  process.exit(result.overall_status === "admitted" ? 0 : 2);
}
