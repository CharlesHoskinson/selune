#!/usr/bin/env python3
"""Deterministic statistical engine for the Sec 20 paired A-G benchmark (Round-2 Hardened).

Hardened statistical & scientific-integrity guarantees (P1-15, P1-16, P1-17):
- Explicit four-way provenance separation:
  - MEASURED_LIVE: exact serialized bytes, live wall/CPU timings, precision/recall/F1, missed deps
  - ESTIMATED_FROM_BYTES: heuristic token counts derived from exact UTF-8 bytes (3.7 B/tok)
  - SENSITIVITY_MODEL: assumed warm/churn prompt-cache hits, retry/output tokens, human review,
    acceptance, modeled cost/accepted, and analytical fleet scaling
  - NOT_MEASURED_OFFLINE: excluded live Neo4j Bolt/HTTP queries when no server responds
- Strict pair integrity: rejects duplicate keys or mismatched strata across arms.
- Honest infinite-resample handling: never substitutes arbitrary finite constants for 0-accepted resamples.
- Task-clustered paired bootstrap 95% CIs using process-independent SHA-256 PRNG seeds.
"""

from __future__ import annotations

import hashlib
import math
import random
from dataclasses import asdict, dataclass
from typing import Any, Dict, List, Optional, Sequence, Tuple


BYTES_PER_TOKEN_HEURISTIC = 3.7

METRIC_PROVENANCE: Dict[str, str] = {
    "baseline_moon_check_ms": "MEASURED_LIVE",
    "baseline_moon_test_ms": "MEASURED_LIVE",
    "baseline_per_package_test_ms": "MEASURED_LIVE",
    "fact_index_build_ms": "MEASURED_LIVE",
    "fact_incremental_update_ms": "MEASURED_LIVE",
    "fact_db_bytes": "MEASURED_LIVE",
    "ogs_cypher_export_ms": "MEASURED_LIVE",
    "ogs_cypher_export_bytes": "MEASURED_LIVE",
    "knowledge_graphify_build_ms": "MEASURED_LIVE",
    "knowledge_graphify_bytes": "MEASURED_LIVE",
    "shared_prefix_bytes": "MEASURED_LIVE",
    "retrieval_wall_ms": "MEASURED_LIVE",
    "retrieval_cpu_ms": "MEASURED_LIVE",
    "retrieval_payload_bytes": "MEASURED_LIVE",
    "retrieval_shared_prefix_bytes": "MEASURED_LIVE",
    "retrieval_precision": "MEASURED_LIVE",
    "retrieval_recall": "MEASURED_LIVE",
    "retrieval_f1": "MEASURED_LIVE",
    "retrieval_estimated_tokens": "ESTIMATED_FROM_BYTES",
    "shared_prefix_estimated_tokens": "ESTIMATED_FROM_BYTES",
    "neo4j_live_query": "NOT_MEASURED_OFFLINE",
    "modeled_assumed_cached_prefix_tokens": "SENSITIVITY_MODEL",
    "modeled_assumed_uncached_input_tokens": "SENSITIVITY_MODEL",
    "modeled_output_and_retry_tokens": "SENSITIVITY_MODEL",
    "modeled_human_review_minutes": "SENSITIVITY_MODEL",
    "modeled_accepted_and_hidden_pass": "SENSITIVITY_MODEL",
    "modeled_cost_per_accepted_cents": "SENSITIVITY_MODEL",
    "modeled_cache_hit_rate": "SENSITIVITY_MODEL",
    "modeled_fleet_load_scaling": "SENSITIVITY_MODEL",
}


def stable_seed(*parts: object) -> int:
    """Process-independent deterministic 64-bit seed derived via SHA-256 (immune to PYTHONHASHSEED)."""
    h = hashlib.sha256("|".join(str(p) for p in parts).encode("utf-8")).digest()
    return int.from_bytes(h[:8], "big")


@dataclass(frozen=True)
class CostWeights:
    """Transparent sensitivity-model unit costs (in USD cents)."""
    name: str = "balanced"
    uncached_input_token_cents: float = 0.0003
    cached_prefix_token_cents: float = 0.00003
    output_token_cents: float = 0.0015
    compute_sec_cents: float = 0.01
    index_sec_cents: float = 0.01
    storage_mib_cents: float = 0.005
    human_review_min_cents: float = 150.0


SENSITIVITY_PROFILES: Dict[str, CostWeights] = {
    "balanced": CostWeights(name="balanced"),
    "token_heavy": CostWeights(
        name="token_heavy",
        uncached_input_token_cents=0.0010,
        cached_prefix_token_cents=0.0001,
        output_token_cents=0.0050,
        compute_sec_cents=0.005,
        index_sec_cents=0.005,
        storage_mib_cents=0.002,
        human_review_min_cents=100.0,
    ),
    "latency_heavy": CostWeights(
        name="latency_heavy",
        uncached_input_token_cents=0.0003,
        cached_prefix_token_cents=0.00003,
        output_token_cents=0.0015,
        compute_sec_cents=0.25,
        index_sec_cents=0.25,
        storage_mib_cents=0.01,
        human_review_min_cents=150.0,
    ),
    "review_heavy": CostWeights(
        name="review_heavy",
        uncached_input_token_cents=0.0003,
        cached_prefix_token_cents=0.00003,
        output_token_cents=0.0015,
        compute_sec_cents=0.01,
        index_sec_cents=0.01,
        storage_mib_cents=0.005,
        human_review_min_cents=300.0,
    ),
}


@dataclass
class TaskObservation:
    """Single paired (arm, workload, task_id, seed) trial with separated provenance fields."""
    arm: str
    workload: str
    task_id: str
    task_kind: str
    seed: int
    repo_digest: str
    # --- MEASURED_LIVE fields (exact bytes, timings, retrieval accuracy) ---
    retrieval_payload_bytes: int
    retrieval_shared_prefix_bytes: int
    retrieval_wall_ms: float
    retrieval_cpu_ms: float
    index_amortized_ms: float
    storage_bytes: int
    retrieval_precision: float
    retrieval_recall: float
    missed_dependencies: int
    retrieved_items_count: int
    # --- ESTIMATED_FROM_BYTES fields (heuristic bytes / 3.7; never assumed cached) ---
    retrieval_estimated_tokens: int
    shared_prefix_estimated_tokens: int
    # --- SENSITIVITY_MODEL fields (assumed prompt-cache reuse + modeled execution/cost) ---
    modeled_assumed_uncached_input_tokens: int
    modeled_assumed_cached_prefix_tokens: int
    output_and_retry_tokens: int
    pack_gen_tokens: int
    validation_wall_ms: float
    validation_cpu_ms: float
    human_review_minutes: float
    retries: int
    accepted: bool
    hidden_tests_passed: bool
    regressions: int
    cache_hits: int
    cache_lookups: int
    replayed_cleanly: bool
    raw_merge_conflict: bool

    @property
    def wall_ms(self) -> float:
        return round(self.retrieval_wall_ms + self.validation_wall_ms, 4)

    @property
    def cpu_ms(self) -> float:
        return round(self.retrieval_cpu_ms + self.validation_cpu_ms, 4)

    @property
    def retrieval_tokens(self) -> int:
        """Heuristic estimated retrieval tokens derived strictly from serialized payload bytes."""
        return self.retrieval_estimated_tokens

    @property
    def total_tokens(self) -> int:
        return (
            self.modeled_assumed_uncached_input_tokens
            + self.modeled_assumed_cached_prefix_tokens
            + self.output_and_retry_tokens
            + self.pack_gen_tokens
        )

    @property
    def retrieval_f1(self) -> float:
        p, r = self.retrieval_precision, self.retrieval_recall
        return (2.0 * p * r / (p + r)) if (p + r) > 0.0 else 0.0

    @property
    def cache_hit_rate(self) -> float:
        return (self.cache_hits / self.cache_lookups) if self.cache_lookups > 0 else 0.0

    def modeled_attempt_cost_cents(self, w: CostWeights = SENSITIVITY_PROFILES["balanced"]) -> float:
        """Sensitivity-model attempt cost in USD cents (wall-only compute billing; modeled cache discount)."""
        token_cost = (
            self.modeled_assumed_uncached_input_tokens * w.uncached_input_token_cents
            + self.modeled_assumed_cached_prefix_tokens * w.cached_prefix_token_cents
            + (self.output_and_retry_tokens + self.pack_gen_tokens) * w.output_token_cents
        )
        compute_cost = (self.wall_ms / 1000.0) * w.compute_sec_cents
        index_cost = (self.index_amortized_ms / 1000.0) * w.index_sec_cents
        storage_cost = (self.storage_bytes / (1024.0 * 1024.0)) * w.storage_mib_cents
        review_cost = self.human_review_minutes * w.human_review_min_cents
        return token_cost + compute_cost + index_cost + storage_cost + review_cost


@dataclass(frozen=True)
class BootstrapCI:
    mean: Optional[float]
    ci_low: Optional[float]
    ci_high: Optional[float]
    std: Optional[float]
    n_clusters: int
    n_observations: int
    resamples: int
    undefined_resamples: int
    alpha: float
    clustered_by: str


def _percentile(sorted_vals: Sequence[float], q: float) -> float:
    if not sorted_vals:
        return 0.0
    n = len(sorted_vals)
    if n == 1:
        return float(sorted_vals[0])
    pos = q * (n - 1)
    lo = int(math.floor(pos))
    hi = int(math.ceil(pos))
    if lo == hi:
        return float(sorted_vals[lo])
    frac = pos - lo
    return float(sorted_vals[lo] * (1.0 - frac) + sorted_vals[hi] * frac)


def _index_pairs_strict(
    obs_with: Sequence[TaskObservation],
    obs_without: Sequence[TaskObservation],
) -> List[Tuple[TaskObservation, TaskObservation]]:
    """Strictly match (workload, task_id, seed) pairs; reject duplicates or missing pairs."""
    map_with: Dict[Tuple[str, str, int], TaskObservation] = {}
    for o in obs_with:
        k = (o.workload, o.task_id, o.seed)
        if k in map_with:
            raise ValueError(f"Duplicate observation key in arm_with: {k}")
        map_with[k] = o

    map_without: Dict[Tuple[str, str, int], TaskObservation] = {}
    for o in obs_without:
        k = (o.workload, o.task_id, o.seed)
        if k in map_without:
            raise ValueError(f"Duplicate observation key in arm_without: {k}")
        map_without[k] = o

    keys_w = set(map_with.keys())
    keys_wo = set(map_without.keys())
    if keys_w != keys_wo:
        only_w = sorted(keys_w - keys_wo)[:5]
        only_wo = sorted(keys_wo - keys_w)[:5]
        raise ValueError(
            f"Mismatched paired keys between arms (only_with={only_w}, only_without={only_wo})"
        )
    if not keys_w:
        raise ValueError("Empty observation set")
    return [(map_with[k], map_without[k]) for k in sorted(keys_w)]


def bootstrap_mean_ci(
    values: Sequence[float],
    n_boot: int = 2000,
    alpha: float = 0.05,
    seed: int = 20261128,
) -> BootstrapCI:
    vals = [float(v) for v in values]
    n = len(vals)
    if n == 0:
        return BootstrapCI(None, None, None, None, 0, 0, n_boot, n_boot, alpha, "observation")
    mean_val = sum(vals) / n
    var = sum((v - mean_val) ** 2 for v in vals) / max(1, n - 1)
    std_val = math.sqrt(var)
    if n == 1:
        return BootstrapCI(mean_val, mean_val, mean_val, 0.0, 1, 1, n_boot, 0, alpha, "observation")

    rng = random.Random(stable_seed("mean_ci", seed, n))
    boot_means = [sum(vals[rng.randrange(n)] for _ in range(n)) / n for _ in range(n_boot)]
    boot_means.sort()
    return BootstrapCI(
        mean=mean_val,
        ci_low=_percentile(boot_means, alpha / 2.0),
        ci_high=_percentile(boot_means, 1.0 - alpha / 2.0),
        std=std_val,
        n_clusters=n,
        n_observations=n,
        resamples=n_boot,
        undefined_resamples=0,
        alpha=alpha,
        clustered_by="observation",
    )


def cost_per_accepted_task(
    obs: Sequence[TaskObservation],
    w: CostWeights = SENSITIVITY_PROFILES["balanced"],
) -> float:
    """Sensitivity-model total cost divided by accepted, hidden-test-passing, zero-regression count."""
    if not obs:
        return math.inf
    total_cost = sum(o.modeled_attempt_cost_cents(w) for o in obs)
    accepted_count = sum(1 for o in obs if o.accepted and o.hidden_tests_passed and o.regressions == 0)
    if accepted_count == 0:
        return math.inf
    return total_cost / accepted_count


def clustered_paired_metric_bootstrap(
    obs_with: Sequence[TaskObservation],
    obs_without: Sequence[TaskObservation],
    metric_fn,
    *,
    n_boot: int = 2000,
    alpha: float = 0.05,
    seed: int = 20261128,
) -> Tuple[Optional[float], Optional[float], BootstrapCI]:
    """Task-clustered paired bootstrap CI over strictly matched (workload, task_id, seed) pairs."""
    pairs = _index_pairs_strict(obs_with, obs_without)
    by_task: Dict[str, List[Tuple[TaskObservation, TaskObservation]]] = {}
    for pw, pwo in pairs:
        by_task.setdefault(pw.task_id, []).append((pw, pwo))
    task_ids = sorted(by_task.keys())
    n_clusters = len(task_ids)

    val_w = metric_fn([p[0] for p in pairs])
    val_wo = metric_fn([p[1] for p in pairs])
    obs_delta: Optional[float] = (
        None if (math.isinf(val_w) or math.isinf(val_wo)) else (val_w - val_wo)
    )

    rng = random.Random(stable_seed("clustered_boot", seed, n_clusters, len(pairs)))
    finite_deltas: List[float] = []
    undef = 0
    for _ in range(n_boot):
        sw: List[TaskObservation] = []
        swo: List[TaskObservation] = []
        for _ in range(n_clusters):
            tid = task_ids[rng.randrange(n_clusters)]
            for pw, pwo in by_task[tid]:
                sw.append(pw)
                swo.append(pwo)
        vw = metric_fn(sw)
        vwo = metric_fn(swo)
        if math.isinf(vw) or math.isinf(vwo) or math.isnan(vw) or math.isnan(vwo):
            undef += 1
        else:
            finite_deltas.append(vw - vwo)

    if undef > 0 or not finite_deltas:
        ci = BootstrapCI(
            mean=obs_delta,
            ci_low=None,
            ci_high=None,
            std=None,
            n_clusters=n_clusters,
            n_observations=len(pairs),
            resamples=n_boot,
            undefined_resamples=undef,
            alpha=alpha,
            clustered_by="task_id",
        )
    else:
        finite_deltas.sort()
        m_boot = sum(finite_deltas) / len(finite_deltas)
        var = sum((d - m_boot) ** 2 for d in finite_deltas) / max(1, len(finite_deltas) - 1)
        ci = BootstrapCI(
            mean=obs_delta,
            ci_low=_percentile(finite_deltas, alpha / 2.0),
            ci_high=_percentile(finite_deltas, 1.0 - alpha / 2.0),
            std=math.sqrt(var),
            n_clusters=n_clusters,
            n_observations=len(pairs),
            resamples=n_boot,
            undefined_resamples=0,
            alpha=alpha,
            clustered_by="task_id",
        )
    return (
        None if math.isinf(val_w) else val_w,
        None if math.isinf(val_wo) else val_wo,
        ci,
    )


@dataclass
class MeasuredRetrievalContrast:
    """Pure MEASURED_LIVE retrieval comparison (exact bytes + wall ms + accuracy; plus byte-derived token estimate)."""
    contrast_name: str
    arm_with: str
    arm_without: str
    provenance: str
    payload_bytes_with: float
    payload_bytes_without: float
    delta_payload_bytes: float
    delta_payload_bytes_ci95_clustered: List[Optional[float]]
    estimated_tokens_provenance: str
    estimated_tokens_with: float
    estimated_tokens_without: float
    delta_estimated_tokens: float
    delta_estimated_tokens_ci95_clustered: List[Optional[float]]
    wall_ms_with: float
    wall_ms_without: float
    delta_wall_ms: float
    delta_wall_ms_ci95_clustered: List[Optional[float]]
    recall_with: float
    recall_without: float
    delta_recall: float
    delta_recall_ci95_clustered: List[Optional[float]]
    precision_with: float
    precision_without: float
    delta_precision: float


def compare_measured_retrieval(
    contrast_name: str,
    arm_with_label: str,
    arm_without_label: str,
    obs_with: Sequence[TaskObservation],
    obs_without: Sequence[TaskObservation],
    *,
    n_boot: int = 2000,
    seed: int = 20261128,
) -> MeasuredRetrievalContrast:
    """Compare arms strictly on MEASURED_LIVE retrieval metrics (zero prompt-cache assumptions)."""
    bw, bwo, ci_bytes = clustered_paired_metric_bootstrap(
        obs_with, obs_without, lambda xs: sum(o.retrieval_payload_bytes for o in xs) / len(xs), n_boot=n_boot, seed=seed
    )
    tw, two, ci_tok = clustered_paired_metric_bootstrap(
        obs_with, obs_without, lambda xs: sum(o.retrieval_estimated_tokens for o in xs) / len(xs), n_boot=n_boot, seed=seed + 1
    )
    ww, wwo, ci_wall = clustered_paired_metric_bootstrap(
        obs_with, obs_without, lambda xs: sum(o.retrieval_wall_ms for o in xs) / len(xs), n_boot=n_boot, seed=seed + 2
    )
    rw, rwo, ci_rec = clustered_paired_metric_bootstrap(
        obs_with, obs_without, lambda xs: sum(o.retrieval_recall for o in xs) / len(xs), n_boot=n_boot, seed=seed + 3
    )
    pw = sum(o.retrieval_precision for o in obs_with) / len(obs_with)
    pwo = sum(o.retrieval_precision for o in obs_without) / len(obs_without)
    return MeasuredRetrievalContrast(
        contrast_name=contrast_name,
        arm_with=arm_with_label,
        arm_without=arm_without_label,
        provenance="MEASURED_LIVE",
        payload_bytes_with=round(bw or 0.0, 1),
        payload_bytes_without=round(bwo or 0.0, 1),
        delta_payload_bytes=round(ci_bytes.mean or 0.0, 1),
        delta_payload_bytes_ci95_clustered=[
            round(ci_bytes.ci_low, 1) if ci_bytes.ci_low is not None else None,
            round(ci_bytes.ci_high, 1) if ci_bytes.ci_high is not None else None,
        ],
        estimated_tokens_provenance="ESTIMATED_FROM_BYTES",
        estimated_tokens_with=round(tw or 0.0, 1),
        estimated_tokens_without=round(two or 0.0, 1),
        delta_estimated_tokens=round(ci_tok.mean or 0.0, 1),
        delta_estimated_tokens_ci95_clustered=[
            round(ci_tok.ci_low, 1) if ci_tok.ci_low is not None else None,
            round(ci_tok.ci_high, 1) if ci_tok.ci_high is not None else None,
        ],
        wall_ms_with=round(ww or 0.0, 3),
        wall_ms_without=round(wwo or 0.0, 3),
        delta_wall_ms=round(ci_wall.mean or 0.0, 3),
        delta_wall_ms_ci95_clustered=[
            round(ci_wall.ci_low, 3) if ci_wall.ci_low is not None else None,
            round(ci_wall.ci_high, 3) if ci_wall.ci_high is not None else None,
        ],
        recall_with=round(rw or 0.0, 4),
        recall_without=round(rwo or 0.0, 4),
        delta_recall=round(ci_rec.mean or 0.0, 4),
        delta_recall_ci95_clustered=[
            round(ci_rec.ci_low, 4) if ci_rec.ci_low is not None else None,
            round(ci_rec.ci_high, 4) if ci_rec.ci_high is not None else None,
        ],
        precision_with=round(pw, 4),
        precision_without=round(pwo, 4),
        delta_precision=round(pw - pwo, 4),
    )


@dataclass
class LayerDecision:
    layer_name: str
    arm_with: str
    arm_without: str
    provenance: str
    cost_with_cents: Optional[float]
    cost_without_cents: Optional[float]
    delta_cents: Optional[float]
    pct_change: Optional[float]
    ci_low_cents: Optional[float]
    ci_high_cents: Optional[float]
    undefined_resamples: int
    clustered_by: str
    n_clusters: int
    accepted_rate_with: float
    accepted_rate_without: float
    decision: str
    rationale: str
    sensitivity: Dict[str, str]


def evaluate_sec20_decision_rule(
    layer_name: str,
    arm_with_label: str,
    arm_without_label: str,
    obs_with: Sequence[TaskObservation],
    obs_without: Sequence[TaskObservation],
    n_boot: int = 2000,
    alpha: float = 0.05,
    seed: int = 20261128,
) -> LayerDecision:
    """Apply Sec 20 Decision Rule with task-clustered paired bootstrap on the sensitivity cost model."""
    balanced = SENSITIVITY_PROFILES["balanced"]
    c_with, c_without, ci = clustered_paired_metric_bootstrap(
        obs_with,
        obs_without,
        lambda xs: cost_per_accepted_task(xs, balanced),
        n_boot=n_boot,
        alpha=alpha,
        seed=seed,
    )
    acc_with = sum(1 for o in obs_with if o.accepted and o.hidden_tests_passed and o.regressions == 0) / max(1, len(obs_with))
    acc_without = sum(1 for o in obs_without if o.accepted and o.hidden_tests_passed and o.regressions == 0) / max(1, len(obs_without))

    pct_change: Optional[float] = None
    if c_with is not None and c_without is not None and c_without > 0:
        pct_change = round((c_with - c_without) / c_without * 100.0, 2)

    if ci.ci_low is None or ci.ci_high is None or ci.mean is None:
        decision = "INCONCLUSIVE_UNDEFINED"
        rationale = (
            f"Undefined CI ({ci.undefined_resamples}/{n_boot} resamples had 0 accepted tasks); "
            "cannot satisfy Sec 20 rule."
        )
    elif ci.ci_high < 0.0 and acc_with >= acc_without:
        decision = "KEEP_IN_SENSITIVITY_MODEL"
        rationale = (
            f"Sensitivity model lowers cost/accepted by {-ci.mean:.2f}c ({-(pct_change or 0.0):.1f}%) "
            f"with task-clustered 95% CI [{ci.ci_low:.2f}c, {ci.ci_high:.2f}c] strictly < 0."
        )
    elif acc_with < acc_without:
        decision = "DROP_IN_SENSITIVITY_MODEL"
        rationale = (
            f"Rejected: modeled validated acceptance regressed ({acc_with*100:.1f}% < {acc_without*100:.1f}%)."
        )
    elif ci.ci_low <= 0.0 <= ci.ci_high:
        decision = "DROP_IN_SENSITIVITY_MODEL"
        rationale = (
            f"Task-clustered 95% CI [{ci.ci_low:.2f}c, {ci.ci_high:.2f}c] crosses zero "
            f"(delta {ci.mean:+.2f}c); does not beat baseline outside CI."
        )
    else:
        decision = "DROP_IN_SENSITIVITY_MODEL"
        rationale = (
            f"Increases modeled cost/accepted by {ci.mean:+.2f}c ({pct_change:+.1f}%, "
            f"clustered 95% CI [{ci.ci_low:.2f}c, {ci.ci_high:.2f}c])."
        )

    sensitivity: Dict[str, str] = {}
    for pname, weights in SENSITIVITY_PROFILES.items():
        _, _, pci = clustered_paired_metric_bootstrap(
            obs_with,
            obs_without,
            lambda xs, ww=weights: cost_per_accepted_task(xs, ww),
            n_boot=n_boot,
            alpha=alpha,
            seed=seed,
        )
        if pci.ci_high is None:
            sensitivity[pname] = "INCONCLUSIVE_UNDEFINED"
        elif pci.ci_high < 0.0 and acc_with >= acc_without:
            sensitivity[pname] = "KEEP"
        else:
            sensitivity[pname] = "DROP"

    return LayerDecision(
        layer_name=layer_name,
        arm_with=arm_with_label,
        arm_without=arm_without_label,
        provenance="SENSITIVITY_MODEL",
        cost_with_cents=round(c_with, 4) if c_with is not None else None,
        cost_without_cents=round(c_without, 4) if c_without is not None else None,
        delta_cents=round(ci.mean, 4) if ci.mean is not None else None,
        pct_change=pct_change,
        ci_low_cents=round(ci.ci_low, 4) if ci.ci_low is not None else None,
        ci_high_cents=round(ci.ci_high, 4) if ci.ci_high is not None else None,
        undefined_resamples=ci.undefined_resamples,
        clustered_by=ci.clustered_by,
        n_clusters=ci.n_clusters,
        accepted_rate_with=round(acc_with, 4),
        accepted_rate_without=round(acc_without, 4),
        decision=decision,
        rationale=rationale,
        sensitivity=sensitivity,
    )


def summarize_arm(
    arm: str,
    obs: Sequence[TaskObservation],
    n_boot: int = 2000,
    seed: int = 20261128,
) -> Dict[str, Any]:
    """Compute strictly separated MEASURED_LIVE, ESTIMATED_FROM_BYTES, and SENSITIVITY_MODEL summaries."""
    balanced = SENSITIVITY_PROFILES["balanced"]
    n = len(obs)
    if n == 0:
        return {"arm": arm, "n_observations": 0}

    by_task: Dict[str, List[TaskObservation]] = {}
    for o in obs:
        by_task.setdefault(o.task_id, []).append(o)
    tids = sorted(by_task.keys())
    n_cl = len(tids)

    cpa = cost_per_accepted_task(obs, balanced)
    rng = random.Random(stable_seed("arm_cpa", seed, arm, n_cl))
    cpa_samples: List[float] = []
    undef = 0
    for _ in range(n_boot):
        samp: List[TaskObservation] = []
        for _ in range(n_cl):
            samp.extend(by_task[tids[rng.randrange(n_cl)]])
        v = cost_per_accepted_task(samp, balanced)
        if math.isinf(v) or math.isnan(v):
            undef += 1
        else:
            cpa_samples.append(v)
    cpa_samples.sort()

    mean_ret_bytes = bootstrap_mean_ci([o.retrieval_payload_bytes for o in obs], n_boot=n_boot, seed=seed)
    mean_ret_tok = bootstrap_mean_ci([o.retrieval_estimated_tokens for o in obs], n_boot=n_boot, seed=seed + 1)
    mean_ret_wall = bootstrap_mean_ci([o.retrieval_wall_ms for o in obs], n_boot=n_boot, seed=seed + 2)
    mean_prec = bootstrap_mean_ci([o.retrieval_precision for o in obs], n_boot=n_boot, seed=seed + 3)
    mean_rec = bootstrap_mean_ci([o.retrieval_recall for o in obs], n_boot=n_boot, seed=seed + 4)
    total_hits = sum(o.cache_hits for o in obs)
    total_lookups = sum(o.cache_lookups for o in obs)

    return {
        "arm": arm,
        "n_observations": n,
        "n_task_clusters": n_cl,
        "measured_live": {
            "provenance": "MEASURED_LIVE",
            "mean_retrieval_payload_bytes": round(mean_ret_bytes.mean or 0.0, 1),
            "mean_retrieval_payload_bytes_ci95": [
                round(mean_ret_bytes.ci_low or 0.0, 1),
                round(mean_ret_bytes.ci_high or 0.0, 1),
            ],
            "mean_shared_prefix_bytes": round(sum(o.retrieval_shared_prefix_bytes for o in obs) / n, 1),
            "mean_retrieval_wall_ms": round(mean_ret_wall.mean or 0.0, 3),
            "mean_retrieval_wall_ms_ci95": [
                round(mean_ret_wall.ci_low or 0.0, 3),
                round(mean_ret_wall.ci_high or 0.0, 3),
            ],
            "mean_retrieval_cpu_ms": round(sum(o.retrieval_cpu_ms for o in obs) / n, 3),
            "mean_index_amortized_ms": round(sum(o.index_amortized_ms for o in obs) / n, 3),
            "mean_storage_bytes": int(sum(o.storage_bytes for o in obs) / n),
            "retrieval_precision": round(mean_prec.mean or 0.0, 4),
            "retrieval_recall": round(mean_rec.mean or 0.0, 4),
            "retrieval_f1": round(
                (2 * (mean_prec.mean or 0.0) * (mean_rec.mean or 0.0) / ((mean_prec.mean or 0.0) + (mean_rec.mean or 0.0)))
                if ((mean_prec.mean or 0.0) + (mean_rec.mean or 0.0)) > 0 else 0.0,
                4,
            ),
            "total_missed_dependencies": sum(o.missed_dependencies for o in obs),
        },
        "estimated_from_bytes": {
            "provenance": "ESTIMATED_FROM_BYTES",
            "bytes_per_token_heuristic": BYTES_PER_TOKEN_HEURISTIC,
            "mean_retrieval_estimated_tokens": round(mean_ret_tok.mean or 0.0, 1),
            "mean_retrieval_estimated_tokens_ci95": [
                round(mean_ret_tok.ci_low or 0.0, 1),
                round(mean_ret_tok.ci_high or 0.0, 1),
            ],
            "mean_shared_prefix_estimated_tokens": round(
                sum(o.shared_prefix_estimated_tokens for o in obs) / n, 1
            ),
        },
        "sensitivity_model": {
            "provenance": "SENSITIVITY_MODEL",
            "assumed_prompt_cache_policy": "cold_repo=0%_prefix_hit; warm_repeated/high_source_churn=100%_shared_prefix_hit",
            "mean_assumed_uncached_input_tokens": round(
                sum(o.modeled_assumed_uncached_input_tokens for o in obs) / n, 1
            ),
            "mean_assumed_cached_prefix_tokens": round(
                sum(o.modeled_assumed_cached_prefix_tokens for o in obs) / n, 1
            ),
            "cost_per_accepted_cents": round(cpa, 4) if not math.isinf(cpa) else None,
            "cost_per_accepted_ci95_clustered": (
                [round(_percentile(cpa_samples, 0.025), 4), round(_percentile(cpa_samples, 0.975), 4)]
                if undef == 0 and cpa_samples
                else [None, None]
            ),
            "undefined_resamples": undef,
            "mean_total_tokens_incl_retries": round(sum(o.total_tokens for o in obs) / n, 1),
            "mean_total_wall_ms": round(sum(o.wall_ms for o in obs) / n, 2),
            "mean_human_review_min": round(sum(o.human_review_minutes for o in obs) / n, 3),
            "validated_accepted_rate": round(
                sum(1 for o in obs if o.accepted and o.hidden_tests_passed and o.regressions == 0) / n, 4
            ),
            "total_regressions": sum(o.regressions for o in obs),
            "cache_hit_rate": round(total_hits / total_lookups, 4) if total_lookups > 0 else 0.0,
            "clean_replay_count": sum(1 for o in obs if o.replayed_cleanly),
            "raw_merge_conflict_count": sum(1 for o in obs if o.raw_merge_conflict),
        },
    }


def decision_to_dict(d: LayerDecision) -> Dict[str, Any]:
    return asdict(d)
